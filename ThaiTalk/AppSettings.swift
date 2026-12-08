import Foundation

/// 个人自用：设置保存在本机 UserDefaults。
final class AppSettings: ObservableObject {
    private let d = UserDefaults.standard

    @Published var apiKey: String { didSet { d.set(apiKey, forKey: "apiKey") } }
    @Published var liveModel: String { didSet { d.set(liveModel, forKey: "liveModel") } }
    @Published var translateModel: String { didSet { d.set(translateModel, forKey: "translateModel") } }
    @Published var maleVoice: Bool { didSet { d.set(maleVoice, forKey: "maleVoice") } }
    /// AI 说话时暂停收音，避免扬声器的声音被麦克风收回去。
    @Published var muteMicWhileSpeaking: Bool { didSet { d.set(muteMicWhileSpeaking, forKey: "muteMicWhileSpeaking") } }

    static let defaultLiveModel = "gemini-2.5-flash-native-audio-preview-09-2025"
    static let defaultTranslateModel = "gemini-2.5-flash-lite"

    init() {
        apiKey = d.string(forKey: "apiKey") ?? ""
        liveModel = d.string(forKey: "liveModel") ?? Self.defaultLiveModel
        translateModel = d.string(forKey: "translateModel") ?? Self.defaultTranslateModel
        maleVoice = d.object(forKey: "maleVoice") as? Bool ?? true
        muteMicWhileSpeaking = d.object(forKey: "muteMicWhileSpeaking") as? Bool ?? true
    }
}
