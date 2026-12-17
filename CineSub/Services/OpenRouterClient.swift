import Foundation

/// OpenRouter（OpenAI 兼容接口）。默认走 DeepSeek V4.1 Flash，也可以在设置里换成别的模型。
struct OpenRouterClient {
    struct Message: Codable {
        let role: String
        let content: String
    }

    let key: String

    func complete(model: String, messages: [Message], temperature: Double = 0.3,
                  json: Bool = true, maxTokens: Int = 1500) async throws -> String {
        guard !key.isEmpty else { throw APIError.missingKey("OpenRouter Key") }
        var req = URLRequest(url: URL(string: "https://openrouter.ai/api/v1/chat/completions")!)
        req.httpMethod = "POST"
        req.timeoutInterval = 40
        req.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("CineSub", forHTTPHeaderField: "X-Title")

        var body: [String: Any] = [
            "model": model,
            "messages": messages.map { ["role": $0.role, "content": $0.content] },
            "temperature": temperature,
            "max_tokens": maxTokens,
            // 字幕要快：关掉推理模型的「思考」，否则每句都要先想一会儿，思考的 token 也要付钱
            "reasoning": ["enabled": false],
            "provider": [
                // 优先选延迟低的服务商，但不超过这个价格（美元 / 百万 token），避免被路由到很贵的渠道
                "sort": "latency",
                "max_price": ["prompt": 0.3, "completion": 1.2],
            ] as [String: Any],
        ]
        if json { body["response_format"] = ["type": "json_object"] }
        req.httpBody = try JSONSerialization.data(withJSONObject: body)

        var (data, resp) = try await URLSession.shared.data(for: req)
        var code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        // 万一某个模型不认 reasoning / 价格上限（400、404：没有符合条件的服务商），去掉这些再试一次
        if code == 400 || code == 404 {
            body["reasoning"] = nil
            body["provider"] = ["sort": "latency"]
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
            (data, resp) = try await URLSession.shared.data(for: req)
            code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        }
        guard code == 200 else { throw APIError.http(code, String(decoding: data, as: UTF8.self)) }

        struct Response: Decodable {
            struct Choice: Decodable {
                struct Msg: Decodable { let content: String? }
                let message: Msg
            }
            let choices: [Choice]
        }
        let decoded = try JSONDecoder().decode(Response.self, from: data)
        guard let text = decoded.choices.first?.message.content, !text.isEmpty else {
            throw APIError.badResponse(L("模型没有返回内容"))
        }
        return text
    }

    /// 从模型输出里取出 JSON（兼容 ```json 包裹）
    static func extractJSON(_ text: String) -> Data {
        var t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let start = t.firstIndex(of: "{"), let end = t.lastIndex(of: "}") {
            t = String(t[start...end])
        }
        return Data(t.utf8)
    }
}
