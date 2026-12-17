import SwiftUI

/// 首次启动引导：选语言 → 介绍 → Soniox → OpenRouter → TMDB（可跳过）→ 完成
struct OnboardingView: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable private var settings = AppSettings.shared
    @State private var step = 0

    private let services = KeyValidator.Service.allCases
    /// 0 选语言，1 介绍，2... 各个 Key，最后一步完成
    private let firstKeyStep = 2
    private var lastStep: Int { services.count + firstKeyStep }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // 进度条
                HStack(spacing: 6) {
                    ForEach(0...lastStep, id: \.self) { i in
                        Capsule()
                            .fill(i <= step ? Theme.accent : Color(white: 0.2))
                            .frame(height: 4)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.top, 8)

                Group {
                    if step == 0 {
                        LanguageStep { withAnimation { step = 1 } }
                    } else if step == 1 {
                        WelcomeStep { withAnimation { step = 2 } }
                    } else if step < lastStep {
                        let service = services[step - firstKeyStep]
                        KeyStep(service: service, key: binding(for: service)) {
                            withAnimation { step += 1 }
                        }
                        .id(step)
                    } else {
                        DoneStep {
                            settings.onboarded = true
                            dismiss()
                        }
                    }
                }
                .transition(.asymmetric(insertion: .move(edge: .trailing), removal: .move(edge: .leading)).combined(with: .opacity))
            }
            .background(Color.black.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            // 用系统工具栏：普通 iPhone 在顶部，iPhone Duo 会放进侧边竖栏
            .toolbar {
                if step > 0 && step < lastStep {
                    ToolbarItem(placement: .topBarLeading) {
                        Button { withAnimation { step -= 1 } } label: {
                            Label("上一步", systemImage: "chevron.left")
                        }
                    }
                }
                if step > 0 && step < lastStep {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            settings.onboarded = true
                            dismiss()
                        } label: {
                            Label("稍后配置", systemImage: "forward.end")
                        }
                    }
                }
            }
        }
    }

    private func binding(for service: KeyValidator.Service) -> Binding<String> {
        switch service {
        case .soniox: $settings.sonioxKey
        case .openRouter: $settings.openRouterKey
        case .tmdb: $settings.tmdbKey
        }
    }
}

/// 第一步：选字幕翻译成什么语言，同时作为 App 的界面语言
private struct LanguageStep: View {
    let next: () -> Void
    @Bindable private var settings = AppSettings.shared

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                Image(systemName: "globe")
                    .font(.system(size: 56))
                    .foregroundStyle(Theme.accent)
                VStack(spacing: 8) {
                    Text("字幕翻译成").font(.largeTitle.bold())
                    // 这一页还不知道用户懂什么语言，所以额外给一行英文
                    Text(verbatim: "Translate subtitles into").foregroundStyle(.secondary)
                }
                VStack(spacing: 0) {
                    ForEach(TargetLanguage.allCases) { lang in
                        Button { settings.targetLanguage = lang } label: {
                            HStack {
                                Text(verbatim: lang.label).font(.title3)
                                Spacer()
                                if settings.targetLanguage == lang {
                                    Image(systemName: "checkmark").foregroundStyle(Theme.accent)
                                }
                            }
                            .padding(.vertical, 14)
                            .padding(.horizontal, 18)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        if lang != TargetLanguage.allCases.last {
                            Divider().padding(.leading, 18)
                        }
                    }
                }
                .background(Color(white: 0.07), in: RoundedRectangle(cornerRadius: 14))
                Text("也会作为 App 的界面语言。目前界面只有简体中文，其他语言会陆续支持；之后可以在设置里修改。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .padding(28)
            .padding(.top, 20)
        }
        .safeAreaInset(edge: .bottom) {
            PrimaryButton(title: "继续", action: next)
                .padding(.horizontal, 28)
                .padding(.bottom, 8)
                .background(Color.black)
        }
    }
}

private struct WelcomeStep: View {
    let next: () -> Void

    var body: some View {
        ScrollView {
        VStack(spacing: 28) {
            Image(systemName: "captions.bubble")
                .font(.system(size: 64))
                .foregroundStyle(Theme.accent)
            VStack(spacing: 10) {
                Text(verbatim: "CineSub").font(.largeTitle.bold())
                Text("看没有字幕的电影时，手机听对白，实时显示双语字幕")
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
            }
            VStack(alignment: .leading, spacing: 16) {
                Feature(icon: "waveform", title: "听", text: "Soniox 实时识别英语、日语、韩语，并区分说话人")
                Feature(icon: "character.book.closed", title: "译", text: "DeepSeek 结合剧情背景和前文对白翻译，人名译法前后统一")
                Feature(icon: "moon", title: "暗", text: "影院模式纯黑低亮度，不打扰身边的人；锁屏也能继续")
            }
            .padding(.horizontal, 8)
            Text("开始前需要配置几个服务的 API Key，大约 5 分钟。Key 只保存在这台手机的钥匙串里。")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(28)
        .padding(.top, 20)
        }
        .safeAreaInset(edge: .bottom) {
            PrimaryButton(title: "开始配置", action: next)
                .padding(.horizontal, 28)
                .padding(.bottom, 8)
                .background(Color.black)
        }
    }
}

private struct Feature: View {
    let icon: String
    let title: String
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(Theme.accent)
                .frame(width: 30)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(text).font(.subheadline).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
    }
}

struct KeyStep: View {
    let service: KeyValidator.Service
    @Binding var key: String
    let next: () -> Void
    var nextTitle: LocalizedStringKey = "下一步"

    @State private var checking = false
    @State private var result: Result<String, Error>?

    private var verified: Bool {
        if case .success = result { return true }
        return false
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                HStack(spacing: 12) {
                    Image(systemName: service.icon)
                        .font(.title2)
                        .foregroundStyle(Theme.accent)
                        .frame(width: 48, height: 48)
                        .background(Color(white: 0.1), in: RoundedRectangle(cornerRadius: 12))
                    VStack(alignment: .leading) {
                        Text(service.name).font(.title2.bold())
                        Text(service.role + (service.isOptional ? " · 可选" : ""))
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.top, 16)

                Text(service.explanation)
                    .foregroundStyle(.secondary)

                VStack(alignment: .leading, spacing: 12) {
                    ForEach(Array(service.steps.enumerated()), id: \.offset) { i, s in
                        HStack(alignment: .top, spacing: 10) {
                            Text("\(i + 1)")
                                .font(.caption.bold())
                                .frame(width: 22, height: 22)
                                .background(Color(white: 0.15), in: Circle())
                            Text(s).font(.subheadline)
                        }
                    }
                    Link(destination: service.signupURL) {
                        Label("打开 \(service.name) 网站", systemImage: "arrow.up.right.square")
                            .font(.subheadline.weight(.medium))
                    }
                    .padding(.top, 4)
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(white: 0.07), in: RoundedRectangle(cornerRadius: 14))

                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        SecureField("粘贴 \(service.name) Key", text: $key)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .submitLabel(.go)
                            .onSubmit { Task { await check() } }
                        if !key.isEmpty {
                            Button { key = ""; result = nil } label: {
                                Image(systemName: "xmark.circle.fill").foregroundStyle(.tertiary)
                            }
                        }
                    }
                    .padding(14)
                    .background(Color(white: 0.1), in: RoundedRectangle(cornerRadius: 12))
                    .onChange(of: key) { result = nil }

                    if key.isEmpty {
                        PasteButton(payloadType: String.self) { strings in
                            if let s = strings.first { key = s.trimmingCharacters(in: .whitespacesAndNewlines) }
                        }
                        .labelStyle(.titleAndIcon)
                        .tint(Color(white: 0.2))
                    }

                    statusView
                }
            }
            .padding(.horizontal, 28)
            .padding(.bottom, 28)
        }
        .scrollDismissesKeyboard(.interactively)
        // 按钮固定在底部，键盘弹出时会跟着上移
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 12) {
                if verified {
                    PrimaryButton(title: nextTitle, action: next)
                } else {
                    PrimaryButton(title: checking ? "验证中…" : "验证 Key", disabled: key.isEmpty || checking) {
                        Task { await check() }
                    }
                }
                if service.isOptional && !verified {
                    Button("跳过，之后手动输入片名", action: next)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else if !verified && result != nil {
                    Button("暂时跳过", action: next)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 8)
            .background(Color.black)
        }
        .task {
            // 已经填过的 Key 自动验证一次
            if !key.isEmpty && result == nil { await check() }
        }
    }

    @ViewBuilder
    private var statusView: some View {
        switch result {
        case .success(let msg):
            Label(msg, systemImage: "checkmark.circle.fill")
                .foregroundStyle(Color(red: 0.45, green: 0.7, blue: 0.4))
                .font(.subheadline)
        case .failure(let err):
            Label(err.localizedDescription, systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(Color(red: 0.85, green: 0.4, blue: 0.35))
                .font(.subheadline)
        case nil:
            EmptyView()
        }
    }

    private func check() async {
        checking = true
        defer { checking = false }
        do {
            result = .success(try await KeyValidator.validate(service, key: key))
        } catch {
            result = .failure(error)
        }
    }
}

private struct DoneStep: View {
    let done: () -> Void
    private var settings = AppSettings.shared

    init(done: @escaping () -> Void) { self.done = done }

    var body: some View {
        ScrollView {
        VStack(spacing: 24) {
            Image(systemName: "checkmark.circle")
                .font(.system(size: 64))
                .foregroundStyle(Theme.accent)
            Text("配置完成").font(.largeTitle.bold())
            VStack(alignment: .leading, spacing: 10) {
                row("语音识别", ok: !settings.sonioxKey.isEmpty)
                row("翻译", ok: !settings.openRouterKey.isEmpty)
                row("电影资料", ok: !settings.tmdbKey.isEmpty, optional: true)
            }
            .padding(18)
            .background(Color(white: 0.07), in: RoundedRectangle(cornerRadius: 14))
            VStack(alignment: .leading, spacing: 8) {
                Text("使用小贴士").font(.headline)
                Text("• 手机放在离电视喇叭近一点的地方，识别会更准")
                Text("• 开场前先「生成影片背景」，人名会翻得更统一")
                Text("• 电影暂停时点暂停，不计费，字幕时间轴也会对齐")
                Text("• 三小时连续使用较耗电，建议边看边充电")
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            Text("以后可以在右上角「设置」里修改 Key。")
                .font(.footnote).foregroundStyle(.secondary)
        }
        .padding(28)
        .padding(.top, 20)
        }
        .safeAreaInset(edge: .bottom) {
            PrimaryButton(title: "开始使用", action: done)
                .padding(.horizontal, 28)
                .padding(.bottom, 8)
                .background(Color.black)
        }
    }

    private func row(_ title: String, ok: Bool, optional: Bool = false) -> some View {
        HStack {
            Image(systemName: ok ? "checkmark.circle.fill" : "circle.dashed")
                .foregroundStyle(ok ? Color(red: 0.45, green: 0.7, blue: 0.4) : .secondary)
            Text(title)
            Spacer()
            Text(ok ? "已配置" : (optional ? "未配置（可选）" : "未配置")).foregroundStyle(.secondary)
        }
    }
}

struct PrimaryButton: View {
    let title: LocalizedStringKey
    var disabled = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.headline)
                .foregroundStyle(.black)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
                .background(Theme.accent.opacity(disabled ? 0.35 : 1), in: RoundedRectangle(cornerRadius: 14))
        }
        .disabled(disabled)
    }
}
