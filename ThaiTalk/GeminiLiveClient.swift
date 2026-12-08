import Foundation

struct FunctionCall {
    let id: String
    let name: String
    let args: [String: Any]
}

enum LiveEvent {
    case setupComplete
    case inputText(String)
    case outputText(String)
    case turnComplete
    case interrupted
    case toolCall([FunctionCall])
    case closed(String?)
}

/// Gemini Live API（Gemini API Key 方式）的 WebSocket 客户端。
final class GeminiLiveClient: NSObject, URLSessionWebSocketDelegate {
    /// 音频直接在网络线程回调，减少延迟。
    var onAudio: ((Data) -> Void)?
    var onInterrupted: (() -> Void)?
    /// 其他事件，调用方自行切回主线程。
    var onEvent: ((LiveEvent) -> Void)?

    private var session: URLSession?
    private var task: URLSessionWebSocketTask?
    private let lock = NSLock()
    private var ready = false
    private var closed = false

    func connect(apiKey: String, setup: [String: Any]) {
        let url = URL(string: "wss://generativelanguage.googleapis.com/ws/google.ai.generativelanguage.v1beta.GenerativeService.BidiGenerateContent")!
        var req = URLRequest(url: url)
        req.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")
        let session = URLSession(configuration: .default, delegate: self, delegateQueue: nil)
        let task = session.webSocketTask(with: req)
        task.maximumMessageSize = 16 * 1024 * 1024
        self.session = session
        self.task = task
        task.resume()
        send(setup)
        receive()
    }

    func sendAudio(_ pcm16k: Data) {
        lock.lock(); let ok = ready && !closed; lock.unlock()
        guard ok else { return }
        send(["realtimeInput": ["audio": ["data": pcm16k.base64EncodedString(), "mimeType": "audio/pcm;rate=16000"]]])
    }

    func sendText(_ text: String) {
        send(["clientContent": ["turns": [["role": "user", "parts": [["text": text]]]], "turnComplete": true]])
    }

    func sendToolResponse(_ call: FunctionCall) {
        send(["toolResponse": ["functionResponses": [["id": call.id, "name": call.name, "response": ["result": "ok"]]]]])
    }

    func close() {
        lock.lock(); closed = true; lock.unlock()
        task?.cancel(with: .normalClosure, reason: nil)
        session?.invalidateAndCancel()
    }

    private func send(_ obj: [String: Any]) {
        guard let data = try? JSONSerialization.data(withJSONObject: obj),
              let str = String(data: data, encoding: .utf8) else { return }
        task?.send(.string(str)) { [weak self] error in
            if let error { self?.finish(error.localizedDescription) }
        }
    }

    private func receive() {
        task?.receive { [weak self] result in
            guard let self else { return }
            switch result {
            case .failure(let error):
                self.finish(error.localizedDescription)
            case .success(let message):
                switch message {
                case .data(let d): self.handle(d)
                case .string(let s): self.handle(Data(s.utf8))
                @unknown default: break
                }
                self.receive()
            }
        }
    }

    private func finish(_ reason: String?) {
        lock.lock()
        let already = closed
        closed = true
        lock.unlock()
        if !already { onEvent?(.closed(reason)) }
    }

    func urlSession(_ session: URLSession, webSocketTask: URLSessionWebSocketTask,
                    didCloseWith closeCode: URLSessionWebSocketTask.CloseCode, reason: Data?) {
        let text = reason.flatMap { String(data: $0, encoding: .utf8) }
        finish(text?.isEmpty == false ? text : "连接已关闭（\(closeCode.rawValue)）")
    }

    private func handle(_ data: Data) {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }

        if json["setupComplete"] != nil {
            lock.lock(); ready = true; lock.unlock()
            onEvent?(.setupComplete)
        }

        if let sc = json["serverContent"] as? [String: Any] {
            if let parts = (sc["modelTurn"] as? [String: Any])?["parts"] as? [[String: Any]] {
                for p in parts {
                    if let inline = p["inlineData"] as? [String: Any],
                       let b64 = inline["data"] as? String,
                       let pcm = Data(base64Encoded: b64) {
                        onAudio?(pcm)
                    }
                }
            }
            if let t = (sc["inputTranscription"] as? [String: Any])?["text"] as? String, !t.isEmpty {
                onEvent?(.inputText(t))
            }
            if let t = (sc["outputTranscription"] as? [String: Any])?["text"] as? String, !t.isEmpty {
                onEvent?(.outputText(t))
            }
            if sc["interrupted"] as? Bool == true {
                onInterrupted?()
                onEvent?(.interrupted)
            }
            if sc["turnComplete"] as? Bool == true {
                onEvent?(.turnComplete)
            }
        }

        if let calls = (json["toolCall"] as? [String: Any])?["functionCalls"] as? [[String: Any]] {
            let parsed = calls.compactMap { c -> FunctionCall? in
                guard let name = c["name"] as? String else { return nil }
                return FunctionCall(id: c["id"] as? String ?? "", name: name, args: c["args"] as? [String: Any] ?? [:])
            }
            if !parsed.isEmpty { onEvent?(.toolCall(parsed)) }
        }

        if json["goAway"] != nil {
            finish("服务端即将断开（会话时长到上限），请重新开始")
        }
    }
}
