import AppKit
import ServiceManagement
import SwiftUI

@MainActor
final class SettingsWindowController {
    private var window: NSWindow?
    var onPreviewToast: () -> Void = {}

    func show() {
        if window == nil {
            let host = NSHostingController(rootView: SettingsView(prefs: .shared, onPreviewToast: { [weak self] in self?.onPreviewToast() }))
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
    var onPreviewToast: () -> Void
    @State private var login = LoginItem.isOn
    @State private var loginNote: String?

    var body: some View {
        Form {
            Section {
                Toggle("Clean links you copy", isOn: $prefs.enabled)
                Picker(selection: $prefs.alert) {
                    ForEach(Alert.allCases) { Text($0.label).tag($0) }
                } label: {
                    Text("Notify")
                    Text(prefs.showMenuBarIcon
                         ? "Besides the menu bar icon."
                         : "The menu bar icon is hidden, so this is all you'll see.")
                }
                if prefs.alert == .toast {
                    #if PLAYGROUND
                    LabeledContent {
                        HStack(spacing: 6) {
                            Picker("Toast style", selection: $prefs.toastStyle) {
                                ForEach(ToastStyle.allCases) { Text($0.label).tag($0) }
                            }
                            .labelsHidden()
                            .fixedSize()
                            Button { onPreviewToast() } label: { Image(systemName: "play.fill") }
                                .help("Play a preview")
                        }
                    } label: {
                        Text("Toast style")
                        Text("Picking one plays a preview.")
                    }
                    .onChange(of: prefs.toastStyle) { onPreviewToast() }
                    #else
                    LabeledContent("Toast") {
                        Button { onPreviewToast() } label: { Label("Preview", systemImage: "play.fill") }
                    }
                    #endif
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
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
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
