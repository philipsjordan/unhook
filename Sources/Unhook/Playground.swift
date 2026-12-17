// The toast playground: only in builds with the PLAYGROUND flag (./build.sh does, release builds don't).
#if PLAYGROUND
import AppKit
import SwiftUI
import UnhookCore

/// A window for trying the toast designs: fire each one for real with different links, slow it down, keep it on
/// screen. Hidden from the normal menu (hold ⌥ in the menu, or launch with `--playground`) and only built when opened.
@MainActor
final class PlaygroundWindowController: NSObject, NSWindowDelegate {
    private var window: NSWindow?
    private let feedback: Feedback

    init(feedback: Feedback) {
        self.feedback = feedback
    }

    func show() {
        if window == nil {
            let host = NSHostingController(rootView: PlaygroundView(feedback: feedback))
            let w = NSWindow(contentViewController: host)
            w.title = "Toast Playground"
            w.styleMask = [.titled, .closable, .miniaturizable]
            w.isReleasedWhenClosed = false
            w.delegate = self
            w.setFrameAutosaveName("ToastPlayground")
            if !w.setFrameUsingName("ToastPlayground") { w.center() }
            window = w
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        // back to normal toasts once you're done
        ToastTiming.slow = 1
        ToastTiming.keep = false
        feedback.dismissToast()
        window = nil
    }
}

enum PlaygroundSample: String, CaseIterable, Identifiable {
    case youtube, instagram, amazon, safelinks, figma
    var id: String { rawValue }
    var label: String {
        switch self {
        case .youtube: "YouTube (si)"
        case .instagram: "Instagram (igsh)"
        case .amazon: "Amazon (long)"
        case .safelinks: "Outlook SafeLink"
        case .figma: "Figma (t)"
        }
    }
    var url: String {
        switch self {
        case .youtube: "https://www.youtube.com/watch?si=Xy12AbCdEfGh&v=dQw4w9WgXcQ&feature=share&utm_source=chatgpt.com"
        case .instagram: "https://www.instagram.com/reel/C9abcDEFghi/?igsh=MWQ1ZGUxMzBkMA==&utm_source=ig_web_copy_link"
        case .amazon: "https://www.amazon.nl/Some-Product-Name/dp/B0ABCDEF12/ref=sr_1_3?crid=2X&keywords=mug&qid=1730&sr=8-3"
        case .safelinks: "https://eur02.safelinks.protection.outlook.com/?url=https%3A%2F%2Fwww.example.com%2Fwork%3Futm_campaign%3Dnews%26id%3D7&data=05%7C01&reserved=0"
        case .figma: "https://www.figma.com/design/AbC123xyz/Acme-App?node-id=12-345&t=Xy9kLmNoP-1"
        }
    }
}

struct PlaygroundView: View {
    let feedback: Feedback
    @State private var sample = PlaygroundSample.youtube
    @State private var custom = ""
    @State private var restored = false
    @State private var slow = false
    @State private var keep = false
    @State private var playAll: Task<Void, Never>?
    @State private var curve = PillTiming.curve
    @State private var foldCurve = PillTiming.foldCurve
    @State private var openTime = PillTiming.open
    @State private var closeTime = PillTiming.close

    private var link: String {
        let c = custom.trimmingCharacters(in: .whitespacesAndNewlines)
        return c.isEmpty ? sample.url : c
    }
    private var result: CleanResult? { URLCleaner.bundled.cleanClipboardText(link) }

    private var content: ToastContent {
        if restored { return .restored(host: result?.displayHost ?? "example.com") }
        if let result { return .cleaned(result, original: link) }
        return ToastContent(kind: .cleaned, host: "Nothing to clean", removed: 0, original: link, cleaned: link)
    }

    var body: some View {
        Form {
            Section("Link") {
                Picker("Sample", selection: $sample) {
                    ForEach(PlaygroundSample.allCases) { Text($0.label).tag($0) }
                }
                .disabled(!custom.trimmingCharacters(in: .whitespaces).isEmpty)
                TextField("Your own link", text: $custom, prompt: Text("Paste a link to use it instead"))
                LabeledContent("Becomes") {
                    Text(result?.url ?? "Left alone: nothing to clean")
                        .font(.system(size: 11.5, design: .monospaced))
                        .foregroundStyle(result == nil ? .secondary : .primary)
                        .textSelection(.enabled)
                        .lineLimit(3)
                        .multilineTextAlignment(.trailing)
                }
                LabeledContent("Removed", value: "\(result?.removed ?? 0)")
            }

            Section("Toast") {
                Picker("Shows", selection: $restored) {
                    Text("Link cleaned").tag(false)
                    Text("Original restored").tag(true)
                }
                .pickerStyle(.segmented)
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                    ForEach(ToastStyle.allCases) { style in
                        Button { play(style) } label: { Text(style.label).frame(maxWidth: .infinity) }
                            .controlSize(.large)
                    }
                }
                HStack {
                    Button(playAll == nil ? "Play All" : "Stop") { togglePlayAll() }
                    Spacer()
                    Button("Dismiss") { feedback.dismissToast() }
                        .help("Play the way out of the toast on screen")
                }
            }

            Section {
                Picker("Grow curve", selection: $curve) {
                    ForEach(PillCurve.allCases) { Text($0.label).tag($0) }
                }
                Picker("Fold curve", selection: $foldCurve) {
                    ForEach(PillCurve.allCases) { Text($0.label).tag($0) }
                }
                LabeledContent("Grow") {
                    Slider(value: $openTime, in: 0.2...1.2, step: 0.05)
                    Text("\(Int(openTime * 1000)) ms").monospacedDigit().frame(width: 60, alignment: .trailing)
                }
                LabeledContent("Fold") {
                    Slider(value: $closeTime, in: 0.15...1.0, step: 0.05)
                    Text("\(Int(closeTime * 1000)) ms").monospacedDigit().frame(width: 60, alignment: .trailing)
                }
                HStack {
                    Button("Flash Menu Bar") {
                        let r = result
                        feedback.flashMenuBar("\(r?.displayHost ?? "Link") · \(r?.removed ?? 0) removed")
                    }
                    Button("Restored") { feedback.flashMenuBar("Original restored", symbol: "arrow.uturn.backward") }
                    Spacer()
                    Button("Reset") {
                        curve = .easeOutQuart; foldCurve = .easeInOutCubic; openTime = 0.55; closeTime = 0.4
                    }
                }
            } header: {
                Text("Menu bar")
            } footer: {
                Text("The pill grows out of the icon. It always waits until it can't catch up with the icons macOS slides out of the way, so a fast curve starts a little later.")
                    .font(.caption).foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            Section {
                Toggle("Slow motion (0.25×)", isOn: $slow)
                Toggle("Keep on screen", isOn: $keep)
            } header: {
                Text("Inspect")
            } footer: {
                Text("Keep on screen holds a toast until you press Dismiss or play another. Both reset when you close this window.")
                    .font(.caption).foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .formStyle(.grouped)
        .frame(width: 460)
        .fixedSize(horizontal: false, vertical: true)
        .onChange(of: slow, initial: true) { _, on in ToastTiming.slow = on ? 4 : 1 }
        .onChange(of: keep, initial: true) { _, on in ToastTiming.keep = on }
        .onChange(of: curve) { _, c in PillTiming.curve = c }
        .onChange(of: foldCurve) { _, c in PillTiming.foldCurve = c }
        .onChange(of: openTime) { _, t in PillTiming.open = t }
        .onChange(of: closeTime) { _, t in PillTiming.close = t }
        .onDisappear { playAll?.cancel() }
    }

    private func play(_ style: ToastStyle) {
        feedback.playToast(content, style: style)
    }

    private func togglePlayAll() {
        if let task = playAll {
            task.cancel()
            playAll = nil
            return
        }
        playAll = Task { @MainActor in
            for style in ToastStyle.allCases {
                play(style)
                // its full run: in, hold, out, and a beat (or a fixed look when it's kept on screen)
                let run = ToastTiming.keep ? 3.0 : style.duration + 0.9
                try? await Task.sleep(for: .seconds(run * ToastTiming.slow))
                if Task.isCancelled { return }
            }
            playAll = nil
        }
    }
}
#endif
