import AppKit
import Combine

/// The app's name as the bundle states it (build.sh sets it), so renaming means changing one line there.
enum AppInfo {
    static var name: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String ?? "Unhook" }
}

/// How a clean is announced.
enum FeedbackStyle: String, CaseIterable, Identifiable {
    case menuBar, toast, notification, sound, silent
    var id: String { rawValue }
    var label: String {
        switch self {
        case .menuBar: "Menu bar pill"
        case .toast: "Toast"
        case .notification: "Notification"
        case .sound: "Sound only"
        case .silent: "Silent"
        }
    }
}

/// Settings and the tracker counter: the only things Unhook writes to disk (UserDefaults).
@MainActor
final class Prefs: ObservableObject {
    static let shared = Prefs()
    private let d = UserDefaults.standard

    private enum Key {
        static let enabled = "enabled", feedback = "feedback", cleanFigma = "cleanFigmaLinks",
                   showMenuBarIcon = "showMenuBarIcon", removed = "trackersRemoved", launchedBefore = "launchedBefore"
    }

    @Published var enabled: Bool { didSet { d.set(enabled, forKey: Key.enabled) } }
    @Published var feedback: FeedbackStyle { didSet { d.set(feedback.rawValue, forKey: Key.feedback) } }
    @Published var cleanFigma: Bool { didSet { d.set(cleanFigma, forKey: Key.cleanFigma) } }
    @Published var showMenuBarIcon: Bool { didSet { d.set(showMenuBarIcon, forKey: Key.showMenuBarIcon) } }
    /// Local only. Never sent anywhere.
    @Published private(set) var trackersRemoved: Int { didSet { d.set(trackersRemoved, forKey: Key.removed) } }

    private init() {
        enabled = d.object(forKey: Key.enabled) as? Bool ?? true
        feedback = d.string(forKey: Key.feedback).flatMap(FeedbackStyle.init) ?? .menuBar
        cleanFigma = d.object(forKey: Key.cleanFigma) as? Bool ?? true
        showMenuBarIcon = d.object(forKey: Key.showMenuBarIcon) as? Bool ?? true
        trackersRemoved = d.integer(forKey: Key.removed)
    }

    /// Optional rule sets (rules.json `"optional": true`) switched off in settings.
    var disabledSites: Set<String> { cleanFigma ? [] : ["figma"] }

    /// The style actually used: the pill needs the menu bar icon, so without it a toast stands in.
    var effectiveFeedback: FeedbackStyle {
        feedback == .menuBar && !showMenuBarIcon ? .toast : feedback
    }

    func addRemoved(_ n: Int) { trackersRemoved = max(0, trackersRemoved + n) }
    func resetCounter() { trackersRemoved = 0 }

    /// True once, on the very first launch.
    func isFirstLaunch() -> Bool {
        defer { d.set(true, forKey: Key.launchedBefore) }
        return !d.bool(forKey: Key.launchedBefore)
    }

    static func countText(_ n: Int) -> String {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        return "\(f.string(from: NSNumber(value: n)) ?? "\(n)") tracker\(n == 1 ? "" : "s") removed"
    }
}
