import SwiftUI

struct HistoryView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var sessions: [SavedSession] = []

    var body: some View {
        NavigationStack {
            List {
                ForEach(sessions) { s in
                    NavigationLink(value: s) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(s.movieTitle).font(.headline)
                            Text(summary(s)).font(.caption).foregroundStyle(.secondary)
                            if let first = s.lines.first(where: { ($0.translation ?? "").isEmpty == false }) {
                                Text(first.translation ?? "")
                                    .font(.footnote)
                                    .foregroundStyle(AppSettings.shared.tint.primary)
                                    .lineLimit(1)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }
                .onDelete { offsets in
                    offsets.map { sessions[$0] }.forEach(SessionStore.delete)
                    sessions.remove(atOffsets: offsets)
                }
            }
            .overlay {
                if sessions.isEmpty {
                    ContentUnavailableView("还没有记录", systemImage: "clock",
                                           description: Text("每次观影结束后，双语字幕会保存在这里"))
                }
            }
            .navigationTitle("历史字幕")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: SavedSession.self) { s in
                TranscriptView(session: s)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ShareLink(item: SessionStore.exportSRT(s)) {
                            Label("导出 SRT", systemImage: "square.and.arrow.up")
                        }
                    }
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } }
            }
            .onAppear { sessions = SessionStore.list() }
        }
    }

    private func summary(_ s: SavedSession) -> String {
        let minutes = (s.lines.last?.endMs ?? 0) / 60_000
        var parts = [s.date.formatted(date: .abbreviated, time: .shortened)]
        if minutes > 0 { parts.append("\(minutes) 分钟") }
        parts.append("\(s.lines.count) 句")
        return parts.joined(separator: " · ")
    }
}
