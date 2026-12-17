import AppKit
import UnhookCore
import UserNotifications

/// Tells you a link was cleaned: the menu bar pill (when the icon is shown), plus the alert picked in Settings.
@MainActor
final class Feedback: NSObject, UNUserNotificationCenterDelegate {
    private let menuBar: MenuBarController
    private let toast = Toast()
    /// Restore, from the toast's button.
    var onRestore: () -> Void = {}

    init(menuBar: MenuBarController) {
        self.menuBar = menuBar
        super.init()
    }

    func cleaned(_ r: CleanResult, original: String) {
        let host = r.displayHost ?? "Link"
        menuBar.flash("\(host) · \(r.removed) removed")
        switch Prefs.shared.alert {
        case .none: break
        case .toast:
            toast.show(.cleaned(r, original: original), style: Prefs.shared.toastStyle) { [weak self] in self?.onRestore() }
        case .notification:
            notify(title: "Link cleaned", body: "\(host) · \(r.removed) tracker\(r.removed == 1 ? "" : "s") removed")
        }
    }

    /// You asked for it, so only quiet confirmation: the pill, or the toast if that's what you use.
    func restored(_ host: String?) {
        menuBar.flash("Original restored", symbol: "arrow.uturn.backward")
        // the toast that's still up turns into "restored" in place; otherwise a "restored" toast says so
        if Prefs.shared.alert == .toast, !toast.restoreInPlace() {
            toast.show(.restored(host: host), style: Prefs.shared.toastStyle) {}
        }
    }

    /// The playground: any content, any style. Its Restore puts nothing back, it only plays the "restored" state.
    func playToast(_ content: ToastContent, style: ToastStyle) {
        toast.show(content, style: style) { [weak self] in _ = self?.toast.restoreInPlace() }
    }

    func dismissToast() { toast.dismissNow() }

    /// The playground: the menu bar pill on its own.
    func flashMenuBar(_ text: String, symbol: String = "checkmark") { menuBar.flash(text, symbol: symbol) }

    /// Plays a toast with a sample link (Settings, `--toast-demo`). Its Restore puts nothing back, it only plays the
    /// "restored" state.
    func previewToast(_ style: ToastStyle? = nil) {
        toast.show(.demo, style: style ?? Prefs.shared.toastStyle) { [weak self] in _ = self?.toast.restoreInPlace() }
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
