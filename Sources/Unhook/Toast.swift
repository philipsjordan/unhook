import AppKit
import SwiftUI
import UnhookCore

/// The toast designs to pick from in Settings (Notify › Toast). Still an experiment: the point is to compare them.
enum ToastStyle: String, CaseIterable, Identifiable {
    case standard, classic, strip, selectDelete, counter, unhook, drop
    var id: String { rawValue }
    var label: String {
        switch self {
        case .standard: "Default"
        case .classic: "Classic"
        case .strip: "Strip"
        case .selectDelete: "Select & delete"
        case .counter: "Counter"
        case .unhook: "Unhook"
        case .drop: "Drop"
        }
    }
}

/// Playground controls: slow motion and keep-on-screen. Normal running leaves them at 1 and false.
enum ToastTiming {
    /// 1 = normal speed, 4 = quarter speed.
    static var slow: Double = 1
    /// Never fade on its own.
    static var keep = false
}

extension Animation {
    /// Slowed down with the playground's slow motion.
    var toast: Animation { speed(1 / ToastTiming.slow) }
}

func toastSleep(_ seconds: Double) async {
    try? await Task.sleep(for: .seconds(seconds * ToastTiming.slow))
}

/// Sizes shared by every toast.
enum ToastMetrics {
    static let height: CGFloat = 40
    static let compactHeight: CGFloat = 36
    static let font: CGFloat = 14
    static let linkFont: CGFloat = 13.5
}

/// What a toast says.
struct ToastContent {
    enum Kind { case cleaned, restored }
    var kind: Kind
    var host: String
    var removed = 0
    var original = ""
    var cleaned = ""

    var summary: String { "\(host) · \(removed) removed" }

    static func cleaned(_ r: CleanResult, original: String) -> ToastContent {
        ToastContent(kind: .cleaned, host: r.displayHost ?? "Link", removed: r.removed, original: original, cleaned: r.url)
    }

    static func restored(host: String?) -> ToastContent {
        ToastContent(kind: .restored, host: host ?? "Link")
    }

    /// For previews and `--toast-demo`: a real clean of a typical shared link.
    static var demo: ToastContent {
        let link = "https://www.youtube.com/watch?si=Xy12AbCdEfGh&v=dQw4w9WgXcQ&feature=share&utm_source=chatgpt.com"
        guard let r = URLCleaner.bundled.clean(link) else { return ToastContent(kind: .cleaned, host: "youtube.com") }
        return .cleaned(r, original: link)
    }
}

/// Shows one toast at a time; a new one replaces the one showing. Fades on its own (Restore is also in the menu),
/// stays while the pointer is on it, and never takes focus: the panel can't become key, clicks still reach Restore.
@MainActor
final class Toast {
    private var panel: NSPanel?
    private var hide: DispatchWorkItem?
    private var model = ToastModel()
    private var style = ToastStyle.classic
    private static let margin: CGFloat = 14

    func show(_ content: ToastContent, style: ToastStyle, onRestore: @escaping () -> Void) {
        hide?.cancel()
        panel?.orderOut(nil)

        let model = ToastModel()
        self.model = model
        self.style = style
        // Restore puts the link back; the toast then either turns into "restored" in place (the chosen style, see
        // restoreInPlace) or is replaced by a "restored" toast. Dismissing here would hit that new toast.
        model.onRestore = { onRestore() }
        // measure with every part of the toast showing (the strip shrinks as it folds), at its own size
        let probe = ToastModel()
        probe.measuring = true
        let ideal = NSHostingView(rootView: ToastRoot(content: content, style: style, model: probe, fill: false)).fittingSize
        let host = ToastHostingView(rootView: ToastRoot(content: content, style: style, model: model))
        host.sizingOptions = []

        let m = Self.margin
        let size = NSSize(width: ceil(ideal.width) + 2 * m, height: ceil(ideal.height) + (style == .drop ? m : 2 * m))
        let panel = makePanel()
        panel.contentView = host
        panel.setFrame(frame(for: style, size: size), display: false)
        self.panel = panel

        if style == .drop {
            panel.alphaValue = 1 // it slides out from under the menu bar instead of fading
        } else {
            panel.alphaValue = 0
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.16 * ToastTiming.slow
                panel.animator().alphaValue = 1
            }
        }
        panel.orderFrontRegardless()
        withAnimation(style.inAnimation.toast) { model.shown = true }
        if !ToastTiming.keep { schedule(after: style.duration * ToastTiming.slow) }
    }

    /// Turns the toast that's up into its "restored" state, if it's the chosen style and still showing, and gives it
    /// a moment longer before it leaves. False if there's nothing to turn, so the caller shows a "restored" toast.
    func restoreInPlace() -> Bool {
        guard panel != nil, style == .standard, model.visible, !model.restored else { return false }
        hide?.cancel()
        withAnimation(.spring(duration: 0.42, bounce: 0).toast) { model.restored = true }
        if !ToastTiming.keep { schedule(after: 1.6 * ToastTiming.slow) }
        return true
    }

    /// Plays the way out now (the playground's Dismiss).
    func dismissNow() { dismiss(force: true) }

    private func schedule(after t: TimeInterval) {
        let w = DispatchWorkItem { [weak self] in self?.dismiss(force: false) }
        hide = w
        DispatchQueue.main.asyncAfter(deadline: .now() + t, execute: w)
    }

    private func dismiss(force: Bool) {
        if !force, model.hovering { schedule(after: 0.6); return }
        hide?.cancel()
        guard let panel else { return }
        let style = self.style
        withAnimation(style.outAnimation.toast) { model.leaving = true }
        let duration = (style == .drop ? 0.34 : 0.22) * ToastTiming.slow
        if style != .drop {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = duration
                panel.animator().alphaValue = 0
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + duration + 0.05) { [weak self] in
            panel.orderOut(nil)
            if self?.panel === panel { self?.panel = nil }
        }
    }

    private func frame(for style: ToastStyle, size: NSSize) -> NSRect {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main ?? NSScreen.screens[0]
        let vf = screen.visibleFrame
        let m = Self.margin
        var r: NSRect
        switch style {
        case .counter: // next to the pointer, where you just copied
            r = NSRect(x: mouse.x + 12 - m, y: mouse.y - 14 - size.height + m, width: size.width, height: size.height)
        case .drop: // hangs from the menu bar (or the notch) at the top centre
            r = NSRect(x: screen.frame.midX - size.width / 2, y: vf.maxY - size.height, width: size.width, height: size.height)
        default:
            r = NSRect(x: vf.midX - size.width / 2, y: vf.minY + 80 - m, width: size.width, height: size.height)
        }
        r.origin.x = min(max(r.minX, vf.minX), vf.maxX - r.width)
        r.origin.y = min(max(r.minY, vf.minY), vf.maxY - r.height)
        return r
    }

    private func makePanel() -> NSPanel {
        let p = ToastPanel(contentRect: NSRect(x: 0, y: 0, width: 200, height: 40),
                           styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false // the window shadow draws a hard edge around the capsule
        p.level = .popUpMenu
        p.becomesKeyOnlyIfNeeded = true
        p.isReleasedWhenClosed = false
        p.hidesOnDeactivate = false
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        return p
    }
}

extension ToastStyle {
    /// How long it stays before fading (at normal speed).
    var duration: TimeInterval {
        switch self {
        case .standard: 2.7 // Classic plus 1 s: long enough to read it and reach Restore
        case .strip, .selectDelete: 2.1 // it needs a beat to show what goes before folding it away
        case .unhook, .drop: 1.9
        default: 1.7
        }
    }
    var inAnimation: Animation {
        switch self {
        case .drop: .spring(duration: 0.45, bounce: 0.2)
        case .counter: .spring(duration: 0.3, bounce: 0.3)
        default: .spring(duration: 0.3, bounce: 0.25)
        }
    }
    var outAnimation: Animation { self == .drop ? .easeIn(duration: 0.3) : .easeIn(duration: 0.2) }
}

/// Never becomes key or main, so the app you're in keeps focus.
final class ToastPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// Takes the first click, so Restore works without activating Unhook first.
final class ToastHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

@MainActor
final class ToastModel: ObservableObject {
    @Published var shown = false
    @Published var leaving = false
    /// Every part showing, to size the panel.
    @Published var measuring = false
    /// Restore was pressed: the chosen toast turns into its "restored" state instead of being replaced.
    @Published var restored = false
    var hovering = false
    var onRestore: () -> Void = {}

    var visible: Bool { shown && !leaving }
}

// MARK: - Views

struct ToastRoot: View {
    let content: ToastContent
    let style: ToastStyle
    @ObservedObject var model: ToastModel
    /// Fill the panel (false only to measure the toast itself).
    var fill = true

    var body: some View {
        Group {
            switch style {
            case .drop: DropToast(c: content, model: model)
            case _ where content.kind == .restored: ClassicToast(c: content, model: model)
            case .standard: StandardToast(c: content, model: model)
            case .classic: ClassicToast(c: content, model: model)
            case .strip: StripToast(c: content, model: model)
            case .selectDelete: SelectDeleteToast(c: content, model: model)
            case .counter: CounterToast(c: content, model: model)
            case .unhook: UnhookToast(c: content, model: model)
            }
        }
        .onHover { model.hovering = $0 }
        .font(.system(size: ToastMetrics.font, weight: .medium))
        .environment(\.colorScheme, .dark)
        .frame(maxWidth: fill ? .infinity : nil, maxHeight: fill ? .infinity : nil,
               alignment: style == .drop ? .top : .center)
    }
}

/// The chosen design: Classic's look and motion, the link icon turning into a check (from Strip), then the domain,
/// the count rolling up to the number removed, and Restore (laid out like Unhook). 4pt taller than the others.
struct StandardToast: View {
    let c: ToastContent
    @ObservedObject var model: ToastModel
    @State private var checked = false
    @State private var count = 1

    var body: some View {
        // Restore undoes it in place, in one beat (ToastModel.restored, animated by Toast.restoreInPlace): the check
        // turns into the undo arrow, "3 removed" rolls over to "restored", and Restore fades as the capsule closes up
        let restored = model.restored
        HStack(spacing: 8) {
            Image(systemName: restored ? "arrow.uturn.backward" : checked ? "checkmark" : "link")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(checked || restored ? AnyShapeStyle(.green) : AnyShapeStyle(.white.opacity(0.6)))
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 16)
            Text(c.host).foregroundStyle(.white)
            ZStack(alignment: .leading) {
                if restored {
                    Text("restored").transition(.push(from: .bottom))
                } else {
                    Text("\(model.measuring ? c.removed : count) removed")
                        .monospacedDigit()
                        .contentTransition(.numericText())
                        .transition(.push(from: .bottom))
                }
            }
            .foregroundStyle(.white.opacity(0.55))
            .clipped()
            if !restored {
                RestoreButton(model: model, height: 28)
                    .padding(.leading, 2)
                    .transition(.opacity.combined(with: .scale(scale: 0.9, anchor: .leading)))
            }
        }
        .lineLimit(1)
        .padding(.leading, 16)
        .padding(.trailing, restored ? 16 : 7)
        .frame(height: ToastMetrics.height + 4)
        .glassCapsule()
        .fixedSize()
        .scaleEffect(model.visible ? 1 : 0.88)
        .task {
            // count 1 → N while the icon turns into the check, landing together (~0.65 s in); at most 0.45 s of
            // counting however many there are
            Task { @MainActor in
                await toastSleep(0.4)
                withAnimation(.snappy(duration: 0.25).toast) { checked = true }
            }
            if c.removed > 1 {
                let step = min(0.13, 0.45 / Double(c.removed - 1))
                await toastSleep(0.65 - step * Double(c.removed - 1))
                while count < c.removed {
                    withAnimation(.snappy(duration: 0.2).toast) { count += 1 }
                    await toastSleep(step)
                }
            }
        }
    }
}

/// 1. The baseline: icon, what happened, where, and Restore.
struct ClassicToast: View {
    let c: ToastContent
    @ObservedObject var model: ToastModel

    var body: some View {
        let cleaned = c.kind == .cleaned
        HStack(spacing: 8) {
            Image(systemName: cleaned ? "checkmark" : "arrow.uturn.backward")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.green)
            Text(cleaned ? "Link cleaned" : "Original restored").foregroundStyle(.white.opacity(0.92))
            Text("·").foregroundStyle(.white.opacity(0.35))
            Text(cleaned ? c.summary : c.host).foregroundStyle(.white.opacity(0.55)).lineLimit(1)
            if cleaned { RestoreButton(model: model).padding(.leading, 2) }
        }
        .padding(.leading, 16)
        .padding(.trailing, cleaned ? 7 : 16)
        .frame(height: ToastMetrics.height)
        .glassCapsule()
        .fixedSize()
        .scaleEffect(model.visible ? 1 : 0.88)
    }
}

/// 2. The link itself, with the tracking parts marked and then folded away until the clean link is left.
struct StripToast: View {
    let c: ToastContent
    @ObservedObject var model: ToastModel
    @State private var folded = false

    var body: some View {
        let segments = StripSegment.make(original: c.original, cleaned: c.cleaned)
        HStack(spacing: 8) {
            Image(systemName: folded ? "checkmark" : "link")
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundStyle(folded ? AnyShapeStyle(.green) : AnyShapeStyle(.white.opacity(0.6)))
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 16)
            HStack(spacing: 0) {
                ForEach(Array(segments.enumerated()), id: \.offset) { _, s in
                    FoldingText(segment: s, folded: folded, measuring: model.measuring)
                }
            }
            .font(.system(size: ToastMetrics.linkFont, weight: .regular))
            RestoreButton(model: model)
        }
        .padding(.leading, 14)
        .padding(.trailing, 7)
        .frame(height: ToastMetrics.height)
        .glassCapsule()
        .fixedSize()
        .scaleEffect(model.visible ? 1 : 0.92)
        .task {
            await toastSleep(0.65)
            withAnimation(.spring(duration: 0.55, bounce: 0.08).toast) { folded = true }
        }
    }
}

struct FoldingText: View {
    let segment: StripSegment
    let folded: Bool
    let measuring: Bool

    var body: some View {
        let shown = measuring || isShown
        Text(segment.text)
            .foregroundStyle(segment.role == .removed ? Color(red: 1, green: 0.5, blue: 0.42) : .white.opacity(0.9))
            .fixedSize()
            .frame(width: shown ? nil : 0, alignment: .leading)
            .clipped()
            .opacity(shown ? 1 : 0)
    }

    private var isShown: Bool {
        switch segment.role {
        case .kept: true
        case .removed: !folded
        case .added: folded
        }
    }
}

/// A piece of the link as the strip shows it: kept, removed (folds away) or added (unfolds; for unwrapped redirects).
struct StripSegment {
    enum Role { case kept, removed, added }
    var text: String
    var role: Role

    static func make(original: String, cleaned: String) -> [StripSegment] {
        let o = parts(original), n = parts(cleaned)
        guard short(o.base) == short(n.base) else {
            // a redirect unwrapped or a path rewritten: the whole link swaps
            return [StripSegment(text: trim(short(original), 44), role: .removed),
                    StripSegment(text: trim(short(cleaned), 44), role: .added)]
        }
        var out = [StripSegment(text: trim(short(o.base), 34), role: .kept)]
        let pairs = o.query?.split(separator: "&", omittingEmptySubsequences: false).map(String.init) ?? []
        let keep = Set(n.query?.split(separator: "&").map(String.init) ?? [])
        let anyKept = pairs.contains(where: keep.contains)
        var keptBefore = false
        for (i, pair) in pairs.enumerated() {
            let kept = keep.contains(pair)
            // "?" stays if anything stays; an "&" only between two kept pairs
            let separatorKept = i == 0 ? anyKept : kept && keptBefore
            out.append(StripSegment(text: i == 0 ? "?" : "&", role: separatorKept ? .kept : .removed))
            out.append(StripSegment(text: trim(pair, kept ? 26 : 18), role: kept ? .kept : .removed))
            keptBefore = keptBefore || kept
        }
        if let f = o.fragment {
            out.append(StripSegment(text: trim(f, 16), role: n.fragment == f ? .kept : .removed))
        }
        return out
    }

    private static func parts(_ s: String) -> (base: String, query: String?, fragment: String?) {
        var rest = Substring(s)
        var fragment: String?
        if let i = rest.firstIndex(of: "#") { fragment = String(rest[i...]); rest = rest[..<i] }
        var query: String?
        if let i = rest.firstIndex(of: "?") { query = String(rest[rest.index(after: i)...]); rest = rest[..<i] }
        return (String(rest), query, fragment)
    }

    private static func short(_ s: String) -> String {
        var t = s
        for p in ["https://", "http://"] where t.hasPrefix(p) { t.removeFirst(p.count) }
        if t.hasPrefix("www.") { t.removeFirst(4) }
        return t
    }

    private static func trim(_ s: String, _ n: Int) -> String {
        s.count > n ? String(s.prefix(n - 1)) + "…" : s
    }
}

/// 3. The tracking parts get selected, like text, then deleted, and the link closes up.
struct SelectDeleteToast: View {
    let c: ToastContent
    @ObservedObject var model: ToastModel
    @State private var selected = false
    @State private var deleted = false

    var body: some View {
        let segments = StripSegment.make(original: c.original, cleaned: c.cleaned)
        HStack(spacing: 8) {
            Image(systemName: deleted ? "checkmark" : "link")
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundStyle(deleted ? AnyShapeStyle(.green) : AnyShapeStyle(.white.opacity(0.6)))
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 16)
            HStack(spacing: 0) {
                ForEach(Array(segments.enumerated()), id: \.offset) { _, s in
                    SelectableText(segment: s, selected: selected, deleted: deleted, measuring: model.measuring)
                }
            }
            .font(.system(size: ToastMetrics.linkFont, weight: .regular))
            RestoreButton(model: model)
        }
        .padding(.leading, 14)
        .padding(.trailing, 7)
        .frame(height: ToastMetrics.height)
        .glassCapsule()
        .fixedSize()
        .scaleEffect(model.visible ? 1 : 0.92)
        .task {
            await toastSleep(0.5)
            withAnimation(.easeOut(duration: 0.1).toast) { selected = true }
            await toastSleep(0.55)
            withAnimation(.snappy(duration: 0.2).toast) { deleted = true }
        }
    }
}

struct SelectableText: View {
    let segment: StripSegment
    let selected: Bool
    let deleted: Bool
    let measuring: Bool

    var body: some View {
        let isRemoved = segment.role == .removed
        let shown = measuring || (segment.role == .kept) || (segment.role == .removed ? !deleted : deleted)
        Text(segment.text)
            .foregroundStyle(.white.opacity(0.9))
            .fixedSize()
            .padding(.vertical, 1)
            .background(Color(nsColor: .selectedTextBackgroundColor).opacity(isRemoved && selected ? 1 : 0))
            .frame(width: shown ? nil : 0, alignment: .leading)
            .clipped()
            .opacity(shown ? 1 : 0)
    }
}

/// 4. Small, next to the pointer: the tracker count ticks down to a check.
struct CounterToast: View {
    let c: ToastContent
    @ObservedObject var model: ToastModel
    @State private var left: Int

    init(c: ToastContent, model: ToastModel) {
        self.c = c
        self.model = model
        _left = State(initialValue: c.removed)
    }

    var body: some View {
        let done = left == 0
        HStack(spacing: 7) {
            Image(systemName: done ? "checkmark.circle.fill" : "minus.circle.fill")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(done ? .green : Color(red: 1, green: 0.55, blue: 0.35))
                .contentTransition(.symbolEffect(.replace))
            Text(done ? "Clean" : "\(left) tracker\(left == 1 ? "" : "s")")
                .monospacedDigit()
                .contentTransition(.numericText(countsDown: true))
                .foregroundStyle(.white.opacity(0.92))
                .frame(minWidth: 72, alignment: .leading)
            RestoreButton(model: model)
        }
        .padding(.leading, 9)
        .padding(.trailing, 5)
        .frame(height: ToastMetrics.compactHeight)
        .glassCapsule()
        .fixedSize()
        .scaleEffect(model.visible ? 1 : 0.6, anchor: .topLeading)
        .task {
            await toastSleep(0.38)
            let step = min(0.16, 0.6 / Double(max(c.removed, 1)))
            while left > 0 {
                withAnimation(.snappy(duration: 0.22).toast) { left -= 1 }
                await toastSleep(step)
            }
        }
    }
}

/// 5. The hook comes off the link. The marks are placeholders until an icon concept is picked.
struct UnhookToast: View {
    let c: ToastContent
    @ObservedObject var model: ToastModel
    @State private var wiggle = false
    @State private var off = false

    var body: some View {
        HStack(spacing: 9) {
            ZStack(alignment: .topLeading) {
                Image(systemName: "link")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(off ? AnyShapeStyle(.green) : AnyShapeStyle(.white.opacity(0.9)))
                    .frame(width: 18, height: 18)
                HookShape()
                    .stroke(Color(red: 1, green: 0.55, blue: 0.35),
                            style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
                    .frame(width: 7, height: 11)
                    .rotationEffect(.degrees(off ? 70 : wiggle ? -18 : 0), anchor: .top)
                    .offset(x: off ? 18 : 13, y: off ? 22 : 9)
                    .opacity(off ? 0 : 1)
            }
            .frame(width: 22, height: 18, alignment: .topLeading)
            Text(c.host).foregroundStyle(.white.opacity(0.92))
            Text("\(c.removed) removed").foregroundStyle(.white.opacity(0.55))
            RestoreButton(model: model)
        }
        .padding(.leading, 14)
        .padding(.trailing, 7)
        .frame(height: ToastMetrics.height)
        .glassCapsule()
        .fixedSize()
        .scaleEffect(model.visible ? 1 : 0.88)
        .task {
            await toastSleep(0.42)
            withAnimation(.easeInOut(duration: 0.14).repeatCount(2, autoreverses: true).toast) { wiggle = true }
            await toastSleep(0.3)
            withAnimation(.easeIn(duration: 0.45).toast) { off = true }
        }
    }
}

/// A fish hook: eye at the top right, shank down, bend, point up on the left.
struct HookShape: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        let eye = r.width * 0.26
        let shank = r.maxX - eye
        p.addEllipse(in: CGRect(x: shank - eye, y: r.minY, width: 2 * eye, height: 2 * eye))
        let tip = r.minX + r.width * 0.08
        let bend = (shank - tip) / 2
        let bottom = r.maxY - bend
        p.move(to: CGPoint(x: shank, y: r.minY + 2 * eye))
        p.addLine(to: CGPoint(x: shank, y: bottom))
        p.addCurve(to: CGPoint(x: tip, y: bottom),
                   control1: CGPoint(x: shank, y: bottom + bend * 1.33),
                   control2: CGPoint(x: tip, y: bottom + bend * 1.33))
        p.addLine(to: CGPoint(x: tip, y: bottom - r.height * 0.22))
        return p
    }
}

/// 6. A black capsule that drops from under the menu bar (or the notch) at the top centre, then rises back.
struct DropToast: View {
    let c: ToastContent
    @ObservedObject var model: ToastModel

    var body: some View {
        let cleaned = c.kind == .cleaned
        HStack(spacing: 8) {
            Image(systemName: cleaned ? "checkmark" : "arrow.uturn.backward")
                .font(.system(size: 13.5, weight: .bold))
                .foregroundStyle(.green)
            Text(cleaned ? c.host : "Original restored").foregroundStyle(.white)
            if cleaned {
                Text("\(c.removed) removed").foregroundStyle(.white.opacity(0.5))
                RestoreButton(model: model)
            }
        }
        .padding(.leading, 16)
        .padding(.trailing, cleaned ? 6 : 16)
        .frame(height: ToastMetrics.compactHeight)
        .background(Capsule().fill(.black))
        .overlay(Capsule().strokeBorder(.white.opacity(0.1), lineWidth: 0.5))
        .fixedSize()
        .padding(.top, 6)
        .offset(y: model.visible ? 0 : -60)
    }
}

struct RestoreButton: View {
    let model: ToastModel
    /// 25 in a 40pt toast; type and padding scale with it.
    var height: CGFloat = 25

    var body: some View {
        let k = height / 25
        Button { model.onRestore() } label: {
            Text("Restore")
                .font(.system(size: 12.5 * k, weight: .semibold))
                .foregroundStyle(.white.opacity(0.9))
                .padding(.horizontal, 10 * k)
                .frame(height: height)
                .background(Capsule().fill(.white.opacity(0.14)))
                .contentShape(Capsule())
        }
        .buttonStyle(PressStyle())
        .help("Put the original link back on the clipboard")
    }
}

/// Plain, with a small press: the button dips while held.
struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .brightness(configuration.isPressed ? 0.06 : 0)
            .animation(.snappy(duration: 0.12), value: configuration.isPressed)
    }
}

extension View {
    func glassCapsule() -> some View {
        background {
            ZStack {
                NativeGlass(cornerRadius: ToastMetrics.height / 2)
                Color.black.opacity(0.45)
            }
        }
        .clipShape(Capsule())
        .overlay(Capsule().strokeBorder(.white.opacity(0.12), lineWidth: 0.5))
    }
}

/// Liquid glass on macOS 26+, a HUD blur before that.
struct NativeGlass: NSViewRepresentable {
    var cornerRadius: CGFloat

    func makeNSView(context: Context) -> NSView {
        if #available(macOS 26.0, *) {
            let g = NSGlassEffectView()
            g.cornerRadius = cornerRadius
            return g
        }
        let v = NSVisualEffectView()
        v.material = .hudWindow
        v.state = .active
        v.wantsLayer = true
        v.layer?.cornerRadius = cornerRadius
        v.layer?.masksToBounds = true
        return v
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        if #available(macOS 26.0, *), let g = nsView as? NSGlassEffectView { g.cornerRadius = cornerRadius }
    }
}
