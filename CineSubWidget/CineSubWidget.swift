import ActivityKit
import SwiftUI
import WidgetKit

@main
struct CineSubWidgetBundle: WidgetBundle {
    var body: some Widget {
        SubtitleLiveActivity()
    }
}

/// 锁屏与灵动岛上的实时字幕。暗色、低对比，避免在影院里发光。
struct SubtitleLiveActivity: Widget {
    private let amber = Color(red: 0.62, green: 0.44, blue: 0.20)
    private let dim = Color(red: 0.36, green: 0.30, blue: 0.22)

    var body: some WidgetConfiguration {
        ActivityConfiguration(for: SubtitleActivityAttributes.self) { context in
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Image(systemName: context.state.isPaused ? "pause.fill" : "waveform")
                    Text(context.attributes.movieTitle).lineLimit(1)
                    Spacer()
                    if let s = context.state.speaker { Text(s) }
                }
                .font(.caption2)
                .foregroundStyle(dim)
                caption(context)
                    .font(.body.weight(.medium))
                    .foregroundStyle(amber)
                    .lineLimit(2)
                if !context.state.original.isEmpty {
                    Text(context.state.original)
                        .font(.caption)
                        .foregroundStyle(dim)
                        .lineLimit(2)
                }
            }
            .padding(14)
            .environment(\.locale, Locale(identifier: context.attributes.uiLanguage))
            .activityBackgroundTint(.black)
            .activitySystemActionForegroundColor(dim)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 4) {
                        caption(context).foregroundStyle(amber).lineLimit(2)
                        Text(context.state.original).font(.caption).foregroundStyle(dim).lineLimit(1)
                    }
                    .environment(\.locale, Locale(identifier: context.attributes.uiLanguage))
                }
            } compactLeading: {
                Image(systemName: "captions.bubble").foregroundStyle(dim)
            } compactTrailing: {
                Image(systemName: context.state.isPaused ? "pause.fill" : "waveform").foregroundStyle(dim)
            } minimal: {
                Image(systemName: "captions.bubble").foregroundStyle(dim)
            }
        }
    }

    /// 还没有字幕时显示状态提示（这些文案在小组件自己的 Localizable.xcstrings 里）
    @ViewBuilder
    private func caption(_ context: ActivityViewContext<SubtitleActivityAttributes>) -> some View {
        if !context.state.translation.isEmpty {
            Text(verbatim: context.state.translation)
        } else if context.state.isPaused {
            Text("已暂停")
        } else {
            Text("正在聆听…")
        }
    }
}
