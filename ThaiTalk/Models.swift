import Foundation

enum Phase: Equatable {
    case idle
    case connecting
    case listeningRequest   // 听我用中文说需求
    case talkingToClerk     // 用泰语和店员沟通
    case askingUser         // 暂停，用中文向我确认
    case finished           // 已道谢并给出中文结果

    var label: String {
        switch self {
        case .idle: return "未开始"
        case .connecting: return "连接中…"
        case .listeningRequest: return "请用中文说出你的需求"
        case .talkingToClerk: return "AI 正在用泰语和对方沟通"
        case .askingUser: return "需要你确认"
        case .finished: return "已完成"
        }
    }
}

enum Script: Equatable {
    case thai, chinese, neutral

    /// 按字符判断一段文本是泰文、中文还是无法判断（数字、标点、英文）。
    static func detect(_ text: String) -> Script {
        var thai = 0, cjk = 0
        for s in text.unicodeScalars {
            switch s.value {
            case 0x0E00...0x0E7F: thai += 1
            case 0x4E00...0x9FFF, 0x3400...0x4DBF: cjk += 1
            default: break
            }
        }
        if thai == 0 && cjk == 0 { return .neutral }
        return thai >= cjk ? .thai : .chinese
    }
}

enum Speaker {
    case me, aiToClerk, clerk, aiToMe, system

    var title: String {
        switch self {
        case .me: return "我"
        case .aiToClerk: return "AI → 对方（泰语）"
        case .clerk: return "对方"
        case .aiToMe: return "AI → 我"
        case .system: return "提示"
        }
    }

    var icon: String {
        switch self {
        case .me: return "person.fill"
        case .aiToClerk: return "speaker.wave.2.fill"
        case .clerk: return "person.2.fill"
        case .aiToMe: return "sparkles"
        case .system: return "info.circle"
        }
    }
}

struct ChatEntry: Identifiable {
    let id = UUID()
    var speaker: Speaker
    var script: Script
    var text: String
    var translation: String?
    var isFinal = false
}
