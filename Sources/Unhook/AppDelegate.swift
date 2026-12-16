import AppKit
import Combine
import UnhookCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let prefs = Prefs.shared
    private let watcher = ClipboardWatcher()
    private let undo = UndoStore()
    private let menuBar = MenuBarController()
    private lazy var feedback = Feedback(menuBar: menuBar)
    private let settings = SettingsWindowController()
    private var subs: Set<AnyCancellable> = []
    #if PLAYGROUND
    /// Built the first time it's opened.
    private var playground: PlaygroundWindowController?
    #endif

    func applicationDidFinishLaunching(_ note: Notification) {
        _ = URLCleaner.bundled // load the rules now, not on the first copy
        #if PLAYGROUND
        if let i = CommandLine.arguments.firstIndex(of: "--toast-demo") {
            ToastDemo.run(CommandLine.arguments.dropFirst(i + 1).first ?? "all", feedback: feedback)
            return
        }
        #endif

        watcher.onClean = { [weak self] result, original in self?.cleaned(result, original) }
        watcher.start()

        menuBar.onToggle = { [weak self] in self?.prefs.enabled.toggle() }
        menuBar.onRestore = { [weak self] in self?.restore() }
        menuBar.onSettings = { [weak self] in self?.settings.show() }
        #if PLAYGROUND
        menuBar.onPlayground = { [weak self] in self?.showPlayground() }
        #endif
        settings.onPreviewToast = { [weak self] in self?.feedback.previewToast() }
        feedback.onRestore = { [weak self] in self?.restore() }
        menuBar.canRestore = { [weak self] in self?.undo.entry.map { $0.result.displayHost ?? "" } }

        prefs.$alert.removeDuplicates().sink { [weak self] in
            if $0 == .notification { self?.feedback.requestNotificationPermission() } // picked in Settings or the menu
        }.store(in: &subs)
        prefs.$showMenuBarIcon.removeDuplicates().sink { [weak self] in self?.menuBar.setVisible($0) }.store(in: &subs)
        prefs.$enabled.removeDuplicates().sink { [weak self] on in
            self?.menuBar.setEnabled(on)
            self?.watcher.resync() // don't clean what was copied while it was off
            if !on { self?.undo.clear() }
        }.store(in: &subs)

        if CommandLine.arguments.contains("--self-test") { SelfTest.run(self); return }
        if prefs.isFirstLaunch() { settings.show() }
        #if PLAYGROUND
        if CommandLine.arguments.contains("--playground") { showPlayground() }
        #endif
    }

    #if PLAYGROUND
    func showPlayground() {
        if playground == nil { playground = PlaygroundWindowController(feedback: feedback) }
        playground?.show()
    }
    #endif

    /// Opening the app again (Finder, Spotlight) shows Settings: the way back when the menu bar icon is hidden.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        settings.show()
        return false
    }

    private func cleaned(_ result: CleanResult, _ original: String) {
        undo.remember(original, result)
        prefs.addRemoved(result.removed)
        feedback.cleaned(result, original: original)
    }

    /// Puts the original link back on the clipboard (and takes its trackers off the count).
    func restore() {
        guard let e = undo.take() else { return }
        watcher.write(e.original)
        prefs.addRemoved(-e.result.removed)
        feedback.restored(e.result.displayHost)
    }

    var pendingRestore: UndoStore.Entry? { undo.entry }
}

#if PLAYGROUND
/// `Unhook --toast-demo <style|all>`: plays toasts with a sample link, without watching the clipboard or adding a
/// menu bar item (so it can run next to your normal copy), then quits.
@MainActor
enum ToastDemo {
    static func run(_ arg: String, feedback: Feedback) {
        let styles = arg == "all" ? ToastStyle.allCases : ToastStyle(rawValue: arg).map { [$0] } ?? []
        guard !styles.isEmpty else {
            print("--toast-demo takes all, " + ToastStyle.allCases.map(\.rawValue).joined(separator: ", "))
            exit(2)
        }
        let gap = 3.0
        for (n, style) in styles.enumerated() {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6 + Double(n) * gap) {
                print(style.rawValue)
                feedback.previewToast(style)
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6 + Double(styles.count) * gap) { exit(0) }
    }
}
#endif

/// `Unhook --self-test`: runs the real watcher against the real clipboard (a tracked link in, the clean one out,
/// the counter up, Restore brings the original back), then puts your clipboard back and quits.
@MainActor
enum SelfTest {
    static func run(_ app: AppDelegate) {
        let pb = NSPasteboard.general
        let saved = pb.string(forType: .string)
        let prefs = Prefs.shared
        let wasEnabled = prefs.enabled
        prefs.enabled = true
        let before = prefs.trackersRemoved
        // Twitch params only: other link cleaners you may run (ClaudeNote) leave this one alone, so no race
        let original = "https://www.twitch.tv/videos/123456789?tt_medium=mobile_web_share&tt_content=vod&t=1h2m3s"
        let want = "https://www.twitch.tv/videos/123456789?t=1h2m3s"
        var ok = true
        func check(_ cond: Bool, _ what: String) {
            ok = ok && cond
            print("\(cond ? "PASS" : "FAIL") \(what)")
        }
        // a later runloop turn, so the watcher has its starting changeCount
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            pb.clearContents()
            pb.setString(original, forType: .string)
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                check(pb.string(forType: .string) == want, "clipboard cleaned → \(pb.string(forType: .string) ?? "nil")")
                check(prefs.trackersRemoved == before + 2, "counter \(before) → \(prefs.trackersRemoved) (+2)")
                check(app.pendingRestore?.original == original, "original kept for Restore")
                app.restore()
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                    check(pb.string(forType: .string) == original, "Restore puts the original back, not re-cleaned")
                    check(prefs.trackersRemoved == before, "counter back to \(before) after Restore")
                    check(app.pendingRestore == nil, "nothing left to restore")
                    prefs.enabled = wasEnabled
                    pb.clearContents()
                    if let saved { pb.setString(saved, forType: .string) }
                    print(ok ? "SELF-TEST PASSED" : "SELF-TEST FAILED")
                    exit(ok ? 0 : 1)
                }
            }
        }
    }
}
