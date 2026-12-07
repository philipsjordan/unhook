import AppKit
import SwiftUI

/// The optional menu bar item: a small link icon that, after a clean, springs open into a pill
/// ("✓ youtube.com · 3 removed") for a moment and shrinks back.
@MainActor
final class MenuBarController: NSObject, NSMenuDelegate {
    var onToggle: () -> Void = {}
    var onRestore: () -> Void = {}
    var onSettings: () -> Void = {}
    var canRestore: () -> String? = { nil } // host of the link that can be restored

    private var item: NSStatusItem?
    private let model = PillModel()
    private var length: CGFloat = MenuBarController.collapsedWidth
    private var animation: Timer?
    private var collapse: DispatchWorkItem?

    static let collapsedWidth: CGFloat = 26
    static let showFor: TimeInterval = 1.5
    private static let font = NSFont.systemFont(ofSize: 13, weight: .medium)

    func setVisible(_ visible: Bool) {
        if visible, item == nil { install() }
        if !visible, let item {
            NSStatusBar.system.removeStatusItem(item)
            self.item = nil
        }
    }

    func setEnabled(_ on: Bool) { model.enabled = on }

    /// Opens into a pill showing `text`, then shrinks back.
    func flash(_ text: String, symbol: String = "checkmark") {
        guard item != nil else { return }
        collapse?.cancel()
        withAnimation(.spring(duration: 0.35, bounce: 0.2)) {
            model.text = text
            model.symbol = symbol
            model.expanded = true
        }
        let textWidth = ceil((text as NSString).size(withAttributes: [.font: Self.font]).width)
        animateLength(to: PillView.leading + PillView.icon + PillView.spacing + textWidth + PillView.trailing)
        let w = DispatchWorkItem { [weak self] in
            guard let self else { return }
            withAnimation(.spring(duration: 0.35, bounce: 0)) { self.model.expanded = false }
            self.animateLength(to: Self.collapsedWidth)
        }
        collapse = w
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.showFor, execute: w)
    }

    private func install() {
        let item = NSStatusBar.system.statusItem(withLength: Self.collapsedWidth)
        length = Self.collapsedWidth
        model.expanded = false
        if let button = item.button {
            button.setAccessibilityLabel(AppInfo.name)
            button.toolTip = AppInfo.name
            let host = PassthroughHostingView(rootView: PillView(model: model))
            host.sizingOptions = [] // the status item sets the size, not the pill's content
            host.frame = button.bounds
            host.autoresizingMask = [.width, .height]
            button.addSubview(host)
        }
        let menu = NSMenu()
        menu.delegate = self
        menu.autoenablesItems = false
        item.menu = menu
        self.item = item
    }

    /// NSStatusItem.length isn't animatable, so a small spring is stepped by hand (~60 fps, ≤1 s).
    private func animateLength(to target: CGFloat) {
        animation?.invalidate()
        let from = length, start = CACurrentMediaTime()
        let response = 0.42, damping = 0.8
        let w0 = 2 * Double.pi / response, wd = w0 * (1 - damping * damping).squareRoot()
        let t = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] timer in
            MainActor.assumeIsolated {
                guard let self, let item = self.item else { timer.invalidate(); return }
                let t = CACurrentMediaTime() - start
                let decay = exp(-damping * w0 * t) * (cos(wd * t) + damping * w0 / wd * sin(wd * t))
                var x = target + (from - target) * decay
                if t > 1 || abs(x - target) < 0.3 { x = target; timer.invalidate() }
                self.length = x
                item.length = x.rounded()
            }
        }
        RunLoop.main.add(t, forMode: .common)
        animation = t
    }

    // MARK: Menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let prefs = Prefs.shared
        let toggle = NSMenuItem(title: "Clean Copied Links", action: #selector(toggle), keyEquivalent: "")
        toggle.state = prefs.enabled ? .on : .off
        toggle.target = self
        menu.addItem(toggle)
        menu.addItem(.separator())

        let host = canRestore()
        let restore = NSMenuItem(title: "Restore Original Link", action: #selector(restore), keyEquivalent: "")
        restore.target = self
        restore.isEnabled = host != nil
        if let host { restore.toolTip = "Puts the original \(host) link back on the clipboard" }
        menu.addItem(restore)

        let count = NSMenuItem(title: Prefs.countText(prefs.trackersRemoved), action: nil, keyEquivalent: "")
        count.isEnabled = false
        menu.addItem(count)
        menu.addItem(.separator())

        let settings = NSMenuItem(title: "Settings…", action: #selector(settings), keyEquivalent: ",")
        settings.target = self
        menu.addItem(settings)
        menu.addItem(NSMenuItem(title: "Quit \(AppInfo.name)", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
    }

    @objc private func toggle() { onToggle() }
    @objc private func restore() { onRestore() }
    @objc private func settings() { onSettings() }
}

@MainActor
final class PillModel: ObservableObject {
    @Published var expanded = false
    @Published var text = ""
    @Published var symbol = "checkmark"
    @Published var enabled = true
}

/// Only the icon takes part in layout; the text hangs off it in an overlay and the whole thing is clipped,
/// so a growing status item reveals the text as it widens and a collapsed one shows just the icon.
struct PillView: View {
    @ObservedObject var model: PillModel
    static let leading: CGFloat = 6, icon: CGFloat = 14, spacing: CGFloat = 5, trailing: CGFloat = 9

    var body: some View {
        Image(systemName: model.expanded ? model.symbol : "link")
            .font(.system(size: 12.5, weight: .semibold))
            .frame(width: Self.icon)
            .contentTransition(.symbolEffect(.replace))
            .overlay(alignment: .leading) {
                Text(model.text)
                    .font(.system(size: 13, weight: .medium))
                    .fixedSize()
                    .offset(x: Self.icon + Self.spacing)
                    .opacity(model.expanded ? 1 : 0)
            }
            .opacity(model.enabled || model.expanded ? 1 : 0.4)
            .padding(.leading, Self.leading)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background(Capsule().fill(Color.primary.opacity(model.expanded ? 0.14 : 0)).padding(.vertical, 2))
            .clipped()
            .foregroundStyle(.primary)
    }
}

/// Lets clicks through to the status item's button, which opens the menu.
final class PassthroughHostingView<Content: View>: NSHostingView<Content> {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}
