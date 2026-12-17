import SwiftUI
import Translation
import UIKit

/// 影院模式：纯黑背景（OLED 不发光）、暗色字幕、无任何亮色元素。
///
/// 操作按钮放在系统工具栏里：
/// - 普通 iPhone：顶部 + 底部工具栏，3 秒后自动隐藏，轻点屏幕唤出；
/// - iPhone Duo 等有侧边竖栏的设备：系统把工具栏放进侧边竖栏，不挡字幕，所以常驻显示。
struct CinemaView: View {
    @Bindable var session: SessionController
    @Environment(\.dismiss) private var dismiss
    @State private var showControls = true
    @State private var hideTask: Task<Void, Never>?
    @State private var showAdjust = false
    @State private var editingSpeakerLine: SubtitleLine?
    @Environment(\.scenePhase) private var scenePhase
    @State private var confirmEnd = false
    @State private var screen: UIScreen?
    @State private var savedBrightness: CGFloat?
    /// 系统是否把工具栏放在侧边竖栏（iPhone Duo）
    @State private var hasVerticalBar = false
    /// 字幕列表是否停在最底部、跟着最新字幕走
    @State private var followLatest = true
    @State private var atBottom = true
    @State private var userScrolling = false
    @State private var draftConfig: TranslationSession.Configuration?
    @Bindable private var settings = AppSettings.shared

    private var tint: CinemaTint { settings.tint }
    private var controlsVisible: Bool { showControls || hasVerticalBar }

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()
                subtitles
                    .opacity(settings.subtitleOpacity)
                    .padding(.horizontal, 28)
                    .padding(.bottom, 20)
            }
            .contentShape(Rectangle())
            .onTapGesture { toggleControls() }
            .toolbar { toolbarContent }
            .toolbar(controlsVisible ? .visible : .hidden, for: .navigationBar, .bottomBar)
            .toolbarBackground(.hidden, for: .navigationBar, .bottomBar)
            .navigationBarTitleDisplayMode(.inline)
            .background { verticalBarProbe }
            .background { SceneScreenReader { screen = $0; applyBrightness() } }
        }
        .tint(tint.control)
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .preferredColorScheme(.dark)
        .task { await session.start() }
        // 观影中切换翻译方式：最近几句按新方式补上
        .onChange(of: settings.translationMode) { session.translationModeChanged() }
        .translationTask(draftConfig) { translator in
            // 本机翻译：每句话一断好就先出一个快速初稿
            for await request in session.draftRequests {
                guard session.needsDraft(request.index) else { continue }
                if let r = try? await translator.translate(request.text) {
                    session.setDraft(request.index, r.targetText)
                }
            }
        }
        .onAppear(perform: enterCinema)
        .onDisappear(perform: exitCinema)
        // 切到后台、锁屏、被划走之前都先存一次
        .onChange(of: scenePhase) { if scenePhase != .active { session.autosave(force: true) } }
        .sheet(item: $editingSpeakerLine) { line in
            SpeakerPicker(session: session, line: line)
                .presentationDetents([.medium, .large])
                .presentationBackground(.black)
        }
        .sheet(isPresented: $showAdjust) {
            CinemaAdjustPanel(onBrightnessChange: { screen?.brightness = $0 })
                .presentationDetents([.medium, .large])
                .presentationBackground(.black)
        }
    }

    // MARK: - 字幕

    /// 全部字幕都在一个可以上下滑动的列表里。停在底部时跟着新字幕走；
    /// 往上翻看旧字幕时不会被新字幕拽回去，点「回到最新」再跟上。
    private var subtitles: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 22 * settings.fontScale) {
                    ForEach(Array(session.lines.enumerated()), id: \.element.id) { offset, line in
                        SubtitleBlock(line: line, tint: tint, scale: settings.fontScale,
                                      showOriginal: settings.showOriginal, showSpeaker: settings.showSpeaker,
                                      mode: settings.translationMode,
                                      isRecent: offset >= session.lines.count - SessionController.backfillCount,
                                      onTapSpeaker: { editingSpeakerLine = line })
                            .opacity(opacity(forOffset: offset))
                            .id(line.id)
                    }
                    Text(session.livePreview.isEmpty ? " " : session.livePreview)
                        .font(.system(size: 15 * settings.fontScale))
                        .foregroundStyle(tint.secondary)
                        .lineLimit(2)
                        .frame(maxWidth: .infinity)
                        .multilineTextAlignment(.center)
                        .id(Self.bottomID)
                    if case .failed(let msg) = session.status {
                        Text(msg).font(.footnote).foregroundStyle(tint.primary)
                            .multilineTextAlignment(.center)
                    }
                }
                .padding(.top, 40)
            }
            .scrollIndicators(.hidden)
            .defaultScrollAnchor(.bottom, for: .initialOffset)
            // 跟随时内容变高（新字幕、译文替换初稿）也保持贴底
            .defaultScrollAnchor(followLatest ? .bottom : nil, for: .sizeChanges)
            .onScrollGeometryChange(for: Bool.self) { geo in
                geo.contentOffset.y + geo.containerSize.height >= geo.contentSize.height - 80
            } action: { _, isAtBottom in
                atBottom = isAtBottom
                // 只有用户自己滑动时才改变跟随状态；新字幕把内容撑高不算「离开底部」
                if userScrolling { followLatest = isAtBottom }
            }
            .onScrollPhaseChange { _, phase in
                switch phase {
                case .tracking, .interacting:
                    userScrolling = true
                case .idle:
                    if userScrolling { followLatest = atBottom }
                    userScrolling = false
                default:
                    break
                }
            }
            .onChange(of: session.lines.count) {
                guard followLatest else { return }
                withAnimation(.easeOut(duration: 0.25)) { proxy.scrollTo(Self.bottomID, anchor: .bottom) }
            }
            .onChange(of: session.livePreview) {
                if followLatest { proxy.scrollTo(Self.bottomID, anchor: .bottom) }
            }
            .onChange(of: session.lines.last.map { $0.translation ?? $0.draft }) {
                if followLatest { proxy.scrollTo(Self.bottomID, anchor: .bottom) }
            }
            .overlay(alignment: .bottom) {
                if !followLatest {
                    Button {
                        followLatest = true
                        withAnimation(.easeOut(duration: 0.3)) { proxy.scrollTo(Self.bottomID, anchor: .bottom) }
                    } label: {
                        Label("回到最新", systemImage: "arrow.down")
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(tint.secondary)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(Capsule().fill(Color(white: 0.08)))
                    }
                    .buttonStyle(.plain)
                    .padding(.bottom, 8)
                    .transition(.opacity)
                }
            }
            .animation(.easeInOut(duration: 0.2), value: followLatest)
        }
    }

    private static let bottomID = "live-preview"

    /// 跟着最新字幕时，越旧越暗，视线集中在最新几句；往上翻看时全部调亮方便阅读。
    private func opacity(forOffset offset: Int) -> Double {
        guard followLatest else { return 0.85 }
        switch session.lines.count - 1 - offset {
        case 0: return 1.0
        case 1: return 0.6
        default: return 0.35
        }
    }

    // MARK: - 工具栏（全部暗色）

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button { confirmEnd = true } label: { Label("结束", systemImage: "xmark") }
                // 挂在按钮上，弹窗会指向这个按钮
                .confirmationDialog("结束本次转录？", isPresented: $confirmEnd, titleVisibility: .visible) {
                    Button("结束并保存", role: .destructive) {
                        Task {
                            await session.stop()
                            dismiss()
                        }
                    }
                } message: {
                    Text("字幕会保存到历史记录，可导出 SRT。")
                }
        }
        ToolbarItem(placement: .principal) {
            HStack(spacing: 8) {
                Circle().fill(statusColor).frame(width: 7, height: 7)
                Text("\(session.movieTitle) · \(session.status.label)").lineLimit(1)
            }
            .font(.footnote)
            .foregroundStyle(tint.control)
        }
        ToolbarItem(placement: .topBarTrailing) {
            Button { showAdjust = true } label: { Label("亮度与颜色", systemImage: "slider.horizontal.3") }
        }
        ToolbarItemGroup(placement: .bottomBar) {
            Menu {
                Picker("翻译方式", selection: $settings.translationMode) {
                    ForEach(TranslationMode.allCases) { mode in
                        Label {
                            Text(verbatim: mode.label)
                            Text(verbatim: mode.detail)
                        } icon: {
                            Image(systemName: mode.icon)
                        }
                        .tag(mode)
                    }
                }
            } label: {
                Label("翻译方式：\(settings.translationMode.label)", systemImage: settings.translationMode.icon)
            }
            Button { session.togglePause() } label: {
                Label(session.status == .paused ? "继续" : "暂停",
                      systemImage: session.status == .paused ? "play.fill" : "pause.fill")
            }
            Button { settings.tint = tint.next } label: {
                Label("字幕颜色", systemImage: "circle.lefthalf.filled")
            }
        }
    }

    private var statusColor: Color {
        switch session.status {
        case .listening: Color(red: 0.25, green: 0.38, blue: 0.22)  // 暗绿
        case .paused, .connecting, .reconnecting: tint.secondary
        case .failed: Color(red: 0.45, green: 0.1, blue: 0.08)
        default: Color(white: 0.2)
        }
    }

    @ViewBuilder
    private var verticalBarProbe: some View {
        if #available(iOS 27.1, *) {
            VerticalBarProbe { hasVerticalBar = $0 }
        }
    }

    private func toggleControls() {
        withAnimation(.easeInOut(duration: 0.2)) { showControls.toggle() }
        if showControls { scheduleHide() }
    }

    private func scheduleHide() {
        hideTask?.cancel()
        hideTask = Task {
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: 0.4)) { showControls = false }
        }
    }

    // MARK: - 亮度与常亮

    private func enterCinema() {
        UIApplication.shared.isIdleTimerDisabled = true
        draftConfig = .init(source: session.languageMode.localeLanguage, target: settings.targetLanguage.localeLanguage)
        scheduleHide()
    }

    /// 拿到本视图所在窗口的屏幕后再调暗（不读取全局屏幕）
    private func applyBrightness() {
        guard let screen, savedBrightness == nil else { return }
        savedBrightness = screen.brightness
        screen.brightness = settings.cinemaBrightness
    }

    private func exitCinema() {
        session.autosave(force: true)
        UIApplication.shared.isIdleTimerDisabled = false
        if let savedBrightness { screen?.brightness = savedBrightness }
    }
}

/// 点说话人名字后的修正面板：点一个人物就完成，整段声音的标记一起替换。
/// 看电影时不能分心，所以只有一步，没有其他选项。
private struct SpeakerPicker: View {
    let session: SessionController
    let line: SubtitleLine
    @Environment(\.dismiss) private var dismiss
    @State private var customName = ""
    private var tint: CinemaTint { AppSettings.shared.tint }

    var body: some View {
        NavigationStack {
            List {
                let choices = session.speakerChoices
                ForEach(choices, id: \.name) { choice in
                    Button { pick(choice.name) } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(choice.name).foregroundStyle(tint.primary)
                                Text(choice.detail).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            }
                            Spacer()
                            if choice.name == line.speakerName {
                                Image(systemName: "checkmark").foregroundStyle(tint.control)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                if choices.isEmpty {
                    // 没有人物表时才需要打字
                    TextField("输入名字", text: $customName)
                        .submitLabel(.done)
                        .onSubmit {
                            let name = customName.trimmingCharacters(in: .whitespaces)
                            if !name.isEmpty { pick(name) }
                        }
                }
            }
            .scrollContentBackground(.hidden)
            .navigationTitle("这是谁？")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
            }
        }
        .tint(tint.control)
        .preferredColorScheme(.dark)
    }

    private func pick(_ name: String) {
        session.assignSpeaker(name, lineID: line.id, scope: .track)
        dismiss()
    }
}

/// 影院模式里的调节面板：屏幕亮度、字幕亮度、颜色、字号，改动立刻生效并记住。
private struct CinemaAdjustPanel: View {
    let onBrightnessChange: (CGFloat) -> Void
    @Bindable private var settings = AppSettings.shared
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("翻译方式", selection: $settings.translationMode) {
                        ForEach(TranslationMode.allCases) { Text(verbatim: $0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                } header: {
                    Text("翻译方式")
                } footer: {
                    Text(verbatim: settings.translationMode.detail)
                }
                Section {
                    slider("屏幕亮度", value: $settings.cinemaBrightness, range: 0...0.5, step: 0.01)
                        .onChange(of: settings.cinemaBrightness) { onBrightnessChange($1) }
                    slider("字幕亮度", value: $settings.subtitleOpacity, range: 0.2...1, step: 0.05)
                    slider("字号", value: $settings.fontScale, range: 0.7...1.8, step: 0.1)
                } footer: {
                    Text("屏幕亮度调到最低还觉得亮，可以再把字幕亮度调低。")
                }
                Section {
                    Picker("字幕颜色", selection: $settings.tint) {
                        ForEach(CinemaTint.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    Toggle("显示原文", isOn: $settings.showOriginal)
                        .disabled(settings.translationMode == .original)
                    Toggle("按说话人区分颜色", isOn: $settings.showSpeaker)
                } footer: {
                    Text("斜体、偏灰的是手机本机翻译的快速初稿，大模型译文出来后会替换。")
                }
            }
            .scrollContentBackground(.hidden)
            .navigationTitle("亮度与颜色")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
        .tint(settings.tint.control)
        .preferredColorScheme(.dark)
    }

    private func slider(_ title: String, value: Binding<Double>, range: ClosedRange<Double>, step: Double) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                Spacer()
                Text("\(Int(value.wrappedValue * 100))%").foregroundStyle(.secondary).monospacedDigit()
            }
            Slider(value: value, in: range, step: step)
        }
    }
}

/// 读取系统是否在侧边放了竖向工具栏（iOS 27.1+）
@available(iOS 27.1, *)
private struct VerticalBarProbe: View {
    @Environment(\.toolbarVerticalEdge) private var edge
    let onChange: (Bool) -> Void

    var body: some View {
        Color.clear.onChange(of: edge != nil, initial: true) { _, has in onChange(has) }
    }
}

/// 取得当前视图所在窗口场景的屏幕
private struct SceneScreenReader: UIViewRepresentable {
    let onScreen: (UIScreen) -> Void

    func makeUIView(context: Context) -> ReaderView { ReaderView(onScreen: onScreen) }
    func updateUIView(_ uiView: ReaderView, context: Context) {}

    final class ReaderView: UIView {
        let onScreen: (UIScreen) -> Void
        init(onScreen: @escaping (UIScreen) -> Void) {
            self.onScreen = onScreen
            super.init(frame: .zero)
        }
        required init?(coder: NSCoder) { fatalError() }
        override func didMoveToWindow() {
            super.didMoveToWindow()
            if let screen = window?.windowScene?.screen { onScreen(screen) }
        }
    }
}

struct SubtitleBlock: View {
    let line: SubtitleLine
    let tint: CinemaTint
    let scale: Double
    let showOriginal: Bool
    let showSpeaker: Bool
    /// 观影时的翻译方式；nil 表示历史回看（有什么显示什么）
    var mode: TranslationMode? = nil
    /// 最近几句：还在等翻译时显示「…」；更早没翻译过的句子直接显示原文
    var isRecent = true
    /// 点说话人名字修正（影院模式里才有）
    var onTapSpeaker: (() -> Void)? = nil

    /// 大字显示的是不是原文（这时下面就不再重复一遍原文）
    private var mainIsOriginal: Bool {
        if mode == .original { return true }
        if line.translation != nil || line.draft != nil || line.translationFailed { return false }
        return !(mode != nil && isRecent)
    }

    var body: some View {
        let speakerColor = showSpeaker ? tint.speakerColor(for: line) : tint.primary
        VStack(spacing: 6) {
            if showSpeaker, line.speaker != nil {
                let label = HStack(spacing: 5) {
                    Circle().fill(speakerColor).frame(width: 6 * scale, height: 6 * scale)
                    Text(line.speakerName ?? "说话人 \(line.speaker ?? "")")
                    if line.speakerManual == true {
                        Image(systemName: "checkmark").font(.system(size: 9 * scale, weight: .bold))
                    }
                }
                .font(.system(size: 13 * scale, weight: .medium))
                .foregroundStyle(speakerColor.opacity(0.85))
                if let onTapSpeaker {
                    Button(action: onTapSpeaker) {
                        label.padding(.horizontal, 10).padding(.vertical, 4).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("修改说话人")
                } else {
                    label
                }
            }
            Group {
                if mainIsOriginal {
                    Text(verbatim: line.original)
                } else if let zh = line.translation {
                    if !zh.isEmpty { Text(verbatim: zh) }
                } else if let draft = line.draft {
                    if mode == .llm {
                        // 本机快速初稿：换一种颜色并用斜体，大模型译文到了会替换并变回正常颜色
                        Text(verbatim: draft).italic().foregroundStyle(tint.draft)
                    } else {
                        // 只用手机翻译、或者历史回看时，它就是最终译文
                        Text(verbatim: draft)
                    }
                } else if line.translationFailed {
                    Text("（翻译失败）").opacity(0.5)
                } else {
                    Text("…").opacity(0.5)
                }
            }
            .font(.system(size: 24 * scale, weight: .medium))
            .foregroundStyle(speakerColor)

            if showOriginal && !mainIsOriginal {
                Text(line.original)
                    .font(.system(size: 16 * scale))
                    .foregroundStyle(tint.secondary)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
    }
}

/// 历史回看：和影院模式一样的居中双语字幕，加上片头信息、人物筛选和时间分段。
struct TranscriptView: View {
    let session: SavedSession
    @Bindable private var settings = AppSettings.shared
    @State private var filter: String?

    init(session: SavedSession) {
        self.session = session
    }

    private var tint: CinemaTint { settings.tint }
    private var lines: [SubtitleLine] { session.lines }

    /// 出场的人物（认出名字的），按台词数排序
    private var people: [(name: String, count: Int, sample: SubtitleLine)] {
        let named = lines.filter { $0.speakerName != nil }
        let groups = Dictionary(grouping: named, by: { $0.speakerName! })
        return groups.map { ($0.key, $0.value.count, $0.value[0]) }.sorted { $0.count > $1.count }
    }

    private var shown: [SubtitleLine] {
        guard let filter else { return lines }
        return lines.filter { $0.speakerName == filter }
    }

    var body: some View {
        ScrollView {
            let shown = self.shown
            let markers = markers(for: shown)
            LazyVStack(spacing: 26 * scale) {
                header
                ForEach(shown) { line in
                    if let marker = markers[line.id] {
                        TimeMarker(text: marker, tint: tint)
                    }
                    SubtitleBlock(line: line, tint: tint, scale: scale,
                                  showOriginal: settings.showOriginal, showSpeaker: settings.showSpeaker)
                }
                Text(filter == nil ? "— 完 —" : "— \(shown.count) 句 —")
                    .font(.footnote)
                    .foregroundStyle(tint.secondary.opacity(0.6))
                    .padding(.vertical, 30)
            }
            .padding(.horizontal, 28)
            .opacity(settings.subtitleOpacity)
        }
        .scrollIndicators(.hidden)
        .background(Color.black.ignoresSafeArea())
        .preferredColorScheme(.dark)
    }

    private var scale: Double { settings.fontScale * 0.9 }

    // MARK: 片头

    private var header: some View {
        VStack(spacing: 14) {
            Text(session.movieTitle)
                .font(.system(size: 28, weight: .semibold))
                .foregroundStyle(tint.primary)
                .multilineTextAlignment(.center)
            Text(stats)
                .font(.footnote.monospacedDigit())
                .foregroundStyle(tint.secondary)
            if !people.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        chip("全部", color: tint.primary, selected: filter == nil) { filter = nil }
                        ForEach(people, id: \.name) { p in
                            chip("\(p.name) \(p.count)", color: tint.speakerColor(for: p.sample),
                                 selected: filter == p.name) {
                                filter = filter == p.name ? nil : p.name
                            }
                        }
                    }
                    .padding(.horizontal, 2)
                }
                .scrollClipDisabled()
            }
            Rectangle().fill(tint.secondary.opacity(0.25)).frame(width: 40, height: 1)
                .padding(.top, 6)
        }
        .padding(.top, 24)
        .padding(.bottom, 10)
    }

    private var stats: String {
        let duration = (lines.last?.endMs ?? 0) / 60_000
        var parts = [session.date.formatted(date: .abbreviated, time: .shortened)]
        if duration > 0 { parts.append("\(duration) 分钟") }
        parts.append("\(lines.count) 句")
        return parts.joined(separator: " · ")
    }

    private func chip(_ title: String, color: Color, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Circle().fill(color).frame(width: 6, height: 6)
                Text(title)
            }
            .font(.footnote.weight(.medium))
            .foregroundStyle(selected ? color : tint.secondary)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Capsule().fill(Color(white: selected ? 0.12 : 0.06)))
        }
        .buttonStyle(.plain)
    }

    // MARK: 时间分段

    /// 第一句、和上一句隔了 45 秒以上、或距上个时间标记满 5 分钟时，插一个时间标记
    private func markers(for lines: [SubtitleLine]) -> [UUID: String] {
        var result: [UUID: String] = [:]
        var lastMarked = Int.min
        var prevEnd = Int.min
        for line in lines {
            if lastMarked == Int.min || line.startMs - prevEnd >= 45_000 || line.startMs - lastMarked >= 5 * 60_000 {
                result[line.id] = time(line.startMs)
                lastMarked = line.startMs
            }
            prevEnd = line.endMs
        }
        return result
    }

    private func time(_ ms: Int) -> String {
        let h = ms / 3_600_000, m = ms / 60_000 % 60, s = ms / 1000 % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%02d:%02d", m, s)
    }
}

private struct TimeMarker: View {
    let text: String
    let tint: CinemaTint

    var body: some View {
        HStack(spacing: 10) {
            Rectangle().fill(tint.secondary.opacity(0.2)).frame(height: 1)
            Text(text).font(.caption2.monospacedDigit()).foregroundStyle(tint.secondary.opacity(0.8))
            Rectangle().fill(tint.secondary.opacity(0.2)).frame(height: 1)
        }
        .frame(maxWidth: 260)
        .padding(.top, 6)
    }
}
