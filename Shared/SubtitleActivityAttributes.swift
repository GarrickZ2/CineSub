import ActivityKit
import Foundation

/// 锁屏 / 灵动岛实时活动的数据结构（App 与 Widget 扩展共用）。
struct SubtitleActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var original: String
        var translation: String
        var speaker: String?
        var isPaused: Bool
    }

    var movieTitle: String
    /// App 里选的界面语言（例如 zh-Hans），小组件按它显示自己的文案
    var uiLanguage: String = "zh-Hans"
}
