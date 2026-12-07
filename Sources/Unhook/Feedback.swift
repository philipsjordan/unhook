import AppKit
import UnhookCore
import UserNotifications

/// Tells you a link was cleaned: the menu bar pill (when the icon is shown), plus the alert picked in Settings.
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
        menuBar.flash("\(host) · \(r.removed) removed")
        switch Prefs.shared.alert {
        case .none: break
        case .toast: toast.show(symbol: "checkmark", text: "Link cleaned", detail: "\(host) · \(r.removed) removed")
        case .notification:
            notify(title: "Link cleaned", body: "\(host) · \(r.removed) tracker\(r.removed == 1 ? "" : "s") removed")
        }
    }

    /// You asked for it, so only quiet confirmation: the pill, or the toast if that's what you use.
    func restored(_ host: String?) {
        menuBar.flash("Original restored", symbol: "arrow.uturn.backward")
        if Prefs.shared.alert == .toast {
            toast.show(symbol: "arrow.uturn.backward", text: "Original restored", detail: host)
        }
    }

    // MARK: Notifications

    private var center: UNUserNotificationCenter { UNUserNotificationCenter.current() }

    /// Asked when you pick "Notification", not before.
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
