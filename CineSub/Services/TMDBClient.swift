import Foundation

enum APIError: LocalizedError {
    case missingKey(String)
    case http(Int, String)
    case badResponse(String)

    var errorDescription: String? {
        switch self {
        case .missingKey(let name): L("请先在设置里填写 \(name)")
        case .http(let code, let body): L("请求失败（\(code)）：\(body.prefix(200))")
        case .badResponse(let msg): msg
        }
    }
}

/// TMDB 电影资料库。支持 v3 API Key（短）或 v4 Read Access Token（长，以 eyJ 开头）。
struct TMDBClient {
    let key: String

    private static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.keyDecodingStrategy = .convertFromSnakeCase
        return d
    }()

    private func get<T: Decodable>(_ path: String, _ query: [String: String], as: T.Type) async throws -> T {
        guard !key.isEmpty else { throw APIError.missingKey("TMDB Key") }
        var comps = URLComponents(string: "https://api.themoviedb.org/3\(path)")!
        var items = query.map { URLQueryItem(name: $0.key, value: $0.value) }
        let isBearer = key.hasPrefix("eyJ")
        if !isBearer { items.append(URLQueryItem(name: "api_key", value: key)) }
        comps.queryItems = items
        var req = URLRequest(url: comps.url!)
        if isBearer { req.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization") }
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, resp) = try await URLSession.shared.data(for: req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard code == 200 else { throw APIError.http(code, String(decoding: data, as: UTF8.self)) }
        return try Self.decoder.decode(T.self, from: data)
    }

    func search(_ query: String) async throws -> [TMDBMovie] {
        struct Page: Decodable { let results: [TMDBMovie] }
        return try await get("/search/movie", ["query": query, "language": "zh-CN", "include_adult": "false"], as: Page.self).results
    }

    /// 首页推荐用的电影列表，例如 /movie/now_playing、/trending/movie/week、/discover/movie。
    func list(_ path: String, _ extra: [String: String] = [:]) async throws -> [TMDBMovie] {
        struct Page: Decodable { let results: [TMDBMovie] }
        var q = ["language": "zh-CN", "include_adult": "false"]
        q.merge(extra) { $1 }
        return try await get(path, q, as: Page.self).results.filter { $0.posterPath != nil }
    }

    func detail(id: Int) async throws -> TMDBMovieDetail {
        struct Genre: Decodable { let name: String }
        struct Credits: Decodable { let cast: [TMDBCastMember] }
        struct Detail: Decodable {
            let id: Int
            let title: String
            let originalTitle: String?
            let originalLanguage: String?
            let releaseDate: String?
            let overview: String?
            let posterPath: String?
            let genres: [Genre]?
            let credits: Credits?
        }
        struct EnOnly: Decodable { let overview: String? }

        async let zh = get("/movie/\(id)", ["language": "zh-CN", "append_to_response": "credits"], as: Detail.self)
        async let en = try? get("/movie/\(id)", ["language": "en-US"], as: EnOnly.self)
        let d = try await zh
        let english = await en
        let movie = TMDBMovie(id: d.id, title: d.title, originalTitle: d.originalTitle,
                              originalLanguage: d.originalLanguage, releaseDate: d.releaseDate,
                              overview: d.overview, posterPath: d.posterPath)
        let cast = (d.credits?.cast ?? []).sorted { ($0.order ?? 999) < ($1.order ?? 999) }
        return TMDBMovieDetail(movie: movie, englishOverview: english?.overview,
                               genres: d.genres?.map(\.name) ?? [], cast: Array(cast.prefix(25)))
    }
}
