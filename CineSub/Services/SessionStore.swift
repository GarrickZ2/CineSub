import Foundation

/// 把每次观影的双语字幕存成 JSON，并能导出 SRT。
enum SessionStore {
    private static var folder: URL {
        let url = URL.documentsDirectory.appending(path: "Sessions", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    static func save(_ session: SavedSession) {
        guard !session.lines.isEmpty else { return }
        let url = folder.appending(path: "\(session.id.uuidString).json")
        if let data = try? JSONEncoder().encode(session) {
            try? data.write(to: url, options: .atomic)
        }
    }

    static func list() -> [SavedSession] {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return files
            .filter { $0.pathExtension == "json" }
            .compactMap { try? JSONDecoder().decode(SavedSession.self, from: Data(contentsOf: $0)) }
            .sorted { $0.date > $1.date }
    }

    static func delete(_ session: SavedSession) {
        try? FileManager.default.removeItem(at: folder.appending(path: "\(session.id.uuidString).json"))
    }

    /// 导出双语 SRT（上中文、下原文），返回临时文件地址。
    static func exportSRT(_ session: SavedSession) -> URL {
        var out = ""
        var n = 1
        for line in session.lines {
            let zh = line.translation ?? line.draft ?? ""
            guard !(zh.isEmpty && line.original.isEmpty) else { continue }
            out += "\(n)\n\(timestamp(line.startMs)) --> \(timestamp(max(line.endMs, line.startMs + 800)))\n"
            if !zh.isEmpty { out += zh + "\n" }
            out += line.original + "\n\n"
            n += 1
        }
        let safeTitle = session.movieTitle.replacingOccurrences(of: "/", with: "-")
        let url = URL.temporaryDirectory.appending(path: "\(safeTitle).zh-bilingual.srt")
        try? out.data(using: .utf8)?.write(to: url)
        return url
    }

    private static func timestamp(_ ms: Int) -> String {
        let h = ms / 3_600_000, m = ms / 60_000 % 60, s = ms / 1000 % 60, r = ms % 1000
        return String(format: "%02d:%02d:%02d,%03d", h, m, s, r)
    }
}
