import AppKit
import ServiceManagement
import SwiftUI

@MainActor
final class SettingsWindowController {
    private var window: NSWindow?
    var onFeedbackChange: (FeedbackStyle) -> Void = { _ in }

    func show() {
        if window == nil {
            let host = NSHostingController(rootView: SettingsView(prefs: .shared, onFeedbackChange: { [weak self] in
                self?.onFeedbackChange($0)
            }))
            let w = NSWindow(contentViewController: host)
            w.title = "\(AppInfo.name) Settings"
            w.styleMask = [.titled, .closable]
            w.isReleasedWhenClosed = false
            w.center()
            window = w
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}

struct SettingsView: View {
    @ObservedObject var prefs: Prefs
    var onFeedbackChange: (FeedbackStyle) -> Void
    @State private var login = LoginItem.isOn
    @State private var loginNote: String?

    var body: some View {
        Form {
            Section {
                Toggle("Clean links you copy", isOn: $prefs.enabled)
                Picker("After cleaning", selection: $prefs.feedback) {
                    ForEach(FeedbackStyle.allCases) { Text($0.label).tag($0) }
                }
                .onChange(of: prefs.feedback) { _, new in onFeedbackChange(new) }
                Toggle(isOn: $prefs.cleanFigma) {
                    Text("Clean Figma links")
                    Text("Removes the share token. Node and page links stay.")
                }
            } footer: {
                if prefs.feedback == .menuBar && !prefs.showMenuBarIcon {
                    Text("The menu bar icon is hidden, so you'll see a toast instead.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }

            Section {
                Toggle(isOn: $prefs.showMenuBarIcon) {
                    Text("Show in menu bar")
                    Text("When hidden, open \(AppInfo.name) again to get back here.")
                }
                Toggle(isOn: Binding(get: { login }, set: setLogin)) {
                    Text("Open at login")
                    if let loginNote { Text(loginNote) }
                }
            }

            Section {
                LabeledContent(Prefs.countText(prefs.trackersRemoved)) {
                    Button("Reset") { prefs.resetCounter() }
                        .disabled(prefs.trackersRemoved == 0)
                }
            } footer: {
                Text("Everything happens on this Mac. \(AppInfo.name) never goes online and only saves these settings and the count. The original link stays in memory for a minute, so you can restore it from the menu.")
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .formStyle(.grouped)
        .frame(width: 420)
        .fixedSize(horizontal: false, vertical: true)
        .onAppear { login = LoginItem.isOn; loginNote = LoginItem.note }
    }

    private func setLogin(_ on: Bool) {
        loginNote = LoginItem.set(on)
        login = LoginItem.isOn
    }
}

/// Open at login via SMAppService (registers this app bundle; nothing extra to install).
enum LoginItem {
    static var isOn: Bool { SMAppService.mainApp.status == .enabled }

    static var note: String? {
        SMAppService.mainApp.status == .requiresApproval ? "Allow it in System Settings › General › Login Items." : nil
    }

    /// Returns a note to show when it didn't work.
    static func set(_ on: Bool) -> String? {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            return note
        } catch {
            return on ? "Couldn't turn this on: \(error.localizedDescription)" : nil
        }
    }
}
