import AppKit
import SwiftUI

/// The optional menu bar item: a small link icon that, after a clean, opens into a pill
/// ("✓ youtube.com · 3 removed") for a moment and rolls back up.
@MainActor
final class MenuBarController: NSObject, NSMenuDelegate {
    var onToggle: () -> Void = {}
    var onRestore: () -> Void = {}
    var onSettings: () -> Void = {}
    var onPlayground: () -> Void = {}
    var canRestore: () -> String? = { nil } // host of the link that can be restored

    private var item: NSStatusItem?
    private let menu = NSMenu()
    private let model = PillModel()
    private var host: NSView?
    private var collapse: DispatchWorkItem?
    private var pending: DispatchWorkItem?

    // Two motions, so nothing is ever drawn over the neighbouring icons:
    // 1. The status item is resized once and macOS slides the icons apart with its own animation. That animation
    //    moves the item's left edge cleanly but lets its right side stick out over the icons to its right, so
    //    meanwhile only the icon is drawn, riding the left edge.
    // 2. Once the space is ours, `fill` (the visible pill width) unrolls to the right on a spring, stepped on the
    //    display's refresh (120 Hz on ProMotion). Closing runs the same in reverse.
    private var fill = Spring(position: MenuBarController.collapsedWidth)
    private var reserved = MenuBarController.collapsedWidth
    /// Set while rolling up (or making way for shorter text): the width to hand back near the end.
    private var releaseTo: CGFloat?
    private var openWidth = MenuBarController.collapsedWidth
    private var link: CADisplayLink?
    private var lastTick: CFTimeInterval?

    static let collapsedWidth: CGFloat = 26
    /// Time to hold the pill fully open.
    static let showFor: TimeInterval = 1.5
    /// About how long macOS takes to slide the menu bar icons after a resize.
    static let slide: TimeInterval = 0.3
    /// Rolling up, the room is handed back this close to the end. macOS narrows the item at once but takes a beat
    /// to start sliding, so waiting for the very end leaves a pause; earlier would cut off the visible pill.
    static let releaseAt: CGFloat = 6
    private static let font = NSFont.systemFont(ofSize: 13, weight: .medium)

    func setVisible(_ visible: Bool) {
        if visible, item == nil { install() }
        if !visible, let item {
            stopTicking()
            collapse?.cancel()
            pending?.cancel()
            NSStatusBar.system.removeStatusItem(item)
            self.item = nil
        }
    }

    func setEnabled(_ on: Bool) { model.enabled = on }

    /// Opens into a pill showing `text`, then shrinks back.
    func flash(_ text: String, symbol: String = "checkmark") {
        guard item != nil else { return }
        collapse?.cancel()
        pending?.cancel()
        model.text = text
        withAnimation(.snappy(duration: 0.25)) {
            model.symbol = symbol
            model.expanded = true
        }
        let textWidth = ceil((text as NSString).size(withAttributes: [.font: Self.font]).width)
        openWidth = PillView.leading + PillView.icon + PillView.spacing + textWidth + PillView.trailing

        var wait: TimeInterval = 0
        releaseTo = nil
        if openWidth > reserved + 0.5 { // need more room: let macOS make it first
            setReserved(openWidth)
            wait = Self.slide
        } else if openWidth < reserved - 0.5 { // shorter text: roll in to it, then give the rest back
            releaseTo = openWidth
        }
        let grow = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.fill.retarget(self.openWidth, response: 0.42, damping: 0.88)
            self.startTicking()
        }
        pending = grow
        DispatchQueue.main.asyncAfter(deadline: .now() + wait, execute: grow)

        let close = DispatchWorkItem { [weak self] in
            guard let self else { return }
            withAnimation(.snappy(duration: 0.25)) { self.model.expanded = false }
            self.fill.retarget(Self.collapsedWidth, response: 0.38, damping: 1) // rolls up without bouncing
            self.releaseTo = Self.collapsedWidth
            self.startTicking()
        }
        collapse = close
        DispatchQueue.main.asyncAfter(deadline: .now() + wait + Self.showFor, execute: close)
    }

    private func install() {
        let item = NSStatusBar.system.statusItem(withLength: Self.collapsedWidth)
        fill = Spring(position: Self.collapsedWidth)
        reserved = Self.collapsedWidth
        model.expanded = false
        model.progress = 0
        if let button = item.button {
            button.setAccessibilityLabel(AppInfo.name)
            button.toolTip = AppInfo.name
            // the menu opens on a left or a right click (with `item.menu` set it would only take the left one)
            button.target = self
            button.action = #selector(openMenu)
            button.sendAction(on: [.leftMouseDown, .rightMouseDown])
            let host = PassthroughHostingView(rootView: PillView(model: model))
            host.sizingOptions = [] // sized by `fill`, not by the pill's content
            host.frame = NSRect(x: 0, y: 0, width: Self.collapsedWidth, height: button.bounds.height)
            host.autoresizingMask = [.height] // pinned to the left edge: it rides along while macOS slides the item
            button.addSubview(host)
            self.host = host
        }
        menu.delegate = self
        menu.autoenablesItems = false
        self.item = item
    }

    private func setReserved(_ width: CGFloat) {
        reserved = width
        item?.length = width
    }

    private func startTicking() {
        guard link == nil, let button = item?.button else { return }
        let l = button.displayLink(target: self, selector: #selector(tick(_:)))
        l.add(to: .main, forMode: .common)
        link = l
        lastTick = nil
    }

    private func stopTicking() {
        link?.invalidate()
        link = nil
    }

    @objc private func tick(_ l: CADisplayLink) {
        guard let item, let button = item.button else { stopTicking(); return }
        let now = l.targetTimestamp
        let dt = min(lastTick.map { now - $0 } ?? l.duration, 1.0 / 30) // a stalled frame doesn't jump
        lastTick = now
        let done = fill.step(dt)
        if let r = releaseTo, fill.target == r, fill.position - r < Self.releaseAt {
            releaseTo = nil
            setReserved(r) // macOS slides the icons home while the last few points roll up
        }
        // whole device pixels: smooth on Retina without blurry half-pixel edges. While growing, never past the
        // space we hold; while rolling up the room may already be given back, and the pill must not snap to it.
        let scale = button.window?.backingScaleFactor ?? 2
        let limit = fill.target < openWidth - 0.5 ? openWidth : reserved
        let width = min((fill.position * scale).rounded() / scale, limit)
        host?.frame.size.width = width
        let range = openWidth - Self.collapsedWidth
        model.progress = range > 0 ? min(max((width - Self.collapsedWidth) / range, 0), 1) : 0
        if done { stopTicking() }
    }

    // MARK: Menu

    /// Attached only while it's open, so both mouse buttons get here first.
    @objc func openMenu() {
        guard let item, let button = item.button else { return }
        item.menu = menu
        button.performClick(nil)
    }

    func menuDidClose(_ menu: NSMenu) {
        item?.menu = nil
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let prefs = Prefs.shared
        // Wi-Fi style: the name with an on/off switch
        let toggle = NSMenuItem()
        toggle.view = SwitchMenuItemView(title: AppInfo.name, isOn: prefs.enabled) { [weak self] _ in self?.onToggle() }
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

        let alerts = NSMenu()
        for a in Alert.allCases {
            let i = NSMenuItem(title: a.label, action: #selector(pickAlert(_:)), keyEquivalent: "")
            i.target = self
            i.representedObject = a.rawValue
            i.state = prefs.alert == a ? .on : .off
            alerts.addItem(i)
        }
        let alertItem = NSMenuItem(title: "Notify", action: nil, keyEquivalent: "")
        alertItem.submenu = alerts
        menu.addItem(alertItem)

        let settings = NSMenuItem(title: "Settings…", action: #selector(settings), keyEquivalent: ",")
        settings.target = self
        menu.addItem(settings)
        #if PLAYGROUND
        // shows in place of Settings while ⌥ is held
        let playground = NSMenuItem(title: "Toast Playground…", action: #selector(playground), keyEquivalent: ",")
        playground.keyEquivalentModifierMask = [.command, .option]
        playground.isAlternate = true
        playground.target = self
        menu.addItem(playground)
        #endif
        menu.addItem(NSMenuItem(title: "Quit \(AppInfo.name)", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
    }

    @objc private func pickAlert(_ sender: NSMenuItem) {
        if let raw = sender.representedObject as? String, let a = Alert(rawValue: raw) { Prefs.shared.alert = a }
    }
    @objc private func restore() { onRestore() }
    @objc private func settings() { onSettings() }
    @objc private func playground() { onPlayground() }
}

@MainActor
final class PillModel: ObservableObject {
    @Published var expanded = false
    @Published var text = ""
    @Published var symbol = "checkmark"
    @Published var enabled = true
    /// 0 = collapsed icon, 1 = fully open pill (a touch over 1 while it overshoots).
    @Published var progress: CGFloat = 0
}

/// Only the icon takes part in layout; the text hangs off it in an overlay and the whole thing is clipped,
/// so a growing status item reveals the text as it widens and a collapsed one shows just the icon.
/// Fill and text fade follow `progress` (the width), not a timer of their own.
struct PillView: View {
    @ObservedObject var model: PillModel
    static let leading: CGFloat = 6, icon: CGFloat = 14, spacing: CGFloat = 5, trailing: CGFloat = 9

    var body: some View {
        let p = Double(model.progress)
        Image(systemName: model.expanded ? model.symbol : "link")
            .font(.system(size: 12.5, weight: .semibold))
            .frame(width: Self.icon)
            .contentTransition(.symbolEffect(.replace))
            .overlay(alignment: .leading) {
                Text(model.text)
                    .font(.system(size: 13, weight: .medium))
                    .fixedSize()
                    .offset(x: Self.icon + Self.spacing)
                    .opacity(smoothstep(0.35, 0.95, p)) // in once there's room for it, out before it's cut off
            }
            .opacity(model.enabled || model.expanded ? 1 : 0.4)
            .padding(.leading, Self.leading)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background(Capsule().fill(Color.primary.opacity(0.14 * smoothstep(0, 0.5, p))).padding(.vertical, 2))
            .clipped()
            .foregroundStyle(.primary)
    }

    private func smoothstep(_ a: Double, _ b: Double, _ x: Double) -> Double {
        let t = min(max((x - a) / (b - a), 0), 1)
        return t * t * (3 - 2 * t)
    }
}

/// A damped spring stepped in small fixed substeps (stable at any frame rate). Retargeting keeps the
/// current velocity, so a new clean during the shrink turns around smoothly instead of restarting.
struct Spring {
    var position: CGFloat
    var velocity: CGFloat = 0
    var target: CGFloat
    private var stiffness: CGFloat = 200
    private var dampingCoefficient: CGFloat = 25

    init(position: CGFloat) {
        self.position = position
        target = position
    }

    /// `response`: seconds for one oscillation; `damping`: 1 = no overshoot, lower = more bounce.
    mutating func retarget(_ t: CGFloat, response: CGFloat, damping: CGFloat) {
        target = t
        stiffness = pow(2 * .pi / response, 2)
        dampingCoefficient = 4 * .pi * damping / response
    }

    /// Advances by `dt` seconds; true once it has come to rest.
    mutating func step(_ dt: CGFloat) -> Bool {
        let n = max(1, Int((dt / (1.0 / 480)).rounded(.up)))
        let h = dt / CGFloat(n)
        for _ in 0..<n {
            let a = -stiffness * (position - target) - dampingCoefficient * velocity
            velocity += a * h
            position += velocity * h
        }
        if abs(position - target) < 0.05 && abs(velocity) < 0.5 {
            position = target
            velocity = 0
            return true
        }
        return false
    }
}

/// A menu row like Wi-Fi's: bold title on the left, a switch on the right. Flipping it leaves the menu open.
final class SwitchMenuItemView: NSView {
    init(title: String, isOn: Bool, onChange: @escaping (Bool) -> Void) {
        super.init(frame: NSRect(x: 0, y: 0, width: 220, height: 30))
        autoresizingMask = [.width]

        let label = NSTextField(labelWithString: title)
        label.font = .boldSystemFont(ofSize: NSFont.systemFontSize)
        label.translatesAutoresizingMaskIntoConstraints = false
        let toggle = MenuSwitch(isOn: isOn, onChange: onChange)
        toggle.setAccessibilityLabel(title)
        toggle.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        addSubview(toggle)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
            toggle.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14),
            toggle.centerYAnchor.constraint(equalTo: centerYAnchor),
            toggle.leadingAnchor.constraint(greaterThanOrEqualTo: label.trailingAnchor, constant: 12),
        ])
    }

    required init?(coder: NSCoder) { fatalError() }
}

/// A small switch drawn in the accent colour. NSSwitch can't be used here: Unhook is never the active app
/// while its menu is open, so NSSwitch draws itself greyed out, as if it were off or disabled.
final class MenuSwitch: NSView {
    private let onChange: (Bool) -> Void
    private let track = CALayer()
    private let knob = CALayer()
    private(set) var isOn: Bool
    private static let size = NSSize(width: 32, height: 18), inset: CGFloat = 1.5

    init(isOn: Bool, onChange: @escaping (Bool) -> Void) {
        self.isOn = isOn
        self.onChange = onChange
        super.init(frame: NSRect(origin: .zero, size: Self.size))
        wantsLayer = true
        track.cornerRadius = Self.size.height / 2
        let k = Self.size.height - 2 * Self.inset
        knob.bounds = CGRect(x: 0, y: 0, width: k, height: k)
        knob.cornerRadius = k / 2
        knob.backgroundColor = .white
        knob.shadowOpacity = 0.25
        knob.shadowRadius = 1
        knob.shadowOffset = CGSize(width: 0, height: -0.5)
        layer?.addSublayer(track)
        track.addSublayer(knob)
        setAccessibilityElement(true)
        setAccessibilityRole(.checkBox)
        setAccessibilitySubrole(.switch)
    }

    required init?(coder: NSCoder) { fatalError() }

    override var intrinsicContentSize: NSSize { Self.size }
    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func layout() {
        super.layout()
        update(animated: false)
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        update(animated: false)
    }

    override func mouseDown(with event: NSEvent) {} // act on mouse up, like a switch
    override func mouseUp(with event: NSEvent) {
        guard bounds.contains(convert(event.locationInWindow, from: nil)) else { return }
        isOn.toggle()
        update(animated: true)
        onChange(isOn)
    }

    override func accessibilityValue() -> Any? { isOn ? 1 : 0 }
    override func accessibilityPerformPress() -> Bool {
        isOn.toggle()
        update(animated: true)
        onChange(isOn)
        return true
    }

    private func update(animated: Bool) {
        CATransaction.begin()
        CATransaction.setDisableActions(!animated)
        CATransaction.setAnimationDuration(0.2)
        effectiveAppearance.performAsCurrentDrawingAppearance {
            track.frame = bounds
            track.backgroundColor = (isOn ? NSColor.controlAccentColor : NSColor.labelColor.withAlphaComponent(0.12)).cgColor
        }
        let k = knob.bounds.width
        let x = isOn ? bounds.width - Self.inset - k / 2 : Self.inset + k / 2
        knob.position = CGPoint(x: x, y: bounds.height / 2)
        CATransaction.commit()
    }
}

/// Lets clicks through to the status item's button, which opens the menu.
final class PassthroughHostingView<Content: View>: NSHostingView<Content> {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}
