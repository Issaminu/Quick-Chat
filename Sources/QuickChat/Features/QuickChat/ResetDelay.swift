import Foundation

/// How long the panel stays closed before it resets, as ChatGPT Classic's companion window does:
/// a new chat, at the default position. Saved in minutes; 0 is never.
enum ResetDelay {
    private static let defaultsKey = "quickChat.resetAfterMinutes"
    static let defaultMinutes = 10
    /// The highest value that Custom… accepts: one week.
    static let maximumMinutes = 7 * 24 * 60
    /// The menu's choices; 0 is Never.
    static let choices = [1, 5, 10, 15, 30, 60, 0]

    static func load() -> Int {
        guard let minutes = UserDefaults.standard.object(forKey: defaultsKey) as? Int,
              (0...maximumMinutes).contains(minutes) else { return defaultMinutes }
        return minutes
    }

    static func save(_ minutes: Int) { UserDefaults.standard.set(minutes, forKey: defaultsKey) }

    /// The delay in seconds, or nil for never.
    static func interval(minutes: Int) -> TimeInterval? { minutes > 0 ? TimeInterval(minutes) * 60 : nil }

    static func title(minutes: Int) -> String {
        switch minutes {
        case 0: "Never"
        case 1: "1 Minute"
        case 60: "1 Hour"
        case let minutes where minutes % 60 == 0: "\(minutes / 60) Hours"
        default: "\(minutes) Minutes"
        }
    }
}
