import Foundation

/// Soniox 实时语音识别（WebSocket）。
/// 文档：https://soniox.com/docs/api-reference/stt/websocket-api
struct SonioxToken: Decodable {
    let text: String
    let startMs: Int?
    let endMs: Int?
    let confidence: Double?
    let isFinal: Bool
    let speaker: String?
    let language: String?
}

struct SonioxResponse: Decodable {
    let tokens: [SonioxToken]?
    let finished: Bool?
    let errorCode: Int?
    let errorType: String?
    let errorMessage: String?
}

final class SonioxClient: NSObject, URLSessionWebSocketDelegate {
    var onMessage: ((SonioxResponse) -> Void)?
    /// nil = 正常结束；否则是错误描述
    var onClose: ((String?) -> Void)?

    private var task: URLSessionWebSocketTask?
    private var session: URLSession?
    private var closed = false
    private let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.keyDecodingStrategy = .convertFromSnakeCase
        return d
    }()

    func connect(apiKey: String, config: [String: Any]) {
        var req = URLRequest(url: URL(string: "wss://stt-rt.soniox.com/transcribe-websocket")!)
        req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        let session = URLSession(configuration: .default, delegate: self, delegateQueue: nil)
        let task = session.webSocketTask(with: req)
        self.session = session
        self.task = task
        task.resume()
        if let data = try? JSONSerialization.data(withJSONObject: config),
           let json = String(data: data, encoding: .utf8) {
            task.send(.string(json)) { _ in }
        }
        receive()
    }

    func send(audio: Data) {
        guard !closed else { return }
        task?.send(.data(audio)) { _ in }
    }

    /// 暂停时保持连接（服务端 20 秒无消息会断开）
    func keepalive() {
        guard !closed else { return }
        task?.send(.string(#"{"type":"keepalive"}"#)) { _ in }
    }

    /// 发送空文本帧，服务端处理完剩余音频后返回 finished 并关闭
    func finish() {
        guard !closed else { return }
        task?.send(.string("")) { _ in }
    }

    func cancel() {
        closed = true
        task?.cancel(with: .normalClosure, reason: nil)
        session?.invalidateAndCancel()
    }

    private func receive() {
        task?.receive { [weak self] result in
            guard let self, !self.closed else { return }
            switch result {
            case .success(let message):
                let data: Data?
                switch message {
                case .string(let s): data = Data(s.utf8)
                case .data(let d): data = d
                @unknown default: data = nil
                }
                if let data, let resp = try? self.decoder.decode(SonioxResponse.self, from: data) {
                    if let err = resp.errorMessage {
                        self.close(with: "[\(resp.errorCode ?? 0) \(resp.errorType ?? "")] \(err)")
                        return
                    }
                    self.onMessage?(resp)
                    if resp.finished == true {
                        self.close(with: nil)
                        return
                    }
                }
                self.receive()
            case .failure(let error):
                self.close(with: error.localizedDescription)
            }
        }
    }

    private func close(with error: String?) {
        guard !closed else { return }
        closed = true
        task?.cancel(with: .normalClosure, reason: nil)
        session?.finishTasksAndInvalidate()
        onClose?(error)
    }
}
