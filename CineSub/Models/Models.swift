import Foundation

// MARK: - TMDB

struct TMDBMovie: Codable, Identifiable, Hashable {
    let id: Int
    let title: String
    let originalTitle: String?
    let originalLanguage: String?
    let releaseDate: String?
    let overview: String?
    let posterPath: String?

    var year: String? {
        guard let releaseDate, releaseDate.count >= 4 else { return nil }
        return String(releaseDate.prefix(4))
    }

    var posterURL: URL? {
        posterPath.flatMap { URL(string: "https://image.tmdb.org/t/p/w342\($0)") }
    }

    /// 没有 TMDB 时手动输入片名用的占位影片
    static func manual(_ title: String) -> TMDBMovie {
        TMDBMovie(id: 0, title: title, originalTitle: nil, originalLanguage: nil,
                  releaseDate: nil, overview: nil, posterPath: nil)
    }
}

struct TMDBCastMember: Codable, Hashable {
    let name: String
    let character: String?
    let order: Int?
}

struct TMDBMovieDetail {
    var movie: TMDBMovie
    var englishOverview: String?
    var genres: [String]
    var cast: [TMDBCastMember]
}

// MARK: - 影片背景卡

struct FilmBrief: Codable, Hashable {
    struct Character: Codable, Hashable {
        var name: String          // 原文名，如 "Walter White"
        var zh: String            // 中文译名
        var description: String   // 身份与关系
    }

    struct Term: Codable, Hashable {
        var source: String
        var target: String
    }

    var synopsis: String
    var tone: String
    var characters: [Character]
    var glossary: [Term]

    /// 给语音识别用的上下文（Soniox context 对象）
    func sonioxContext(title: String, originalTitle: String?) -> [String: Any] {
        var general: [[String: String]] = [["key": "domain", "value": "film dialogue"]]
        general.append(["key": "title", "value": originalTitle ?? title])
        var terms = characters.flatMap { c -> [String] in
            // 全名 + 名字的各个部分都有助于识别
            [c.name] + c.name.split(separator: " ").map(String.init).filter { $0.count > 2 }
        }
        terms += glossary.map(\.source)
        var seen = Set<String>()
        terms = terms.filter { seen.insert($0).inserted }
        return [
            "general": general,
            "text": String(synopsis.prefix(3000)),
            "terms": Array(terms.prefix(150)),
        ]
    }
}

// MARK: - 字幕

struct SubtitleLine: Codable, Identifiable, Hashable {
    var id = UUID()
    var index: Int
    var startMs: Int
    var endMs: Int
    var speaker: String?
    var speakerName: String?
    /// 用户手动指定了这一句是谁说的（大模型的判断不再覆盖它）
    var speakerManual: Bool?
    var language: String?
    var original: String
    var translation: String?
    /// 手机本机翻译的快速初稿，大模型译文出来前先顶上
    var draft: String?
    var translationFailed = false
}

struct SavedSession: Codable, Identifiable, Hashable {
    var id: UUID
    var movieTitle: String
    var date: Date
    var lines: [SubtitleLine]
}

/// 影片原声语言，用作 Soniox 的识别提示。默认按 TMDB 的原始语言自动选好。
enum LanguageMode: String, CaseIterable, Identifiable {
    case auto, en, ja, ko, zh, yue, fr, de, es, it, pt, ru, th, vi, hi, id, tr, ar

    var id: String { rawValue }

    var label: String {
        switch self {
        case .auto: L("自动识别")
        case .en: L("英语")
        case .ja: L("日语")
        case .ko: L("韩语")
        case .zh: L("普通话")
        case .yue: L("粤语")
        case .fr: L("法语")
        case .de: L("德语")
        case .es: L("西班牙语")
        case .it: L("意大利语")
        case .pt: L("葡萄牙语")
        case .ru: L("俄语")
        case .th: L("泰语")
        case .vi: L("越南语")
        case .hi: L("印地语")
        case .id: L("印尼语")
        case .tr: L("土耳其语")
        case .ar: L("阿拉伯语")
        }
    }

    /// 提示 Soniox 优先识别的语言。电影里常夹英语，所以非英语片也带上 en。
    /// 自动识别时不给提示，由 Soniox 在全部语言里判断。
    var hints: [String] {
        switch self {
        case .auto: []
        case .en: ["en"]
        case .yue: ["yue", "zh", "en"]
        default: [rawValue, "en"]
        }
    }

    /// 给 Apple 本机翻译用的源语言；nil 表示让系统自己判断（自动识别或本机不支持的语种）
    var localeLanguage: Locale.Language? {
        switch self {
        case .auto, .yue, .hi: nil
        case .zh: Locale.Language(identifier: "zh-Hans")
        default: Locale.Language(identifier: rawValue)
        }
    }

    static func from(tmdbLanguage: String?) -> LanguageMode {
        switch tmdbLanguage {
        case "cn": .yue          // TMDB 用 cn 表示粤语
        case "in": .id
        case let code?: LanguageMode(rawValue: code) ?? .auto
        case nil: .auto
        }
    }
}

/// 界面语言（i18n）。文案都写成 Text("中文") / String(localized:) 的形式，
/// 构建时会被收集进 Localizable.xcstrings；加一种界面语言 = 在那里补齐翻译，再加进 supported。
enum AppLanguage {
    static let fallback = "zh-Hans"
    static let supported: Set<String> = ["zh-Hans"]

    /// 当前界面语言（跟随翻译语言）
    /// 直接读 UserDefaults（和 AppSettings 存的是同一个键），这样任何线程都能调用
    static var locale: Locale {
        let target = TargetLanguage(rawValue: UserDefaults.standard.string(forKey: "targetLanguage") ?? "") ?? .fromDevice
        return target.uiLocale
    }
}

/// 代码里（非 SwiftUI Text）用的界面文案：按 App 自己选的界面语言取翻译，而不是手机系统语言。
/// 字面量会被编译器收集进 Localizable.xcstrings。
func L(_ key: String.LocalizationValue) -> String {
    String(localized: LocalizedStringResource(key, locale: AppLanguage.locale))
}

/// 观影时的翻译方式，可以随时切换。
enum TranslationMode: String, CaseIterable, Identifiable {
    /// 只显示原文（只用语音识别，不花翻译的钱）
    case original
    /// 手机本机翻译（免费、快，质量一般）
    case machine
    /// 大模型结合剧情上下文翻译（会先显示本机初稿）
    case llm

    var id: String { rawValue }

    var label: String {
        switch self {
        case .original: L("只看原文")
        case .machine: L("手机翻译")
        case .llm: L("大模型翻译")
        }
    }

    var detail: String {
        switch self {
        case .original: L("只显示识别出的原文，不翻译")
        case .machine: L("iPhone 本机翻译，免费，人名和语气一般")
        case .llm: L("结合剧情和前文翻译，能认出说话人")
        }
    }

    var icon: String {
        switch self {
        case .original: "text.bubble"
        case .machine: "iphone"
        case .llm: "sparkles"
        }
    }
}

/// 字幕翻译成的目标语言。
enum TargetLanguage: String, CaseIterable, Identifiable {
    case zhHans, zhHant, en, ja, ko

    var id: String { rawValue }

    var label: String {
        switch self {
        case .zhHans: "简体中文"
        case .zhHant: "繁體中文"
        case .en: "English"
        case .ja: "日本語"
        case .ko: "한국어"
        }
    }

    /// 首次使用时按手机系统语言猜一个；系统语言不在支持范围内就用英语
    static var fromDevice: TargetLanguage {
        let id = Locale.preferredLanguages.first ?? "zh-Hans"
        if id.hasPrefix("zh-Hant") || id.hasPrefix("zh-TW") || id.hasPrefix("zh-HK") || id.hasPrefix("zh-MO") { return .zhHant }
        if id.hasPrefix("zh") { return .zhHans }
        if id.hasPrefix("ja") { return .ja }
        if id.hasPrefix("ko") { return .ko }
        return .en
    }

    /// 界面语言跟随翻译语言；界面还没翻译的语言先用简体中文
    var uiLocale: Locale {
        let id = switch self {
        case .zhHans: "zh-Hans"
        case .zhHant: "zh-Hant"
        case .en: "en"
        case .ja: "ja"
        case .ko: "ko"
        }
        return AppLanguage.supported.contains(id) ? Locale(identifier: id) : Locale(identifier: AppLanguage.fallback)
    }

    /// 给 Apple 本机翻译用的语言
    var localeLanguage: Locale.Language {
        switch self {
        case .zhHans: Locale.Language(identifier: "zh-Hans")
        case .zhHant: Locale.Language(identifier: "zh-Hant")
        case .en: Locale.Language(identifier: "en")
        case .ja: Locale.Language(identifier: "ja")
        case .ko: Locale.Language(identifier: "ko")
        }
    }

    /// 写进提示词里的语言名
    var promptName: String {
        switch self {
        case .zhHans: "简体中文"
        case .zhHant: "繁体中文（台湾/香港用语）"
        case .en: "英语（English）"
        case .ja: "日语（日本語）"
        case .ko: "韩语（한국어）"
        }
    }
}
