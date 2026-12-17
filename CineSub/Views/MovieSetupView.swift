import SwiftUI

/// 选片后：查看资料 → 生成影片背景卡 → 选语言 → 开始转录
struct MovieSetupView: View {
    let movie: TMDBMovie

    @State private var detail: TMDBMovieDetail?
    @State private var brief: FilmBrief?
    @State private var notes = ""
    @State private var language: LanguageMode = .auto
    @State private var generating = false
    @State private var error: String?
    @State private var session: SessionController?
    @State private var briefTask: Task<Void, Never>?
    private var settings = AppSettings.shared

    init(movie: TMDBMovie) {
        self.movie = movie
        _language = State(initialValue: LanguageMode.from(tmdbLanguage: movie.originalLanguage))
    }

    var body: some View {
        Form {
            Section {
                HStack(alignment: .top, spacing: 14) {
                    if movie.id != 0 {
                        Poster(url: movie.posterURL).frame(width: 90, height: 135)
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Text(movie.title).font(.title3.bold())
                        if let o = movie.originalTitle, o != movie.title { Text(o).foregroundStyle(.secondary) }
                        if let y = movie.year { Text(y).font(.caption).foregroundStyle(.secondary) }
                        if let d = detail, !d.genres.isEmpty {
                            Text(d.genres.joined(separator: " · ")).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                if let o = detail?.movie.overview ?? movie.overview, !o.isEmpty {
                    Text(o).font(.callout).foregroundStyle(.secondary)
                }
            }

            Section {
                Picker("影片原声", selection: $language) {
                    ForEach(LanguageMode.allCases) { Text($0.label).tag($0) }
                }
                .pickerStyle(.menu)
                LabeledContent("字幕翻译成", value: settings.targetLanguage.label)
            } header: {
                Text("语言")
            } footer: {
                Text(languageFooter)
            }

            Section {
                if generating {
                    HStack(spacing: 10) {
                        ProgressView()
                        Text("正在自动整理剧情、人物和译名…").foregroundStyle(.secondary)
                    }
                } else if brief == nil && settings.openRouterKey.isEmpty {
                    Text("配置好 OpenRouter Key 后会自动生成").foregroundStyle(.secondary)
                }
                DisclosureGroup("补充资料（可选）") {
                    TextField("粘贴豆瓣 / 维基百科的剧情简介、人物介绍，然后点重新生成", text: $notes, axis: .vertical)
                        .lineLimit(3...8)
                    Button {
                        startBrief(force: true)
                    } label: {
                        Label(brief == nil ? "生成影片背景" : "重新生成", systemImage: "sparkles")
                    }
                    .disabled(generating || settings.openRouterKey.isEmpty)
                }
            } header: {
                Text("影片背景")
            } footer: {
                Text("进入这个页面就会自动生成，并同时提供给语音识别（人名更准）和翻译（统一译名、理解剧情）。不用等它完成，可以直接开始，生成好后会自动用上。")
            }

            if let brief { BriefSection(brief: brief) }

            if let error {
                Text(error).foregroundStyle(.red.opacity(0.75)).font(.footnote)
            }

            Section {
                Button {
                    session = SessionController(movieTitle: movie.title,
                                                originalTitle: movie.originalTitle,
                                                brief: brief, languageMode: language)
                } label: {
                    Label("开始转录", systemImage: "waveform")
                        .frame(maxWidth: .infinity)
                        .font(.headline)
                }
            } footer: {
                Text("进入影院模式：纯黑背景、低亮度暗色字幕。可锁屏，锁屏和灵动岛会继续显示最新字幕。")
            }
        }
        .navigationTitle("准备观影")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await loadDetail()
            startBrief(force: false)
        }
        .onChange(of: brief) {
            if let brief, let session { session.updateBrief(brief) }
        }
        .fullScreenCover(item: $session) { s in
            CinemaView(session: s)
        }
    }

    private func loadDetail() async {
        guard movie.id != 0, detail == nil, !settings.tmdbKey.isEmpty else { return }
        detail = try? await TMDBClient(key: settings.tmdbKey).detail(id: movie.id)
    }

    private var languageFooter: String {
        if movie.originalLanguage != nil, language != .auto {
            return "已按 TMDB 资料自动选为\(language.label)，一般不用改。翻译目标语言在设置里改。"
        }
        return "不确定时用「自动识别」，会在所有语言里判断。翻译目标语言在设置里改。"
    }

    /// 背景卡按「影片 + 目标语言」缓存，再次进入同一部片不重复生成。
    private var cacheKey: String {
        "brief-\(movie.id == 0 ? movie.title : String(movie.id))-\(settings.targetLanguage.rawValue)"
    }

    private func startBrief(force: Bool) {
        guard !generating, !settings.openRouterKey.isEmpty else { return }
        if !force {
            if brief != nil { return }
            if let cached = BriefCache.load(cacheKey) { brief = cached; return }
        }
        briefTask = Task { await generateBrief() }
    }

    private func generateBrief() async {
        generating = true
        error = nil
        defer { generating = false }
        do {
            let new = try await BriefGenerator.generate(
                detail: detail, title: movie.title, userNotes: notes, target: settings.targetLanguage,
                client: OpenRouterClient(key: settings.openRouterKey), model: settings.briefModel)
            brief = new
            BriefCache.save(new, key: cacheKey)
        } catch {
            self.error = "影片背景生成失败：\(error.localizedDescription)。可以直接开始，或展开「补充资料」重试。"
        }
    }
}

/// 背景卡存在 Caches 目录里，系统空间紧张时可以清掉，丢了重新生成即可。
enum BriefCache {
    private static var dir: URL {
        let d = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("Briefs")
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }

    private static func url(_ key: String) -> URL {
        let safe = key.replacingOccurrences(of: "/", with: "_")
        return dir.appendingPathComponent(safe + ".json")
    }

    static func load(_ key: String) -> FilmBrief? {
        guard let data = try? Data(contentsOf: url(key)) else { return nil }
        return try? JSONDecoder().decode(FilmBrief.self, from: data)
    }

    static func save(_ brief: FilmBrief, key: String) {
        try? JSONEncoder().encode(brief).write(to: url(key))
    }
}

struct BriefSection: View {
    let brief: FilmBrief

    var body: some View {
        Section("背景卡") {
            Text(brief.synopsis).font(.callout)
            if !brief.tone.isEmpty {
                Text(brief.tone).font(.footnote).foregroundStyle(.secondary)
            }
            DisclosureGroup("人物（\(brief.characters.count)）") {
                ForEach(brief.characters, id: \.self) { c in
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(c.zh)  ").bold() + Text(c.name).foregroundStyle(.secondary)
                        Text(c.description).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            if !brief.glossary.isEmpty {
                DisclosureGroup("术语（\(brief.glossary.count)）") {
                    ForEach(brief.glossary, id: \.self) { t in
                        Text("\(t.source) → \(t.target)").font(.callout)
                    }
                }
            }
        }
    }
}
