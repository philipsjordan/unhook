import AppKit
import SwiftUI

/// The optional menu bar item: a small link icon that, after a clean, grows a pill to its left
/// ("youtube.com · 3 removed ✓") for a moment and folds back into the icon.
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
    /// The resting icon, drawn in the status item itself.
    private var host: NSView?
    private var collapse: DispatchWorkItem?
    private var pending: DispatchWorkItem?
    private var settle: DispatchWorkItem?

    // One motion, and the icon never moves:
    // When a status item changes width, macOS moves its left edge smoothly but briefly draws its right side over the
    // icons to its right, so nothing drawn inside the item can stay put while it resizes. So for the length of a
    // flash the pill is drawn in `overlay`, a click-through window pinned to the screen with its right end exactly
    // where the icon sits, and the item itself only holds the room (blank). The pill grows left on a spring that
    // starts a beat after macOS starts sliding the icons on the left away, so it trails them and never covers one.
    // Closing folds it back into the icon first, then hands the room back. Once macOS has finished sliding, the item
    // draws the icon again and the overlay goes.
    private var overlay: PillOverlay?
    private var fill = PillMotion(position: MenuBarController.collapsedWidth)
    private var reserved = MenuBarController.collapsedWidth
    /// Set while folding up (or making way for shorter text): the width to hand back near the end.
    private var releaseTo: CGFloat?
    private var openWidth = MenuBarController.collapsedWidth
    private var link: CADisplayLink?
    private var lastTick: CFTimeInterval?

    /// The item at rest: about a standard square item (22.5 pt here), so its click highlight is no wider than the
    /// system's own icons.
    static let collapsedWidth: CGFloat = 22
    /// Time to hold the pill fully open.
    static let showFor: TimeInterval = 1.5
    /// About how long macOS takes to slide the menu bar icons after a resize (measured: ~0.33 s, eased).
    static let slide: TimeInterval = 0.38
    private static let font = NSFont.systemFont(ofSize: 13, weight: .medium)

    func setVisible(_ visible: Bool) {
        if visible, item == nil { install() }
        if !visible, let item {
            stopTicking()
            collapse?.cancel()
            pending?.cancel()
            settle?.cancel()
            overlay?.close()
            overlay = nil
            NSStatusBar.system.removeStatusItem(item)
            self.item = nil
        }
    }

    func setEnabled(_ on: Bool) { model.enabled = on }

    /// Grows a pill showing `text` out of the icon, then folds it back.
    func flash(_ text: String, symbol: String = "checkmark") {
        guard item != nil else { return }
        collapse?.cancel()
        pending?.cancel()
        settle?.cancel()
        let textWidth = ceil((text as NSString).size(withAttributes: [.font: Self.font]).width)
        openWidth = PillView.leading + PillView.icon + PillView.spacing + textWidth + PillView.trailing
        model.openWidth = openWidth
        // menu bar hidden (full screen) or off screen: just note the state, no animation
        guard let anchor = iconFrameOnScreen(), beginOverlay(anchor: anchor, width: max(openWidth, reserved)) else {
            model.text = text
            model.symbol = symbol
            return
        }
        model.text = text
        withAnimation(.snappy(duration: 0.25)) {
            model.symbol = symbol
            model.expanded = true
        }
        if let window = item?.button?.window, let item, reserved == item.length { // at rest, the window is the
            // item plus its padding on both sides (8 pt here; less on some setups)
            PillMotion.slack = max(0, (window.frame.width - item.length) / 2 - 2)
        }

        var wait: TimeInterval = 0
        releaseTo = nil
        if openWidth > reserved + 0.5 { // more room needed: ask, and start once the pill can't catch the icons up
            wait = fill.leadBehindSlide(to: openWidth, roomFrom: reserved, duration: PillTiming.open)
            setReserved(openWidth)
        } else if openWidth < reserved - 0.5 { // shorter text: fold in to it, then give the rest back
            releaseTo = openWidth
        }
        let grow = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.fill.retarget(self.openWidth, duration: PillTiming.open)
            self.startTicking()
        }
        pending = grow
        DispatchQueue.main.asyncAfter(deadline: .now() + wait, execute: grow)

        let close = DispatchWorkItem { [weak self] in
            guard let self else { return }
            withAnimation(.snappy(duration: 0.25)) { self.model.expanded = false }
            self.fill.retarget(Self.collapsedWidth, duration: PillTiming.close)
            self.releaseTo = Self.collapsedWidth
            self.startTicking()
        }
        collapse = close
        DispatchQueue.main.asyncAfter(deadline: .now() + wait + PillTiming.open * 0.5 + Self.showFor, execute: close)
    }

    private func install() {
        let item = NSStatusBar.system.statusItem(withLength: Self.collapsedWidth)
        fill = PillMotion(position: Self.collapsedWidth)
        reserved = Self.collapsedWidth
        model.expanded = false
        model.width = Self.collapsedWidth
        if let button = item.button {
            button.setAccessibilityLabel(AppInfo.name)
            button.toolTip = AppInfo.name
            // the menu opens on a left or a right click (with `item.menu` set it would only take the left one)
            button.target = self
            button.action = #selector(openMenu)
            button.sendAction(on: [.leftMouseDown, .rightMouseDown])
            let host = PassthroughHostingView(rootView: PillView(model: model))
            host.sizingOptions = []
            host.frame = NSRect(x: button.bounds.width - Self.collapsedWidth, y: 0, width: Self.collapsedWidth,
                                height: button.bounds.height)
            host.autoresizingMask = [.height, .minXMargin] // the icon sits at the item's right end
            button.addSubview(host)
            self.host = host
        }
        menu.delegate = self
        menu.autoenablesItems = false
        self.item = item
    }

    /// Where the item's right end (the icon) is on screen, if the menu bar is showing.
    private func iconFrameOnScreen() -> NSRect? {
        guard let button = item?.button, let window = button.window, let screen = window.screen,
              window.occlusionState.contains(.visible) else { return nil }
        let r = window.convertToScreen(button.convert(button.bounds, to: nil))
        guard screen.frame.intersects(r) else { return nil }
        // only the right end is trusted: while a resize is under way the left part may already be wider
        return NSRect(x: r.maxX - Self.collapsedWidth, y: r.minY, width: Self.collapsedWidth, height: r.height)
    }

    /// Shows the overlay over the icon (or keeps the one that's up) and blanks the item. False if it can't.
    private func beginOverlay(anchor: NSRect, width: CGFloat) -> Bool {
        if let overlay {
            overlay.place(rightEdge: overlay.rightEdge, y: overlay.frame.minY, width: width + PillView.overhang,
                          height: overlay.frame.height)
            return true
        }
        guard let button = item?.button else { return false }
        let o = PillOverlay(model: model, appearance: button.effectiveAppearance)
        o.place(rightEdge: anchor.maxX + PillView.overhang, y: anchor.minY, width: width + PillView.overhang,
                height: anchor.height)
        o.setPill(width: fill.position)
        o.orderFrontRegardless()
        o.displayIfNeeded()
        CATransaction.flush()
        host?.isHidden = true // the overlay now draws the icon in the same spot
        overlay = o
        return true
    }

    /// Back to the item drawing its own icon, once macOS has finished sliding.
    private func endOverlay() {
        host?.isHidden = false
        host?.displayIfNeeded()
        overlay?.orderOut(nil)
        overlay?.close()
        overlay = nil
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
        guard item != nil, let overlay else { stopTicking(); return }
        let now = l.targetTimestamp
        let dt = min(lastTick.map { now - $0 } ?? l.duration, 1.0 / 30) // a stalled frame doesn't jump
        lastTick = now
        let done = fill.step(dt)
        // The room goes back at the first moment the icons, sliding back on macOS's curve, can no longer catch the
        // folding pill: they close up right behind it instead of after a pause.
        if let r = releaseTo, fill.target == r, fill.canRelease(room: reserved, to: r) {
            releaseTo = nil
            setReserved(r)
        }
        // whole device pixels: smooth on Retina without blurry half-pixel edges. Growing, never wider than the room
        // we hold; folding, the room may already be on its way back and the pill keeps folding at its own pace.
        let scale = overlay.backingScaleFactor
        var width = (fill.position * scale).rounded() / scale
        if fill.target >= fill.position { width = min(width, max(reserved, Self.collapsedWidth)) }
        overlay.setPill(width: width)
        if done {
            stopTicking()
            if let r = releaseTo { releaseTo = nil; setReserved(r) } // a pill that folds faster than the icons can follow
            if fill.target <= Self.collapsedWidth + 0.5 { // folded up: hand the drawing back after the slide
                let s = DispatchWorkItem { [weak self] in self?.endOverlay() }
                settle = s
                DispatchQueue.main.asyncAfter(deadline: .now() + Self.slide, execute: s)
            }
        }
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
    /// The pill's visible width, stepped by the spring; `MenuBarController.collapsedWidth` is just the icon.
    @Published var width: CGFloat = MenuBarController.collapsedWidth
    var openWidth: CGFloat = MenuBarController.collapsedWidth
    /// 0 = just the icon, 1 = fully open.
    var progress: CGFloat {
        let range = openWidth - MenuBarController.collapsedWidth
        return range > 0 ? min(max((width - MenuBarController.collapsedWidth) / range, 0), 1) : 0
    }
}

/// The icon sits at the right end and never moves; the text hangs off its left side in an overlay and the whole thing
/// is clipped to `width`, so a widening pill reveals the text right to left and a collapsed one shows just the icon.
/// Fill and text fade follow the width, not a timer of their own.
struct PillView: View {
    @ObservedObject var model: PillModel
    /// `leading` is the text's side, `trailing` the icon's (the icon's centre is 11 pt from the right end, the
    /// middle of the collapsed item).
    static let leading: CGFloat = 9, icon: CGFloat = 16, spacing: CGFloat = 5, trailing: CGFloat = 3
    /// The open pill's rounded end reaches this far past the item, into the item's own padding, so the icon has as
    /// much room on its right as the text has on its left. Only the overlay draws it.
    static let overhang: CGFloat = 3
    /// Points drawn past `model.width` on the right: `overhang` in the overlay, 0 in the item.
    var overhang: CGFloat = 0

    var body: some View {
        let p = Double(model.progress)
        LinkOrSymbol(symbol: model.expanded ? model.symbol : nil)
            .font(.system(size: 12.5, weight: .semibold))
            .frame(width: Self.icon)
            .overlay(alignment: .trailing) {
                Text(model.text)
                    .font(.system(size: 13, weight: .medium))
                    .fixedSize()
                    .offset(x: -(Self.icon + Self.spacing))
                    .opacity(smoothstep(0.35, 0.95, p)) // in once there's room for it, out before it's cut off
            }
            .opacity(model.enabled || model.expanded ? 1 : 0.4)
            .padding(.trailing, Self.trailing + overhang)
            .frame(width: model.width + overhang, alignment: .trailing)
            .frame(maxHeight: .infinity)
            .background(Capsule().fill(Color.primary.opacity(0.14 * smoothstep(0, 0.5, p))).padding(.vertical, 2))
            .clipped()
            .frame(maxWidth: .infinity, alignment: .trailing)
            .foregroundStyle(.primary)
    }

    private func smoothstep(_ a: Double, _ b: Double, _ x: Double) -> Double {
        let t = min(max((x - a) / (b - a), 0), 1)
        return t * t * (3 - 2 * t)
    }
}

/// How the pill moves. The playground can change these; the defaults are what ships.
enum PillTiming {
    static var curve = PillCurve.easeOutQuart
    /// Folding up with an ease-out would hide the text and fill in the first tenth of a second (they fade with the
    /// width), so it folds on an ease-in-out.
    static var foldCurve = PillCurve.easeInOutCubic
    /// Seconds to grow and to fold (the spring sets its own pace from these).
    static var open: TimeInterval = 0.55
    static var close: TimeInterval = 0.4
}

enum PillCurve: String, CaseIterable, Identifiable {
    case spring, easeOutCubic, easeOutQuart, easeOutQuint, easeOutExpo, easeOutCirc, easeInOutCubic, easeInOutQuart
    var id: String { rawValue }
    var label: String {
        switch self {
        case .spring: "Spring"
        case .easeOutCubic: "Ease out (cubic)"
        case .easeOutQuart: "Ease out (quart)"
        case .easeOutQuint: "Ease out (quint)"
        case .easeOutExpo: "Ease out (expo)"
        case .easeOutCirc: "Ease out (circ)"
        case .easeInOutCubic: "Ease in-out (cubic)"
        case .easeInOutQuart: "Ease in-out (quart)"
        }
    }
    /// 0...1 → 0...1
    func callAsFunction(_ x: Double) -> Double {
        let x = min(max(x, 0), 1)
        switch self {
        case .spring, .easeOutCubic: return 1 - pow(1 - x, 3)
        case .easeOutQuart: return 1 - pow(1 - x, 4)
        case .easeOutQuint: return 1 - pow(1 - x, 5)
        case .easeOutExpo: return x >= 1 ? 1 : 1 - pow(2, -10 * x)
        case .easeOutCirc: return sqrt(1 - pow(x - 1, 2))
        case .easeInOutCubic: return x < 0.5 ? 4 * x * x * x : 1 - pow(-2 * x + 2, 3) / 2
        case .easeInOutQuart: return x < 0.5 ? 8 * pow(x, 4) : 1 - pow(-2 * x + 2, 4) / 2
        }
    }
}

/// How far macOS has slid the menu bar icons, 0...1, `t` seconds after a status item changes width. Measured on a
/// recording (120 fps): a frame's wait, then an ease-in-out of about a third of a second.
enum MenuBarSlide {
    private static let step = 1.0 / 30
    private static let table: [Double] = [0, 0, 0.07, 0.22, 0.40, 0.56, 0.69, 0.82, 0.90, 0.93, 0.97, 0.99, 1]
    static func progress(_ t: Double) -> Double {
        guard t > 0 else { return 0 }
        let i = t / step
        let lo = Int(i)
        guard lo + 1 < table.count else { return 1 }
        return table[lo] + (table[lo + 1] - table[lo]) * (i - Double(lo))
    }
}

/// The pill's width over time: a timed curve (`PillTiming.curve`) or the spring. Retargeting mid-way starts the new
/// move from wherever it is. It can also look ahead, which the menu bar uses to keep the pill clear of the icons
/// macOS is sliding.
struct PillMotion {
    private(set) var position: CGFloat
    private(set) var target: CGFloat
    private var from: CGFloat
    private var elapsed: Double = 0
    private var duration: Double = 0
    private var curve = PillTiming.curve
    private var spring: Spring
    /// Points the pill may reach past the room it holds while macOS slides: the item's own padding (measured in
    /// `MenuBarController.padding`), less 2 points so it never touches the next item.
    static var slack: CGFloat = 6

    init(position: CGFloat) {
        self.position = position
        target = position
        from = position
        spring = Spring(position: position)
    }

    mutating func retarget(_ t: CGFloat, duration: Double) {
        curve = t < position ? PillTiming.foldCurve : PillTiming.curve
        if curve == .spring {
            spring = Spring(position: position, velocity: spring.velocity)
            // about the same time to settle as the timed curves; folding up never bounces
            spring.retarget(t, response: duration * 0.8, damping: t < position ? 1 : 0.9)
        }
        from = position
        target = t
        elapsed = 0
        self.duration = max(duration, 0.05)
    }

    /// Advances by `dt` seconds; true once it has arrived.
    mutating func step(_ dt: Double) -> Bool {
        if curve == .spring {
            let done = spring.step(dt)
            position = spring.position
            return done
        }
        elapsed += dt
        position = from + (target - from) * CGFloat(curve(elapsed / duration))
        if elapsed >= duration { position = target; return true }
        return false
    }

    /// Where it will be `t` seconds from now.
    func position(after t: Double) -> CGFloat {
        var copy = self
        var left = t
        while left > 0 {
            let dt = min(left, 1.0 / 240)
            if copy.step(dt) { break }
            left -= dt
        }
        return copy.position
    }

    /// Seconds to wait before growing from here to `to`, so that the pill's left end stays behind the icons macOS
    /// starts sliding left now (their right edge goes from `roomFrom` to `to`, counted from the right end).
    func leadBehindSlide(to: CGFloat, roomFrom: CGFloat, duration: Double) -> Double {
        let dt = 1.0 / 120, steps = 96 // 0.8 s
        var trial = self
        trial.retarget(to, duration: duration)
        var path: [CGFloat] = [position] // the grow, frame by frame
        for _ in 0..<steps { _ = trial.step(dt); path.append(trial.position) }
        for wait in 0..<48 { // up to 0.4 s
            let clear = (0...steps).allSatisfy { i in
                let icons = roomFrom + (to - roomFrom) * CGFloat(MenuBarSlide.progress(Double(i) * dt - 1.0 / 60)) // a frame late, to be safe
                let pill = i < wait ? position : path[i - wait]
                return pill <= position + 0.5 || pill <= icons + Self.slack
            }
            if clear { return Double(wait) * dt }
        }
        return 0.4
    }

    /// Whether the room (from `room` down to `to`) can go back now: the icons macOS then slides back never reach
    /// the folding pill.
    func canRelease(room: CGFloat, to: CGFloat) -> Bool {
        var t = 0.0
        while t < 0.8 {
            let icons = room - (room - to) * CGFloat(MenuBarSlide.progress(t + 1.0 / 60)) // a frame early, to be safe
            if position(after: t) > icons + Self.slack { return false }
            t += 1.0 / 120
        }
        return true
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

    init(position: CGFloat, velocity: CGFloat = 0) {
        self.position = position
        self.velocity = velocity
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

/// A click-through window over the menu bar that draws the pill during a flash, pinned by its right end to the
/// status item's icon. Clicks go through to the status item underneath, which holds the same room.
final class PillOverlay: NSPanel {
    private(set) var rightEdge: CGFloat = 0
    private let model: PillModel

    init(model: PillModel, appearance: NSAppearance) {
        self.model = model
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        isReleasedWhenClosed = false
        level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.statusWindow)) + 1)
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        self.appearance = appearance // the menu bar's light or dark, so the text matches the other items
        let host = NSHostingView(rootView: PillView(model: model, overhang: PillView.overhang))
        host.sizingOptions = []
        contentView = host
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    func place(rightEdge: CGFloat, y: CGFloat, width: CGFloat, height: CGFloat) {
        self.rightEdge = rightEdge
        setFrame(NSRect(x: rightEdge - width, y: y, width: width, height: height), display: true)
    }

    func setPill(width: CGFloat) { model.width = width }
}
