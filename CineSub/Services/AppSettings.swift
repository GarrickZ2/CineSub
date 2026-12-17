import Foundation
import Observation
import Security

/// API Key 存在钥匙串里；AfterFirstUnlock 让锁屏后台转录时也能读取。
enum KeychainStore {
    private static let service = "com.garrickz2.cinesub"

    private static func base(_ key: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: key]
    }

    static func get(_ key: String) -> String {
        var q = base(key)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data else { return "" }
        return String(data: data, encoding: .utf8) ?? ""
    }

    static func set(_ value: String, for key: String) {
        SecItemDelete(base(key) as CFDictionary)
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        var add = base(key)
        add[kSecValueData as String] = Data(trimmed.utf8)
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(add as CFDictionary, nil)
    }
}

@Observable
@MainActor
final class AppSettings {
    static let shared = AppSettings()

    private let defaults = UserDefaults.standard

    var sonioxKey: String { didSet { KeychainStore.set(sonioxKey, for: "soniox") } }
    var openRouterKey: String { didSet { KeychainStore.set(openRouterKey, for: "openrouter") } }
    var tmdbKey: String { didSet { KeychainStore.set(tmdbKey, for: "tmdb") } }

    /// 实时翻译用的模型（OpenRouter 模型 ID）
    var translationModel: String { didSet { defaults.set(translationModel, forKey: "translationModel") } }
    /// 生成影片背景、剧情摘要用的模型
    var briefModel: String { didSet { defaults.set(briefModel, forKey: "briefModel") } }
    var sonioxModel: String { didSet { defaults.set(sonioxModel, forKey: "sonioxModel") } }

    var targetLanguage: TargetLanguage { didSet { defaults.set(targetLanguage.rawValue, forKey: "targetLanguage") } }
    var tint: CinemaTint { didSet { defaults.set(tint.rawValue, forKey: "tint") } }
    var fontScale: Double { didSet { defaults.set(fontScale, forKey: "fontScale") } }
    /// 进入影院模式时的屏幕亮度（0~1）
    var cinemaBrightness: Double { didSet { defaults.set(cinemaBrightness, forKey: "cinemaBrightness") } }
    /// 字幕整体亮度（0.2–1），屏幕亮度调到最低还嫌亮时再压暗字幕本身
    var subtitleOpacity: Double { didSet { defaults.set(subtitleOpacity, forKey: "subtitleOpacity") } }
    var translationMode: TranslationMode { didSet { defaults.set(translationMode.rawValue, forKey: "translationMode") } }
    var showOriginal: Bool { didSet { defaults.set(showOriginal, forKey: "showOriginal") } }
    var showSpeaker: Bool { didSet { defaults.set(showSpeaker, forKey: "showSpeaker") } }
    /// 是否完成过首次引导
    var onboarded: Bool { didSet { defaults.set(onboarded, forKey: "onboarded") } }

    /// 必需的两个 Key 是否齐全
    var isReady: Bool { !sonioxKey.isEmpty && !openRouterKey.isEmpty }

    static let defaultModel = "deepseek/deepseek-v4.1-flash-1017"

    /// 常用模型，设置里一键切换
    static let modelPresets: [(id: String, label: String)] = [
        ("deepseek/deepseek-v4.1-flash-1017", L("DeepSeek V4.1 Flash 1017（默认）")),
        ("deepseek/deepseek-v4.1-flash-1214", L("DeepSeek V4.1 Flash 1214（最新）")),
        ("deepseek/deepseek-v3.2", "DeepSeek V3.2"),
    ]

    /// 旧版本的默认模型（DeepSeek V3，没有缓存折扣）自动换成新默认
    private static func migrated(_ stored: String?) -> String? {
        stored == "deepseek/deepseek-chat" ? nil : stored
    }

    private init() {
        sonioxKey = KeychainStore.get("soniox")
        openRouterKey = KeychainStore.get("openrouter")
        tmdbKey = KeychainStore.get("tmdb")
        translationModel = Self.migrated(defaults.string(forKey: "translationModel")) ?? Self.defaultModel
        briefModel = Self.migrated(defaults.string(forKey: "briefModel")) ?? Self.defaultModel
        sonioxModel = defaults.string(forKey: "sonioxModel") ?? "stt-rt-v6"
        targetLanguage = TargetLanguage(rawValue: defaults.string(forKey: "targetLanguage") ?? "") ?? .fromDevice
        tint = CinemaTint(rawValue: defaults.string(forKey: "tint") ?? "") ?? .amber
        fontScale = defaults.object(forKey: "fontScale") as? Double ?? 1.0
        cinemaBrightness = defaults.object(forKey: "cinemaBrightness") as? Double ?? 0.05
        subtitleOpacity = defaults.object(forKey: "subtitleOpacity") as? Double ?? 1.0
        showOriginal = defaults.object(forKey: "showOriginal") as? Bool ?? true
        translationMode = TranslationMode(rawValue: defaults.string(forKey: "translationMode") ?? "") ?? .llm
        showSpeaker = defaults.object(forKey: "showSpeaker") as? Bool ?? true
        onboarded = defaults.bool(forKey: "onboarded")
    }
}
