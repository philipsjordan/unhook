import AppKit
import Combine

/// The app's name as the bundle states it (build.sh sets it), so renaming means changing one line there.
enum AppInfo {
    static var name: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String ?? "Unhook" }
}

/// What else announces a clean. The menu bar pill always does (when the icon is shown).
enum Alert: String, CaseIterable, Identifiable {
    case none, toast, notification
    var id: String { rawValue }
    var label: String {
        switch self {
        case .none: "None"
        case .toast: "Toast"
        case .notification: "Notification"
        }
    }
}

/// Settings and the tracker counter: the only things Unhook writes to disk (UserDefaults).
@MainActor
final class Prefs: ObservableObject {
    static let shared = Prefs()
    private let d = UserDefaults.standard

    private enum Key {
        static let enabled = "enabled", alert = "alert", toastStyle = "toastStyle", showMenuBarIcon = "showMenuBarIcon",
                   removed = "trackersRemoved", launchedBefore = "launchedBefore"
        /// From 0.1, read once to carry the choice over.
        static let oldFeedback = "feedback", oldCleanFigma = "cleanFigmaLinks"
    }

    @Published var enabled: Bool { didSet { d.set(enabled, forKey: Key.enabled) } }
    @Published var alert: Alert { didSet { d.set(alert.rawValue, forKey: Key.alert) } }
    @Published var toastStyle: ToastStyle { didSet { d.set(toastStyle.rawValue, forKey: Key.toastStyle) } }
    @Published var showMenuBarIcon: Bool { didSet { d.set(showMenuBarIcon, forKey: Key.showMenuBarIcon) } }
    /// Local only. Never sent anywhere.
    @Published private(set) var trackersRemoved: Int { didSet { d.set(trackersRemoved, forKey: Key.removed) } }

    private init() {
        enabled = d.object(forKey: Key.enabled) as? Bool ?? true
        // 0.1 had one "feedback" style (menuBar, toast, notification, sound, silent); toast and notification carry over
        alert = d.string(forKey: Key.alert).flatMap(Alert.init)
            ?? d.string(forKey: Key.oldFeedback).flatMap(Alert.init) ?? .none
        #if PLAYGROUND
        toastStyle = d.string(forKey: Key.toastStyle).flatMap(ToastStyle.init) ?? .standard
        #else
        toastStyle = .standard // the other styles are experiments, only in builds with the playground
        #endif
        showMenuBarIcon = d.object(forKey: Key.showMenuBarIcon) as? Bool ?? true
        trackersRemoved = d.integer(forKey: Key.removed)
        d.removeObject(forKey: Key.oldFeedback)
        d.removeObject(forKey: Key.oldCleanFigma)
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
