import SwiftUI

struct HomeView: View {
    @Binding var showOnboarding: Bool
    @State private var query = ""
    @State private var results: [TMDBMovie] = []
    @State private var loading = false
    @State private var error: String?
    @State private var shelves: [Shelf] = []
    private var settings = AppSettings.shared

    var body: some View {
        List {
            if !settings.isReady {
                Section {
                    Button { showOnboarding = true } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "key.horizontal")
                                .font(.title3)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("完成服务配置").font(.headline)
                                Text("还缺语音识别或翻译的 Key，点这里按步骤配置")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                        }
                    }
                }
            } else if settings.tmdbKey.isEmpty {
                Section {
                    Label("没有配置 TMDB，可以直接输入片名开始", systemImage: "info.circle")
                        .foregroundStyle(.secondary)
                        .font(.footnote)
                }
            }
            if !query.trimmingCharacters(in: .whitespaces).isEmpty {
                Section {
                    NavigationLink(value: TMDBMovie.manual(query.trimmingCharacters(in: .whitespaces))) {
                        Label("直接使用「\(query)」开始，不查资料", systemImage: "text.cursor")
                    }
                }
            }
            if let error {
                Text(error).foregroundStyle(.red.opacity(0.7)).font(.footnote)
            }
            Section {
                ForEach(results) { movie in
                    NavigationLink(value: movie) { MovieRow(movie: movie) }
                }
            }
            if query.isEmpty && results.isEmpty {
                ForEach(shelves) { shelf in
                    Section(shelf.title) {
                        ShelfRow(movies: shelf.movies)
                            .listRowInsets(EdgeInsets())
                            .listRowBackground(Color.clear)
                    }
                }
            }
        }
        .overlay {
            if loading { ProgressView() }
            else if results.isEmpty && query.isEmpty && shelves.isEmpty && settings.tmdbKey.isEmpty {
                ContentUnavailableView("搜索一部电影",
                                       systemImage: "film",
                                       description: Text("选好片子后生成影片背景，再开始实时双语字幕"))
            }
        }
        .navigationTitle("CineSub")
        .searchable(text: $query, prompt: "片名，中英文都可以")
        .onSubmit(of: .search) { Task { await search() } }
        .onChange(of: query) { if query.isEmpty { results = []; error = nil } }
        .task(id: settings.tmdbKey) { await loadShelves() }
        .refreshable { await loadShelves() }
        .navigationDestination(for: TMDBMovie.self) { MovieSetupView(movie: $0) }
    }

    private func loadShelves() async {
        guard !settings.tmdbKey.isEmpty else { shelves = []; return }
        let client = TMDBClient(key: settings.tmdbKey)
        let specs: [(String, String, [String: String])] = [
            ("正在热映", "/movie/now_playing", [:]),
            ("本周热门", "/trending/movie/week", [:]),
            ("日本电影", "/discover/movie", ["with_original_language": "ja", "sort_by": "popularity.desc"]),
            ("韩国电影", "/discover/movie", ["with_original_language": "ko", "sort_by": "popularity.desc"]),
        ]
        var loaded: [Shelf] = []
        await withTaskGroup(of: (Int, Shelf?).self) { group in
            for (i, spec) in specs.enumerated() {
                group.addTask {
                    let movies = (try? await client.list(spec.1, spec.2)) ?? []
                    return (i, movies.isEmpty ? nil : Shelf(title: spec.0, movies: movies))
                }
            }
            var byIndex: [Int: Shelf] = [:]
            for await (i, shelf) in group { byIndex[i] = shelf }
            loaded = specs.indices.compactMap { byIndex[$0] }
        }
        shelves = loaded
    }

    private func search() async {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty, !settings.tmdbKey.isEmpty else { return }
        loading = true
        defer { loading = false }
        do {
            results = try await TMDBClient(key: settings.tmdbKey).search(q)
            error = results.isEmpty ? "没有找到结果" : nil
        } catch {
            self.error = error.localizedDescription
        }
    }
}

struct Shelf: Identifiable {
    let title: String
    let movies: [TMDBMovie]
    var id: String { title }
}

/// 一行横向滑动的海报。
struct ShelfRow: View {
    let movies: [TMDBMovie]

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(alignment: .top, spacing: 12) {
                ForEach(movies) { movie in
                    NavigationLink(value: movie) {
                        VStack(alignment: .leading, spacing: 6) {
                            Poster(url: movie.posterURL)
                                .frame(width: 104, height: 156)
                            Text(movie.title)
                                .font(.caption)
                                .lineLimit(2, reservesSpace: true)
                                .foregroundStyle(.primary)
                            if let y = movie.year {
                                Text(y).font(.caption2).foregroundStyle(.secondary)
                            }
                        }
                        .frame(width: 104, alignment: .leading)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 4)
        }
        .scrollClipDisabled()
    }
}

struct MovieRow: View {
    let movie: TMDBMovie

    var body: some View {
        HStack(spacing: 12) {
            Poster(url: movie.posterURL)
                .frame(width: 46, height: 69)
            VStack(alignment: .leading, spacing: 4) {
                Text(movie.title).font(.headline)
                HStack(spacing: 6) {
                    if let y = movie.year { Text(y) }
                    if let o = movie.originalTitle, o != movie.title { Text(o).lineLimit(1) }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        }
    }
}

struct Poster: View {
    let url: URL?

    var body: some View {
        AsyncImage(url: url) { image in
            image.resizable().scaledToFill()
        } placeholder: {
            Rectangle().fill(Color(white: 0.12)).overlay(Image(systemName: "film").foregroundStyle(.tertiary))
        }
        .clipShape(RoundedRectangle(cornerRadius: 6))
    }
}
