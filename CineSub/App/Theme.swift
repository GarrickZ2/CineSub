import SwiftUI

enum Theme {
    /// 普通界面的强调色：偏暗的琥珀色，避免刺眼。
    static let accent = Color(red: 0.86, green: 0.62, blue: 0.30)
}

/// 影院模式的字幕配色。全部是低亮度颜色，纯黑背景下不会照亮周围。
enum CinemaTint: String, CaseIterable, Codable, Identifiable {
    case amber, red, gray

    var id: String { rawValue }

    var label: String {
        switch self {
        case .amber: L("琥珀")
        case .red: L("暗红")
        case .gray: L("暗灰")
        }
    }

    /// 中文译文颜色
    var primary: Color {
        switch self {
        case .amber: Color(red: 0.62, green: 0.44, blue: 0.20)
        case .red: Color(red: 0.55, green: 0.13, blue: 0.10)
        case .gray: Color(white: 0.50)
        }
    }

    /// 本机快速初稿的颜色：和正式译文明显不同、偏冷偏灰，一看就知道是草稿
    var draft: Color {
        switch self {
        case .amber: Color(red: 0.33, green: 0.35, blue: 0.37)
        case .red: Color(red: 0.36, green: 0.26, blue: 0.30)
        case .gray: Color(white: 0.34)
        }
    }

    /// 原文颜色（比译文更暗）
    var secondary: Color {
        switch self {
        case .amber: Color(red: 0.36, green: 0.30, blue: 0.22)
        case .red: Color(red: 0.34, green: 0.10, blue: 0.08)
        case .gray: Color(white: 0.30)
        }
    }

    /// 控件颜色
    var control: Color { secondary }

    /// 不同说话人用不同颜色（同样是低亮度）。暗红模式为了保护暗适应，统一用红色。
    /// 按「人」上色：认出名字的按名字（同一个人在不同说话人轨上也同色），否则按说话人轨编号
    func speakerColor(for line: SubtitleLine) -> Color {
        if let name = line.speakerName {
            // 稳定的字符串哈希（Swift 自带的 hashValue 每次启动都不一样）
            let h = name.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0x7fffffff }
            return speakerColor(String(h % 997 + 1))
        }
        return speakerColor(line.speaker)
    }

    func speakerColor(_ speaker: String?) -> Color {
        guard let speaker, let n = Int(speaker) else { return primary }
        let palette: [Color]
        switch self {
        case .amber:
            palette = [
                Color(red: 0.62, green: 0.44, blue: 0.20),  // 琥珀
                Color(red: 0.24, green: 0.48, blue: 0.50),  // 暗青
                Color(red: 0.50, green: 0.38, blue: 0.60),  // 暗紫
                Color(red: 0.40, green: 0.52, blue: 0.28),  // 暗绿
                Color(red: 0.60, green: 0.32, blue: 0.36),  // 暗玫瑰
            ]
        case .gray:
            palette = [Color(white: 0.50), Color(red: 0.36, green: 0.44, blue: 0.52),
                       Color(red: 0.50, green: 0.44, blue: 0.36), Color(red: 0.40, green: 0.48, blue: 0.40)]
        case .red:
            return primary
        }
        return palette[(max(n, 1) - 1) % palette.count]
    }

    var next: CinemaTint {
        let all = CinemaTint.allCases
        return all[(all.firstIndex(of: self)! + 1) % all.count]
    }
}
