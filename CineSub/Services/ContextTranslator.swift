import Foundation

/// 带上下文的翻译器。
///
/// 每次请求由三层组成：
/// 1. 固定开头：翻译规则 + 影片背景卡（不变 → 命中服务端缓存，便宜）
/// 2. 滚动记忆：到目前为止的剧情摘要（每 ~40 句后台更新一次，同时补充术语表）
/// 3. 近期对白：最近 24 句原文、译文与说话人
///
/// 翻译按顺序进行；排队的句子会合并成一批一起翻，积压时自动追上进度。
@MainActor
final class ContextTranslator {
    struct Result {
        let index: Int
        let zh: String
        let speaker: String?
    }

    var brief: FilmBrief?
    let movieTitle: String
    private(set) var summary = ""

    /// 由 SessionController 提供当前全部字幕
    var linesProvider: () -> [SubtitleLine] = { [] }
    /// 译文、对前文的修正、以及「声纹标签 → 角色名」的判断（键是 Soniox 的说话人编号，如 "1"）
    var onResults: ([Result], _ revisions: [Result], _ speakers: [String: String]) -> Void = { _, _, _ in }
    var onFailure: ([Int]) -> Void = { _ in }

    private var pending: [Int] = []
    /// 同时在飞的请求数。对白密集时两路并行，避免排队越积越多
    private var inFlight = 0
    private let maxInFlight = 2
    private var summarizing = false
    private var summarizedUpTo = 0

    /// 一场转录开始后目标语言就固定下来，中途改设置不影响这一场
    let target: TargetLanguage

    init(movieTitle: String, brief: FilmBrief?, target: TargetLanguage) {
        self.movieTitle = movieTitle
        self.brief = brief
        self.target = target
    }

    private var settings: AppSettings { .shared }
    private var client: OpenRouterClient { OpenRouterClient(key: settings.openRouterKey) }

    var isIdle: Bool { inFlight == 0 && pending.isEmpty }

    /// 最早一句排队的时间。凑够几句再发，碎句不单独占一个请求
    private var pendingSince: Date?
    private var waitTask: Task<Void, Never>?
    /// 凑够这么多句就立刻发
    private let minBatch = 3
    /// 最多等这么久（屏幕上已经有本机初稿，稍等一下不影响观看）
    private let maxWait: Duration = .milliseconds(1500)

    func enqueue(_ index: Int) {
        guard !pending.contains(index) else { return }
        if pending.isEmpty { pendingSince = Date() }
        pending.append(index)
        pump()
    }

    /// 结束时把剩下的立刻发出去
    func flushNow() {
        pendingSince = .distantPast
        pump()
    }

    private var pendingIsStale: Bool {
        guard let pendingSince else { return false }
        return Date().timeIntervalSince(pendingSince) >= 1.5
    }

    private func pump() {
        while inFlight < maxInFlight, !pending.isEmpty {
            guard pending.count >= minBatch || pendingIsStale else {
                scheduleWait()
                return
            }
            waitTask?.cancel()
            waitTask = nil
            // 积压多时一次多翻几句，一个请求追上进度
            let size = pending.count > 6 ? 10 : 5
            let batch = Array(pending.prefix(size))
            pending.removeFirst(batch.count)
            if pending.isEmpty { pendingSince = nil }
            inFlight += 1
            Task {
                do {
                    let (items, revisions, speakers) = try await translate(batch)
                    onResults(items, revisions, speakers)
                } catch {
                    print("[translate] \(error.localizedDescription)")
                    onFailure(batch)
                }
                inFlight -= 1
                pump()
                maybeSummarize()
            }
        }
    }

    private func scheduleWait() {
        guard waitTask == nil else { return }
        waitTask = Task { [weak self, maxWait] in
            try? await Task.sleep(for: maxWait)
            guard !Task.isCancelled, let self else { return }
            self.waitTask = nil
            self.pump()
        }
    }

    // MARK: - Prompt

    private var systemPrompt: String {
        var s = """
        你是资深影视字幕译者，正在为一部正在播放的影视作品实时制作\(target.promptName)字幕。
        原文来自手机麦克风收音后的语音识别，可能有错听、漏词或断句不当。说话人标签（S1、S2…）由声纹自动区分，可能不准。

        要求：
        1. 结合影片背景、人物关系、剧情摘要和前文对白理解语境，译成自然口语化的\(target.promptName)，像优秀字幕组的译文，不要翻译腔。
        2. 人名、地名、专有名词严格使用下方人物表和术语表的译法；表中没有的保留通行音译。
        3. 识别结果明显听错时，根据语境推断原意翻译，不要硬译错误内容。
        4. 译文简洁，适合字幕阅读；不加解释、注释、引号。
        5. 原文只是噪音、歌词、无意义的语气词时，text 返回空字符串。
        6. 如果新句子让你发现前文最近几句的译文理解有误，可在 revisions 里给出修正，只改明显错误。
        7. speaker：如能从上下文较有把握地判断这句是哪个角色说的（如被叫名字、对话逻辑），填人物表中的译名，否则填 null。
        8. 原文本身已经是\(target.promptName)时，直接整理成通顺的字幕文字即可。
        9. speakers：综合前文和本批对白（被人叫名字、自报姓名、称呼、对话逻辑、人物关系），对你能较有把握判断身份的说话人标签，给出「标签 → 人物表中的译名」；判断不了的标签不要写。同一个标签可能偶尔被声纹误分，以多数句子为准。

        只输出 JSON：
        {"items":[{"id":编号,"text":"译文","speaker":"角色译名或null"}],"revisions":[{"id":编号,"text":"修正后的译文"}],"speakers":{"S1":"角色译名"}}

        # 作品：\(movieTitle)
        """
        if let b = brief {
            s += "\n\n# 剧情背景\n\(b.synopsis)\n\n# 风格\n\(b.tone)\n"
            if !b.characters.isEmpty {
                s += "\n# 人物表\n"
                for c in b.characters { s += "- \(c.name) → \(c.zh)：\(c.description)\n" }
            }
            if !b.glossary.isEmpty {
                s += "\n# 术语表\n"
                for t in b.glossary { s += "- \(t.source) → \(t.target)\n" }
            }
        }
        return s
    }

    private func label(_ line: SubtitleLine) -> String {
        var l = line.speaker.map { "S\($0)" } ?? "S?"
        if let name = line.speakerName { l += "(\(name))" }
        return l
    }

    private func translate(_ batch: [Int]) async throws -> ([Result], [Result], [String: String]) {
        let lines = linesProvider()
        guard let first = batch.first else { return ([], [], [:]) }
        let history = lines.filter { $0.index < first }.suffix(24)

        var user = ""
        if !summary.isEmpty { user += "## 目前剧情摘要\n\(summary)\n\n" }
        if !history.isEmpty {
            user += "## 前文（[编号] 说话人 | 原文 => 译文）\n"
            for l in history {
                user += "[\(l.index)] \(label(l)) | \(l.original) => \(l.translation ?? "（未译）")\n"
            }
            user += "\n"
        }
        user += "## 请翻译以下新句子\n"
        for idx in batch {
            guard let l = lines.first(where: { $0.index == idx }) else { continue }
            user += "[\(l.index)] \(label(l)) | \(l.original)\n"
        }

        let text = try await client.complete(
            model: settings.translationModel,
            messages: [.init(role: "system", content: systemPrompt), .init(role: "user", content: user)],
            temperature: 0.3, maxTokens: 1200)

        struct Item: Decodable { let id: Int; let text: String; let speaker: String? }
        struct Payload: Decodable { let items: [Item]?; let revisions: [Item]?; let speakers: [String: String?]? }
        let payload = try JSONDecoder().decode(Payload.self, from: OpenRouterClient.extractJSON(text))
        func clean(_ s: String?) -> String? {
            guard let s, !s.isEmpty, s.lowercased() != "null" else { return nil }
            return s
        }
        let items = (payload.items ?? []).filter { batch.contains($0.id) }
            .map { Result(index: $0.id, zh: $0.text, speaker: clean($0.speaker)) }
        let revisions = (payload.revisions ?? []).filter { $0.id < first && $0.id >= first - 5 }
            .map { Result(index: $0.id, zh: $0.text, speaker: nil) }
        // 模型漏掉的句子标记失败，避免一直显示「翻译中」
        let missing = batch.filter { idx in !items.contains { $0.index == idx } }
        if !missing.isEmpty { onFailure(missing) }
        // "S1" → "1"，去掉空值
        var speakers: [String: String] = [:]
        for (label, name) in payload.speakers ?? [:] {
            guard let name = clean(name) else { continue }
            let key = label.hasPrefix("S") ? String(label.dropFirst()) : label
            if !key.isEmpty, key != "?" { speakers[key] = name }
        }
        return (items, revisions, speakers)
    }

    // MARK: - 滚动剧情摘要

    private func maybeSummarize() {
        let lines = linesProvider()
        guard !summarizing, let last = lines.last, last.index - summarizedUpTo >= 40 else { return }
        summarizing = true
        let chunk = lines.filter { $0.index > summarizedUpTo }
        let upTo = last.index
        Task {
            defer { summarizing = false }
            var user = "## 之前的剧情摘要\n\(summary.isEmpty ? "（无）" : summary)\n\n## 新的对白\n"
            for l in chunk { user += "\(label(l)): \(l.original) / \(l.translation ?? "")\n" }
            let system = """
            你在协助实时字幕翻译。根据之前的摘要和新对白，更新「到目前为止的剧情摘要」，并找出新出现、需要统一译法的人名或专有名词。
            输出 JSON：{"summary":"400字以内，侧重当前场景、人物关系变化和未解决的悬念","terms":[{"source":"原文","target":"\(target.promptName)译法"}]}
            """
            do {
                let text = try await client.complete(
                    model: settings.briefModel,
                    messages: [.init(role: "system", content: system), .init(role: "user", content: user)],
                    temperature: 0.2, maxTokens: 1200)
                struct Payload: Decodable { let summary: String; let terms: [FilmBrief.Term]? }
                let p = try JSONDecoder().decode(Payload.self, from: OpenRouterClient.extractJSON(text))
                summary = p.summary
                summarizedUpTo = upTo
                if let terms = p.terms, !terms.isEmpty {
                    if brief == nil {
                        brief = FilmBrief(synopsis: "", tone: "", characters: [], glossary: [])
                    }
                    let known = Set(brief!.glossary.map(\.source))
                    brief!.glossary += terms.filter { !known.contains($0.source) }
                }
            } catch {
                print("[summary] \(error.localizedDescription)")
            }
        }
    }
}
