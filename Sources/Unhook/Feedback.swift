import AppKit
import UnhookCore
import UserNotifications

/// Tells you a link was cleaned, in the style picked in Settings.
@MainActor
final class Feedback: NSObject, UNUserNotificationCenterDelegate {
    private let menuBar: MenuBarController
    private let toast = Toast()

    init(menuBar: MenuBarController) {
        self.menuBar = menuBar
        super.init()
    }

    func cleaned(_ r: CleanResult) {
        let host = r.displayHost ?? "Link"
        let removed = "\(r.removed) removed"
        switch Prefs.shared.effectiveFeedback {
        case .menuBar: menuBar.flash("\(host) · \(removed)")
        case .toast: toast.show(symbol: "checkmark", text: "Link cleaned", detail: "\(host) · \(removed)")
        case .notification:
            notify(title: "Link cleaned", body: "\(host) · \(r.removed) tracker\(r.removed == 1 ? "" : "s") removed")
        case .sound: NSSound(named: "Pop")?.play()
        case .silent: break
        }
    }

    func restored(_ host: String?) {
        switch Prefs.shared.effectiveFeedback {
        case .menuBar: menuBar.flash("Original restored", symbol: "arrow.uturn.backward")
        case .toast: toast.show(symbol: "arrow.uturn.backward", text: "Original restored", detail: host)
        default: break // you asked for it; a notification or sound would be noise
        }
    }

    // MARK: Notifications

    private var center: UNUserNotificationCenter { UNUserNotificationCenter.current() }

    /// Asked when you pick "Notification" in Settings, not before.
    func requestNotificationPermission() {
        center.delegate = self
        center.requestAuthorization(options: [.alert]) { _, _ in }
    }

    private func notify(title: String, body: String) {
        center.delegate = self
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        // one identifier: each clean replaces the last, so Notification Center doesn't fill up
        center.add(UNNotificationRequest(identifier: "cleaned", content: content, trigger: nil))
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                            withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner])
    }
}
