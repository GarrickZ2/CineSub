import Foundation

/// 验证三个 API Key 是否可用。都不产生费用。
enum KeyValidator {
    enum Service: String, CaseIterable, Identifiable {
        case soniox, openRouter, tmdb
        var id: String { rawValue }

        var name: String {
            switch self {
            case .soniox: "Soniox"
            case .openRouter: "OpenRouter"
            case .tmdb: "TMDB"
            }
        }

        var role: String {
            switch self {
            case .soniox: L("语音识别")
            case .openRouter: L("翻译（DeepSeek）")
            case .tmdb: L("电影资料")
            }
        }

        var icon: String {
            switch self {
            case .soniox: "waveform"
            case .openRouter: "character.book.closed"
            case .tmdb: "film"
            }
        }

        var signupURL: URL {
            switch self {
            case .soniox: URL(string: "https://console.soniox.com")!
            case .openRouter: URL(string: "https://openrouter.ai/settings/keys")!
            case .tmdb: URL(string: "https://www.themoviedb.org/settings/api")!
            }
        }

        var explanation: String {
            switch self {
            case .soniox:
                L("把麦克风听到的对白实时转成文字，能区分不同说话人，支持英语、日语、韩语。按音频时长计费，约 $0.12/小时，一部电影大约 2 元人民币。")
            case .openRouter:
                L("AI 模型的聚合平台，充值一次就能用 DeepSeek、Claude、GPT 等模型。这里用 DeepSeek 结合剧情上下文翻译字幕，一部电影大约几毛钱。")
            case .tmdb:
                L("免费的国际电影资料库。用来搜索影片，自动获取剧情简介和角色表，让识别和翻译更准确。可以跳过，之后手动输入片名。")
            }
        }

        var steps: [String] {
            switch self {
            case .soniox:
                [L("打开 Soniox 控制台并注册"), L("在 Billing 里充值（$10 足够看很多部电影）"), L("在 API Keys 里创建一个 Key，复制回来")]
            case .openRouter:
                [L("打开 OpenRouter 并登录（可用 Google 账号）"), L("在 Credits 里充值（$5 足够用很久）"), L("在 Keys 里创建一个 Key，复制回来")]
            case .tmdb:
                [L("注册 TMDB 账号"), L("在设置 → API 里申请（选个人用途，免费）"), L("复制「API Read Access Token」或「API Key」")]
            }
        }

        var isOptional: Bool { self == .tmdb }
    }

    /// 成功返回一句说明（例如余额），失败抛错
    static func validate(_ service: Service, key: String) async throws -> String {
        let key = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { throw APIError.badResponse(L("请先粘贴 Key")) }
        switch service {
        case .soniox: return try await validateSoniox(key)
        case .openRouter: return try await validateOpenRouter(key)
        case .tmdb: return try await validateTMDB(key)
        }
    }

    /// 建立连接、发送配置后立即结束（不发音频，不计费）
    private static func validateSoniox(_ key: String) async throws -> String {
        let model = await AppSettings.shared.sonioxModel
        let result: String? = await withCheckedContinuation { cont in
            let client = SonioxClient()
            var done = false
            let finish: (String?) -> Void = { error in
                DispatchQueue.main.async {
                    guard !done else { return }
                    done = true
                    client.cancel()
                    cont.resume(returning: error)
                }
            }
            client.onClose = { finish($0) }
            client.connect(apiKey: key, config: [
                "model": model, "audio_format": "pcm_s16le", "sample_rate": 16_000, "num_channels": 1,
            ])
            // Soniox rejects a stream with no audio at all, so send 0.2 s of silence first.
            client.send(audio: Data(count: 16_000 * 2 / 5))
            client.finish()
            DispatchQueue.main.asyncAfter(deadline: .now() + 12) { finish(L("连接超时，请检查网络")) }
        }
        if let result {
            // Getting this far means the key was accepted; Soniox only complains about the audio.
            if result.lowercased().contains("no audio") { return L("连接成功") }
            if result.contains("401") || result.lowercased().contains("unauthorized") {
                throw APIError.badResponse(L("Key 无效"))
            }
            throw APIError.badResponse(result)
        }
        return L("连接成功")
    }

    private static func validateOpenRouter(_ key: String) async throws -> String {
        var req = URLRequest(url: URL(string: "https://openrouter.ai/api/v1/credits")!)
        req.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        let (data, resp) = try await URLSession.shared.data(for: req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        if code == 401 || code == 403 { throw APIError.badResponse(L("Key 无效")) }
        guard code == 200 else { throw APIError.http(code, String(decoding: data, as: UTF8.self)) }
        struct Credits: Decodable {
            struct D: Decodable { let totalCredits: Double?; let totalUsage: Double? }
            let data: D
        }
        let dec = JSONDecoder()
        dec.keyDecodingStrategy = .convertFromSnakeCase
        if let c = try? dec.decode(Credits.self, from: data),
           let total = c.data.totalCredits, let used = c.data.totalUsage {
            let left = total - used
            return left > 0 ? L("可用，余额 $\(String(format: "%.2f", left))") : L("Key 可用，但余额为 0，请先充值")
        }
        return L("Key 可用")
    }

    private static func validateTMDB(_ key: String) async throws -> String {
        do {
            _ = try await TMDBClient(key: key).search("Inception")
            return L("可用")
        } catch APIError.http(let code, _) where code == 401 {
            throw APIError.badResponse(L("Key 无效"))
        }
    }
}
