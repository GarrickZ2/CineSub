import ActivityKit
import AVFoundation
import Foundation
import Observation

/// 一次观影会话：麦克风 → Soniox 识别 → 断句 → 上下文翻译 → 字幕 / 实时活动 / 存档。
@Observable
@MainActor
final class SessionController: Identifiable {
    enum Status: Equatable {
        case idle, connecting, listening, paused, reconnecting, finishing, ended
        case failed(String)

        var label: String {
            switch self {
            case .idle: L("准备中")
            case .connecting: L("连接中")
            case .listening: L("正在听")
            case .paused: L("已暂停")
            case .reconnecting: L("重新连接中")
            case .finishing: L("正在保存")
            case .ended: L("已结束")
            case .failed(let m): m
            }
        }
    }

    let id = UUID()
    let movieTitle: String
    let originalTitle: String?
    let languageMode: LanguageMode
    let startedAt = Date()

    private(set) var status: Status = .idle
    private(set) var lines: [SubtitleLine] = []
    /// 正在说、还没断句的文字（识别中）
    private(set) var livePreview = ""
    private(set) var audioLevel: Float = 0
    private(set) var lastError: String?

    private var brief: FilmBrief?
    private let translator: ContextTranslator
    private let audio = AudioCapture()
    private var soniox: SonioxClient?
    private var isDemo = false

    // 断句缓冲
    private var segTokens: [SonioxToken] = []
    private var segBaseMs = 0
    /// 已发送音频的总时长，用来在重连后续接时间轴（暂停时不发音频，时间轴随电影一起暂停）
    private var audioMsSent = 0
    private var streamBaseMs = 0
    private var reconnectAttempts = 0
    private var keepaliveTask: Task<Void, Never>?
    private var finishContinuation: CheckedContinuation<Void, Never>?

    /// 说话人轨 → 角色名 的投票，票数足够才显示
    private var speakerVotes: [String: [String: Int]] = [:]
    /// 用户手动指定的说话人轨名字，优先于投票
    private var manualTrackNames: [String: String] = [:]

    // MARK: 说话人轨
    // Soniox 的说话人编号（1、2、3…）只在一条连接里有意义，而且长时间不出现的编号
    // 可能被另一个声音相近的人沿用。所以在它上面再包一层「说话人轨」：
    // - 每次（重）连接都算新的一批编号；
    // - 同一个编号隔了很久才再出现，就开一条新轨。
    // 之后如果新轨被认出是同一个人，名字相同就会自然「合并」（同名同色）。

    /// 第几条 Soniox 连接
    private var streamGeneration = 0
    private var trackForLabel: [String: (track: String, lastSeenMs: Int)] = [:]
    private var nextTrack = 1
    /// 一个声纹编号多久没出现就当作可能换人了
    private let trackGapMs = 4 * 60_000

    private func track(forLabel label: String, atMs ms: Int) -> String {
        let key = "\(streamGeneration)-\(label)"
        if let t = trackForLabel[key], ms - t.lastSeenMs <= trackGapMs {
            trackForLabel[key] = (t.track, ms)
            return t.track
        }
        let track = String(nextTrack)
        nextTrack += 1
        trackForLabel[key] = (track, ms)
        return track
    }

    /// 新断好的句子交给本机翻译出快速初稿（由影院页面的 translationTask 消费）
    let draftRequests: AsyncStream<(index: Int, text: String)>
    private let draftContinuation: AsyncStream<(index: Int, text: String)>.Continuation

    private var activity: Activity<SubtitleActivityAttributes>?
    private var lastActivityUpdate = Date.distantPast

    init(movieTitle: String, originalTitle: String?, brief: FilmBrief?, languageMode: LanguageMode) {
        self.movieTitle = movieTitle
        self.originalTitle = originalTitle
        self.brief = brief
        self.languageMode = languageMode
        (draftRequests, draftContinuation) = AsyncStream.makeStream(bufferingPolicy: .bufferingNewest(50))
        self.translator = ContextTranslator(movieTitle: originalTitle.map { "\(movieTitle)（\($0)）" } ?? movieTitle,
                                            brief: brief, target: AppSettings.shared.targetLanguage)
        translator.linesProvider = { [weak self] in self?.lines ?? [] }
        translator.onResults = { [weak self] items, revisions, speakers in
            self?.applyTranslations(items, revisions, speakers: speakers)
        }
        translator.onFailure = { [weak self] indices in self?.markFailed(indices) }
    }

    private var settings: AppSettings { .shared }

    // MARK: - 控制

    func start() async {
        if isDemo { await playDemo(); return }
        guard status == .idle else { return }
        guard !settings.sonioxKey.isEmpty else { status = .failed(L("请先在设置里填写 Soniox Key")); return }
        guard settings.translationMode != .llm || !settings.openRouterKey.isEmpty else { status = .failed(L("请先在设置里填写 OpenRouter Key")); return }
        guard await AVAudioApplication.requestRecordPermission() else {
            status = .failed(L("没有麦克风权限，请在系统设置中开启"))
            return
        }
        status = .connecting
        audio.onChunk = { [weak self] data in
            Task { @MainActor in self?.handleAudio(data) }
        }
        audio.onLevel = { [weak self] level in
            Task { @MainActor in self?.audioLevel = level }
        }
        connectSoniox()
        do {
            try audio.start()
        } catch {
            soniox?.cancel()
            status = .failed(L("麦克风启动失败：\(error.localizedDescription)"))
            return
        }
        status = .listening
        startKeepalive()
        startLiveActivity()
    }

    func togglePause() {
        switch status {
        case .listening: status = .paused; flushSegment()
        case .paused: status = .listening
        default: return
        }
        updateLiveActivity(force: true)
    }

    /// 结束：让识别和翻译把手头的内容处理完，再存档。
    func stop() async {
        draftContinuation.finish()
        guard !isDemo else { status = .ended; return }
        guard status != .ended, status != .finishing else { return }
        let wasRunning = soniox != nil
        status = .finishing
        keepaliveTask?.cancel()
        audio.stop()
        if wasRunning, let soniox {
            await withCheckedContinuation { cont in
                finishContinuation = cont
                soniox.finish()
                Task {
                    try? await Task.sleep(for: .seconds(3))
                    self.resumeFinish()
                }
            }
        }
        soniox?.cancel()
        soniox = nil
        flushSegment()
        translator.flushNow()
        // 最多再等 8 秒让翻译收尾
        for _ in 0..<40 where !translator.isIdle {
            try? await Task.sleep(for: .milliseconds(200))
        }
        SessionStore.save(snapshot)
        await endLiveActivity()
        status = .ended
    }

    private var lastSaved = Date.distantPast

    /// 边转录边存档：最多每 15 秒写一次，中途退出、被系统杀掉也最多丢十几秒。
    /// 同一场一直覆盖同一个文件，历史里不会出现重复。
    func autosave(force: Bool = false) {
        guard !isDemo, !lines.isEmpty else { return }
        guard force || Date().timeIntervalSince(lastSaved) >= 15 else { return }
        lastSaved = Date()
        SessionStore.save(snapshot)
    }

    var snapshot: SavedSession {
        SavedSession(id: id, movieTitle: movieTitle, date: startedAt, lines: lines)
    }

    // MARK: - 识别

    private func connectSoniox() {
        let client = SonioxClient()
        client.onMessage = { [weak self] resp in
            Task { @MainActor in self?.handle(resp) }
        }
        client.onClose = { [weak self] error in
            Task { @MainActor in self?.handleClose(error) }
        }
        streamBaseMs = audioMsSent
        streamGeneration += 1
        var config: [String: Any] = [
            "model": settings.sonioxModel,
            "audio_format": "pcm_s16le",
            "sample_rate": 16_000,
            "num_channels": 1,
            "enable_language_identification": true,
            "enable_speaker_diarization": true,
            "enable_endpoint_detection": true,
            "max_endpoint_delay_ms": 1500,
            "client_reference_id": "cinesub-\(id.uuidString.prefix(8))",
        ]
        if !languageMode.hints.isEmpty { config["language_hints"] = languageMode.hints }
        if let brief {
            config["context"] = brief.sonioxContext(title: movieTitle, originalTitle: originalTitle)
        }
        client.connect(apiKey: settings.sonioxKey, config: config)
        soniox = client
    }

    /// 背景卡在开始转录后才生成好时补进来：翻译马上用上，语音识别在下次重连时用上。
    func updateBrief(_ newBrief: FilmBrief) {
        brief = newBrief
        translator.brief = newBrief
    }

    private func handleAudio(_ data: Data) {
        guard status == .listening || status == .reconnecting else { return }
        soniox?.send(audio: data)
        audioMsSent += data.count / 32  // 16kHz * 2 bytes = 32 bytes/ms
    }

    private func startKeepalive() {
        keepaliveTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(8))
                guard let self else { return }
                if self.status == .paused { self.soniox?.keepalive() }
            }
        }
    }

    private func handle(_ resp: SonioxResponse) {
        if reconnectAttempts > 0 { reconnectAttempts = 0 }
        if status == .reconnecting { status = .listening }
        let tokens = resp.tokens ?? []
        for t in tokens where t.isFinal {
            if t.text == "<fin>" {
                flushSegment()
                continue
            }
            if t.text == "<end>" {
                // 「Yeah.」「What?」这类一两个词的碎句先不单独成行，等后面的话接上；
                // 一会儿没人接话再单独出（见 scheduleHeldFlush）
                if Self.isFragment(segText) { scheduleHeldFlush() } else { flushSegment() }
                continue
            }
            // 换人说话 → 断句
            if let sp = t.speaker, let cur = segTokens.last?.speaker, sp != cur, !segText.isEmpty {
                flushSegment()
            }
            if segTokens.isEmpty { segBaseMs = streamBaseMs }
            segTokens.append(t)
            // 已经是完整句子且足够长 → 断句（字幕不宜过长）
            let text = segText
            if let lastChar = text.last, "。？！.?!…".contains(lastChar), text.count >= 28 {
                flushSegment()
            } else if text.count > 140, t.text.hasSuffix(",") || t.text.hasSuffix("、") || t.text.hasSuffix("，") {
                flushSegment()
            }
        }
        let tentative = tokens.filter { !$0.isFinal }.map(\.text).joined()
        livePreview = (segText + tentative).trimmingCharacters(in: .whitespaces)
        if resp.finished == true { resumeFinish() }
    }

    /// 一两个词、几个字的碎句
    static func isFragment(_ text: String) -> Bool {
        guard !text.isEmpty else { return false }
        let isCJK = text.unicodeScalars.contains { (0x3040...0x30FF).contains($0.value) || (0x4E00...0x9FFF).contains($0.value) || (0xAC00...0xD7AF).contains($0.value) }
        if isCJK { return text.count < 8 }
        return text.split(whereSeparator: \.isWhitespace).count < 4
    }

    private var heldFlushTask: Task<Void, Never>?

    /// 碎句等 2 秒：期间同一个人接着说就并成一句，否则单独出
    private func scheduleHeldFlush() {
        heldFlushTask?.cancel()
        let held = segTokens.count
        heldFlushTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled, let self, self.segTokens.count == held else { return }
            self.flushSegment()
        }
    }

    private var segText: String {
        segTokens.map(\.text).joined().trimmingCharacters(in: .whitespaces)
    }

    private func flushSegment() {
        heldFlushTask?.cancel()
        let text = segText
        let tokens = segTokens
        segTokens = []
        livePreview = ""
        guard !text.isEmpty, text.contains(where: { $0.isLetter }) else { return }

        // 取出现最多的说话人/语言
        func mode(_ values: [String]) -> String? {
            Dictionary(grouping: values, by: { $0 }).max { $0.value.count < $1.value.count }?.key
        }
        let startMs = segBaseMs + (tokens.first?.startMs ?? 0)
        let speaker = mode(tokens.compactMap(\.speaker)).map { track(forLabel: $0, atMs: startMs) }
        let line = SubtitleLine(
            index: (lines.last?.index ?? 0) + 1,
            startMs: startMs,
            endMs: segBaseMs + (tokens.last?.endMs ?? 0),
            speaker: speaker,
            speakerName: speaker.flatMap(confidentName),
            language: mode(tokens.compactMap(\.language)),
            original: text)
        lines.append(line)
        requestTranslation(for: line)
        updateLiveActivity()
        autosave()
    }

    private func handleClose(_ error: String?) {
        if status == .finishing { resumeFinish(); return }
        guard status == .listening || status == .paused || status == .reconnecting || status == .connecting else { return }
        flushSegment()
        lastError = error
        print("[soniox] closed: \(error ?? "finished")")
        // 4xx（除超时外）一般是 Key 或参数问题，重连没用
        if let error, error.contains("[401") || error.contains("[402") || error.contains("[403") || error.contains("[400") {
            status = .failed(L("识别服务拒绝连接：\(error)"))
            audio.stop()
            return
        }
        reconnectAttempts += 1
        guard reconnectAttempts <= 8 else {
            status = .failed(L("识别服务连接失败，请检查网络"))
            audio.stop()
            return
        }
        if status != .paused { status = .reconnecting }
        let delay = min(Double(reconnectAttempts), 5)
        Task {
            try? await Task.sleep(for: .seconds(delay))
            guard self.status == .reconnecting || self.status == .paused else { return }
            self.connectSoniox()
        }
    }

    private func resumeFinish() {
        finishContinuation?.resume()
        finishContinuation = nil
    }

    // MARK: - 翻译结果

    private func applyTranslations(_ items: [ContextTranslator.Result], _ revisions: [ContextTranslator.Result],
                                   speakers: [String: String]) {
        var votedSpeakers = Set<String>()
        // 大模型对整个声纹标签的判断：每批都会投，比逐句判断攒票快得多
        for (sp, name) in speakers {
            speakerVotes[sp, default: [:]][name, default: 0] += 2
            votedSpeakers.insert(sp)
        }
        for item in items {
            guard let i = lines.firstIndex(where: { $0.index == item.index }) else { continue }
            lines[i].translation = item.zh
            lines[i].translationFailed = false
            if let name = item.speaker, let sp = lines[i].speaker {
                speakerVotes[sp, default: [:]][name, default: 0] += 1
                votedSpeakers.insert(sp)
            }
        }
        // 某个说话人的名字一旦确定（或改变），把这个人之前的字幕也一起更新
        for sp in votedSpeakers { refreshNames(forTrack: sp) }
        for rev in revisions where !rev.zh.isEmpty {
            if let i = lines.firstIndex(where: { $0.index == rev.index }) { lines[i].translation = rev.zh }
        }
        updateLiveActivity()
        autosave()
    }

    private func markFailed(_ indices: [Int]) {
        for idx in indices {
            if let i = lines.firstIndex(where: { $0.index == idx }), lines[i].translation == nil {
                lines[i].translationFailed = true
            }
        }
    }

    /// 把某条说话人轨当前认定的名字写到它所有的字幕上（用户单句改过的不动）
    private func refreshNames(forTrack track: String) {
        let name = confidentName(for: track)
        for i in lines.indices where lines[i].speaker == track && lines[i].speakerManual != true
            && lines[i].speakerName != name {
            lines[i].speakerName = name
        }
    }

    enum NameScope { case line, track }

    /// 用户点说话人名字手动修正。name 为 nil 表示「不确定 / 清除」
    func assignSpeaker(_ name: String?, lineID: UUID, scope: NameScope) {
        guard let i = lines.firstIndex(where: { $0.id == lineID }) else { return }
        switch scope {
        case .line:
            lines[i].speakerName = name
            lines[i].speakerManual = name == nil ? nil : true
        case .track:
            guard let track = lines[i].speaker else {
                lines[i].speakerName = name
                lines[i].speakerManual = true
                return
            }
            if let name { manualTrackNames[track] = name } else { manualTrackNames[track] = nil; speakerVotes[track] = nil }
            lines[i].speakerManual = nil
            refreshNames(forTrack: track)
        }
        updateLiveActivity(force: true)
        autosave(force: true)
    }

    /// 修正说话人时可选的名字：背景卡人物表 + 已经出现过的名字
    var speakerChoices: [(name: String, detail: String)] {
        var seen = Set<String>()
        var result: [(String, String)] = []
        for c in brief?.characters ?? [] where seen.insert(c.zh).inserted {
            result.append((c.zh, c.name == c.zh ? c.description : "\(c.name) · \(c.description)"))
        }
        for name in lines.compactMap(\.speakerName) + Array(manualTrackNames.values) where seen.insert(name).inserted {
            result.append((name, L("本场出现过")))
        }
        return result
    }

    /// 至少 2 票、且明显领先其他候选时才认定说话人名字。
    /// 一次标签级判断算 2 票，所以大模型第一次有把握地认出某人，名字就会马上出现
    private func confidentName(for speaker: String) -> String? {
        if let manual = manualTrackNames[speaker] { return manual }
        guard let votes = speakerVotes[speaker] else { return nil }
        let sorted = votes.sorted { $0.value > $1.value }
        guard let top = sorted.first, top.value >= 2 else { return nil }
        let second = sorted.dropFirst().first?.value ?? 0
        return top.value >= second * 2 ? top.key : nil
    }

    // MARK: - 锁屏实时活动

    private func startLiveActivity() {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let state = SubtitleActivityAttributes.ContentState(original: "", translation: "", speaker: nil, isPaused: false)
        activity = try? Activity.request(attributes: SubtitleActivityAttributes(movieTitle: movieTitle,
                                                                                uiLanguage: AppLanguage.locale.identifier),
                                         content: .init(state: state, staleDate: nil))
    }

    private var mode: TranslationMode { settings.translationMode }

    /// 按当前翻译方式：要本机初稿就排给本机翻译，要大模型就排给大模型
    private func requestTranslation(for line: SubtitleLine) {
        guard line.translation == nil else { return }
        if mode != .original, line.draft == nil {
            draftContinuation.yield((line.index, line.original))
        }
        if mode == .llm {
            if let i = lines.lastIndex(where: { $0.index == line.index }) { lines[i].translationFailed = false }
            translator.enqueue(line.index)
        }
    }

    /// 观影中切换翻译方式：把最近几句按新方式补上，旧的就不回头花钱了
    func translationModeChanged() {
        if mode != .original {
            for line in lines.suffix(Self.backfillCount) { requestTranslation(for: line) }
        }
        updateLiveActivity(force: true)
    }

    /// 切换方式时补译最近这么多句；界面上也只给这几句显示「…」占位
    static let backfillCount = 6

    /// 这句还需要初稿吗（大模型已经译完、或者现在只看原文，就不用了）
    func needsDraft(_ index: Int) -> Bool {
        mode != .original && lines.last(where: { $0.index == index })?.translation == nil
    }

    func setDraft(_ index: Int, _ text: String) {
        guard let i = lines.lastIndex(where: { $0.index == index }), lines[i].translation == nil else { return }
        lines[i].draft = text
        updateLiveActivity()
    }

    private func updateLiveActivity(force: Bool = false) {
        guard let activity, let last = lines.last else { return }
        // 稍微节流，避免过于频繁刷新
        guard force || Date().timeIntervalSince(lastActivityUpdate) > 0.8 else { return }
        lastActivityUpdate = Date()
        let latestTranslated = lines.last(where: { ($0.translation ?? $0.draft)?.isEmpty == false })
        let shown = latestTranslated?.index == last.index ? last : (latestTranslated ?? last)
        let originalOnly = mode == .original
        let state = SubtitleActivityAttributes.ContentState(
            original: originalOnly ? "" : shown.original,
            translation: originalOnly ? last.original : (shown.translation ?? shown.draft ?? "…"),
            speaker: shown.speakerName,
            isPaused: status == .paused)
        Task { await activity.update(.init(state: state, staleDate: nil)) }
    }

    private func endLiveActivity() async {
        await activity?.end(nil, dismissalPolicy: .immediate)
        activity = nil
    }

    // MARK: - 演示数据（无需 Key，用于预览影院模式）

    /// 演示模式：每隔几秒冒出一句新字幕（先初稿后译文），用来预览滚动和配色
    private func playDemo() async {
        let script: [(String, String, String, String)] = [
            ("Did you hear that?", "你听到了吗？", "听到那个了吗？", "1"),
            ("It's just the wind. Go back to sleep.", "只是风声，回去睡吧。", "这只是风。回去睡觉。", "2"),
            ("No. Someone is on the porch.", "不对，门廊上有人。", "不。有人在门廊上。", "1"),
            ("Stay here. I'll check the door.", "待在这儿，我去看看门。", "留在这里。我会检查门。", "3"),
        ]
        var n = 0
        while !Task.isCancelled, status == .listening, n < 40 {
            do { try await Task.sleep(for: .seconds(2.5)) } catch { return }
            let sample = script[n % script.count]
            let index = (lines.last?.index ?? 0) + 1
            var line = SubtitleLine(index: index, startMs: index * 3000, endMs: index * 3000 + 2500,
                                    speaker: sample.3, speakerName: nil, language: "en", original: sample.0)
            if mode != .original { line.draft = sample.2 }
            lines.append(line)
            n += 1
            do { try await Task.sleep(for: .seconds(1)) } catch { return }
            if mode == .llm, let i = lines.lastIndex(where: { $0.index == index }) { lines[i].translation = sample.1 }
        }
    }

    static func demo() -> SessionController {
        let s = SessionController(movieTitle: L("演示影片"), originalTitle: nil, brief: nil, languageMode: .en)
        s.isDemo = true
        s.status = .listening
        // (原文, 译文, 说话人标签, 已识别的角色名)
        let samples: [(String, String, String, String?)] = [
            ("We should have left this town the night the river froze.", "河面结冰那晚，我们就该离开这座小镇。", "1", "伊莱"),
            ("You keep saying that, but you never pack a single bag.", "这话你说了无数遍，可一次行李都没收拾过。", "2", "玛拉"),
            ("Mara, your father's truck is outside. He's early.", "玛拉，你爸的卡车就在外面，他提前回来了。", "3", nil),
        ]
        for (i, sample) in samples.enumerated() {
            s.lines.append(SubtitleLine(index: i + 1, startMs: i * 4000, endMs: i * 4000 + 3500,
                                        speaker: sample.2, speakerName: sample.3,
                                        language: "en", original: sample.0, translation: sample.1))
        }
        // 最后一句只有本机初稿，演示草稿的样子
        var draftLine = SubtitleLine(index: samples.count + 1, startMs: 12_500, endMs: 15_000,
                                     speaker: "2", speakerName: "玛拉", language: "en",
                                     original: "Then hide the letters. He can't find them.")
        draftLine.draft = "然后把信藏起来。他找不到它们。"
        s.lines.append(draftLine)
        s.livePreview = "Then let's go tonight, before he"
        return s
    }
}
