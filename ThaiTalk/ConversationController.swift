import AVFoundation
import SwiftUI

@MainActor
final class ConversationController: ObservableObject {
    @Published private(set) var phase: Phase = .idle
    @Published private(set) var entries: [ChatEntry] = []
    @Published private(set) var goals: [String] = []
    @Published private(set) var pendingQuestion: String?
    @Published private(set) var resultSummary: String?
    @Published var errorMessage: String?

    var isRunning: Bool { phase != .idle }

    private var live: GeminiLiveClient?
    private let audio = AudioIO()
    private var translator: Translator?
    private var currentInputID: UUID?
    private var currentOutputID: UUID?

    // MARK: - 开始 / 结束

    func start(settings: AppSettings) async {
        let key = settings.apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else {
            errorMessage = "请先在右上角设置里填写 Gemini API Key"
            return
        }
        guard await AVAudioApplication.requestRecordPermission() else {
            errorMessage = "没有麦克风权限，请在 系统设置 → 隐私 → 麦克风 中允许"
            return
        }

        entries = []
        goals = []
        pendingQuestion = nil
        resultSummary = nil
        currentInputID = nil
        currentOutputID = nil
        phase = .connecting
        translator = Translator(apiKey: key, model: settings.translateModel)

        let client = GeminiLiveClient()
        let audio = self.audio
        client.onAudio = { audio.play(pcm24k: $0) }
        client.onInterrupted = { audio.flushPlayback() }
        client.onEvent = { [weak self] event in
            Task { @MainActor in self?.handle(event) }
        }
        live = client

        audio.muteWhilePlaying = settings.muteMicWhileSpeaking
        audio.onMicChunk = { [weak client] in client?.sendAudio($0) }
        do {
            try audio.start()
        } catch {
            errorMessage = "启动音频失败：\(error.localizedDescription)"
            stop()
            return
        }
        client.connect(apiKey: key, setup: Prompt.setupMessage(model: settings.liveModel, maleVoice: settings.maleVoice))
        setIdleTimer(disabled: true)
    }

    func stop() {
        live?.close()
        live = nil
        audio.stop()
        finalize(input: true)
        finalize(input: false)
        phase = .idle
        setIdleTimer(disabled: false)
    }

    /// 嘈杂环境下用打字代替说话（中文）。
    func sendText(_ text: String) {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, let live else { return }
        finalize(input: true)
        entries.append(ChatEntry(speaker: .me, script: .chinese, text: t, isFinal: true))
        live.sendText(t)
    }

    // MARK: - 事件处理

    private func handle(_ event: LiveEvent) {
        guard live != nil else { return }
        switch event {
        case .setupComplete:
            phase = .listeningRequest
            entries.append(ChatEntry(speaker: .system, script: .chinese,
                                     text: "已连接。请先用中文说出你想做什么，说完后把手机朝向对方即可。", isFinal: true))
        case .inputText(let t):
            append(t, input: true)
        case .outputText(let t):
            finalize(input: true)
            append(t, input: false)
        case .interrupted:
            finalize(input: false)
        case .turnComplete:
            finalize(input: true)
            finalize(input: false)
        case .toolCall(let calls):
            for call in calls { handleTool(call) }
        case .closed(let reason):
            if phase != .idle {
                errorMessage = "会话已断开：\(reason ?? "未知原因")"
                stop()
            }
        }
    }

    private func handleTool(_ call: FunctionCall) {
        finalize(input: false)
        switch call.name {
        case "start_conversation":
            goals = (call.args["goals"] as? [String]) ?? goals
            phase = .talkingToClerk
        case "ask_user":
            pendingQuestion = call.args["question"] as? String
            phase = .askingUser
        case "resume_conversation":
            pendingQuestion = nil
            phase = .talkingToClerk
        case "finish":
            pendingQuestion = nil
            resultSummary = call.args["summary"] as? String
            phase = .finished
        default:
            break
        }
        live?.sendToolResponse(call)
    }

    // MARK: - 字幕

    /// 转写是一小段一小段推过来的；按文字种类（泰文/中文）切分成不同气泡。
    private func append(_ chunk: String, input: Bool) {
        let script = Script.detect(chunk)
        if let id = input ? currentInputID : currentOutputID,
           let idx = entries.firstIndex(where: { $0.id == id }) {
            let cur = entries[idx].script
            if script == .neutral || script == cur || cur == .neutral {
                entries[idx].text += chunk
                if cur == .neutral && script != .neutral {
                    entries[idx].script = script
                    entries[idx].speaker = speaker(for: script, input: input)
                }
                return
            }
            finalize(input: input)
        }
        let entry = ChatEntry(speaker: speaker(for: script, input: input), script: script, text: chunk)
        entries.append(entry)
        if input { currentInputID = entry.id } else { currentOutputID = entry.id }
    }

    private func speaker(for script: Script, input: Bool) -> Speaker {
        switch (script, input) {
        case (.thai, true): return .clerk
        case (.chinese, true): return .me
        case (.thai, false): return .aiToClerk
        case (.chinese, false): return .aiToMe
        case (.neutral, true): return phase == .talkingToClerk ? .clerk : .me
        case (.neutral, false): return phase == .talkingToClerk ? .aiToClerk : .aiToMe
        }
    }

    private func finalize(input: Bool) {
        guard let id = input ? currentInputID : currentOutputID else { return }
        if input { currentInputID = nil } else { currentOutputID = nil }
        guard let idx = entries.firstIndex(where: { $0.id == id }) else { return }
        entries[idx].isFinal = true
        entries[idx].text = entries[idx].text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard entries[idx].script == .thai, let translator else { return }

        entries[idx].translation = "翻译中…"
        let text = entries[idx].text
        Task { [weak self] in
            let zh: String
            do { zh = try await translator.toChinese(text) } catch { zh = "（翻译失败：\(error.localizedDescription)）" }
            guard let self, let i = self.entries.firstIndex(where: { $0.id == id }) else { return }
            self.entries[i].translation = zh
        }
    }

    private func setIdleTimer(disabled: Bool) {
        #if os(iOS)
        UIApplication.shared.isIdleTimerDisabled = disabled
        #endif
    }
}
