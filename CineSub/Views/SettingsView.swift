import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable private var settings = AppSettings.shared
    @State private var demo: SessionController?
    @State private var showOnboarding = false

    private func key(for service: KeyValidator.Service) -> String {
        switch service {
        case .soniox: settings.sonioxKey
        case .openRouter: settings.openRouterKey
        case .tmdb: settings.tmdbKey
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ForEach(KeyValidator.Service.allCases) { service in
                        NavigationLink {
                            KeyEditPage(service: service)
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: service.icon)
                                    .foregroundStyle(Theme.accent)
                                    .frame(width: 26)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(service.name)
                                    Text(service.role).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text(key(for: service).isEmpty ? (service.isOptional ? "未配置（可选）" : "未配置") : "已配置")
                                    .font(.subheadline)
                                    .foregroundStyle(key(for: service).isEmpty ? Color(red: 0.85, green: 0.45, blue: 0.35) : .secondary)
                            }
                        }
                    }
                    Button("重新运行配置引导") { showOnboarding = true }
                } header: {
                    Text("服务与 API Key")
                } footer: {
                    Text("Key 只保存在本机钥匙串，可随时点进去验证或更换。")
                }

                Section {
                    Picker("字幕翻译成", selection: $settings.targetLanguage) {
                        ForEach(TargetLanguage.allCases) { Text($0.label).tag($0) }
                    }
                    Picker("翻译方式", selection: $settings.translationMode) {
                        ForEach(TranslationMode.allCases) { Text(verbatim: $0.label).tag($0) }
                    }
                    LabeledContent("界面语言", value: Locale(identifier: settings.targetLanguage.uiLocale.identifier)
                        .localizedString(forIdentifier: settings.targetLanguage.uiLocale.identifier) ?? "简体中文")
                } header: {
                    Text("语言")
                } footer: {
                    Text("翻译方式在观影时也能从底栏随时切换。界面语言跟随翻译语言，目前界面只有简体中文。影片原声语言会在选片时按 TMDB 资料自动判断。")
                }

                Section {
                    Menu {
                        ForEach(AppSettings.modelPresets, id: \.id) { preset in
                            Button {
                                settings.translationModel = preset.id
                                settings.briefModel = preset.id
                            } label: {
                                if settings.translationModel == preset.id {
                                    Label(preset.label, systemImage: "checkmark")
                                } else {
                                    Text(preset.label)
                                }
                            }
                        }
                    } label: {
                        LabeledContent("常用模型", value: AppSettings.modelPresets.first { $0.id == settings.translationModel }?.label ?? "自定义")
                    }
                    LabeledContent("实时翻译") {
                        TextField("模型", text: $settings.translationModel).multilineTextAlignment(.trailing)
                    }
                    LabeledContent("背景 / 摘要") {
                        TextField("模型", text: $settings.briefModel).multilineTextAlignment(.trailing)
                    }
                    LabeledContent("语音识别") {
                        TextField("模型", text: $settings.sonioxModel).multilineTextAlignment(.trailing)
                    }
                } header: {
                    Text("模型")
                } footer: {
                    Text("选「常用模型」会同时设置翻译和背景 / 摘要；也可以直接填 OpenRouter 的模型 ID。")
                }
                .font(.callout)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)

                Section("影院模式") {
                    Picker("字幕颜色", selection: $settings.tint) {
                        ForEach(CinemaTint.allCases) { Text($0.label).tag($0) }
                    }
                    VStack(alignment: .leading) {
                        Text("字号 \(Int(settings.fontScale * 100))%")
                        Slider(value: $settings.fontScale, in: 0.7...1.8, step: 0.1)
                    }
                    VStack(alignment: .leading) {
                        Text("屏幕亮度 \(Int(settings.cinemaBrightness * 100))%")
                        Slider(value: $settings.cinemaBrightness, in: 0...0.5, step: 0.01)
                    }
                    VStack(alignment: .leading) {
                        Text("字幕亮度 \(Int(settings.subtitleOpacity * 100))%")
                        Slider(value: $settings.subtitleOpacity, in: 0.2...1, step: 0.05)
                    }
                    Toggle("显示原文", isOn: $settings.showOriginal)
                    Toggle("显示说话人（较有把握时）", isOn: $settings.showSpeaker)
                    Button("预览影院模式（演示数据）") { demo = SessionController.demo() }
                }
            }
            .navigationTitle("设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } }
            }
            .fullScreenCover(item: $demo) { CinemaView(session: $0) }
            .fullScreenCover(isPresented: $showOnboarding) { OnboardingView() }
        }
    }
}

/// 设置里单个服务的 Key 页面：复用引导里的说明、获取步骤和验证
struct KeyEditPage: View {
    let service: KeyValidator.Service
    @Environment(\.dismiss) private var dismiss
    @Bindable private var settings = AppSettings.shared

    var body: some View {
        KeyStep(service: service, key: binding, next: { dismiss() }, nextTitle: "完成")
            .background(Color.black.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
    }

    private var binding: Binding<String> {
        switch service {
        case .soniox: $settings.sonioxKey
        case .openRouter: $settings.openRouterKey
        case .tmdb: $settings.tmdbKey
        }
    }
}
