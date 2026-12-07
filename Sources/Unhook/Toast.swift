import AppKit
import SwiftUI

/// A small glass capsule at the bottom centre of the screen with the pointer. Never takes focus or clicks.
/// A new toast replaces the one showing.
@MainActor
final class Toast {
    private var panel: NSPanel?
    private var hide: DispatchWorkItem?
    private let model = ToastModel()

    func show(symbol: String, text: String, detail: String? = nil, duration: TimeInterval = 1.6) {
        let panel = self.panel ?? make()
        self.panel = panel
        let host = panel.contentView as? NSHostingView<ToastView>
        host?.rootView = ToastView(symbol: symbol, text: text, detail: detail, model: model)
        host?.layoutSubtreeIfNeeded()
        let size = host?.fittingSize ?? NSSize(width: 220, height: 40)
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main ?? NSScreen.screens[0]
        let vf = screen.visibleFrame
        panel.setFrame(NSRect(x: vf.midX - size.width / 2, y: vf.minY + 80, width: size.width, height: size.height),
                       display: true)
        hide?.cancel()
        if !panel.isVisible || panel.alphaValue < 1 {
            model.shown = false
            panel.alphaValue = 0
            panel.orderFrontRegardless()
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.18
                panel.animator().alphaValue = 1
            }
            withAnimation(.spring(duration: 0.3, bounce: 0.25)) { model.shown = true }
        }
        let w = DispatchWorkItem { [weak self] in self?.dismiss() }
        hide = w
        DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: w)
    }

    private func dismiss() {
        guard let panel else { return }
        withAnimation(.easeIn(duration: 0.2)) { model.shown = false }
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.2
            panel.animator().alphaValue = 0
        }, completionHandler: {
            MainActor.assumeIsolated { if panel.alphaValue == 0 { panel.orderOut(nil) } }
        })
    }

    private func make() -> NSPanel {
        let p = ToastPanel(contentRect: NSRect(x: 0, y: 0, width: 220, height: 40),
                           styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false // the window shadow draws a hard edge around the capsule
        p.level = .popUpMenu
        p.ignoresMouseEvents = true
        p.isReleasedWhenClosed = false
        p.hidesOnDeactivate = false
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        let host = NSHostingView(rootView: ToastView(symbol: "checkmark", text: "", detail: nil, model: model))
        host.sizingOptions = [.intrinsicContentSize]
        p.contentView = host
        return p
    }
}

/// Never becomes key or main.
final class ToastPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class ToastModel: ObservableObject {
    @Published var shown = false
}

struct ToastView: View {
    let symbol: String
    let text: String
    let detail: String?
    @ObservedObject var model: ToastModel

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.green)
            Text(text)
                .foregroundStyle(.white.opacity(0.92))
            if let d = detail {
                Text("·").foregroundStyle(.white.opacity(0.35))
                Text(d).foregroundStyle(.white.opacity(0.55)).lineLimit(1)
            }
        }
        .font(.system(size: 13, weight: .medium))
        .padding(.horizontal, 14)
        .frame(height: 36)
        .frame(maxWidth: 420)
        .background {
            ZStack {
                NativeGlass(cornerRadius: 18)
                Color.black.opacity(0.45)
            }
        }
        .clipShape(Capsule())
        .overlay(Capsule().strokeBorder(.white.opacity(0.12), lineWidth: 0.5))
        .fixedSize()
        .scaleEffect(model.shown ? 1 : 0.88)
        .environment(\.colorScheme, .dark)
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
