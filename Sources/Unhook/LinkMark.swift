import SwiftUI

/// Unhook's link, the menu bar icon: the same link as the app icon, from the Figma `Icon/link` frame (a 24 pt grid,
/// three rounded strokes). Stroke it; `LinkMark.icon` does, at the menu bar's 16 pt with a 1.5 pt line.
struct LinkMark: Shape {
    func path(in rect: CGRect) -> Path {
        let s = min(rect.width, rect.height) / 24
        let o = CGPoint(x: rect.midX - 12 * s, y: rect.midY - 12 * s)
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: o.x + x * s, y: o.y + y * s) }
        var path = Path()
        // top
        path.move(to: p(17.8336, 13.591))
        path.addLine(to: p(18.7175, 12.7071))
        path.addCurve(to: p(20.2463, 8.9974), control1: p(19.6982, 11.7217), control2: p(20.248, 10.3876))
        path.addCurve(to: p(18.7086, 5.29136), control1: p(20.2447, 7.60719), control2: p(19.6917, 6.27439))
        path.addCurve(to: p(15.0026, 3.75368), control1: p(17.7256, 4.30833), control2: p(16.3928, 3.75534))
        path.addCurve(to: p(11.2929, 5.2825), control1: p(13.6124, 3.75201), control2: p(12.2783, 4.30182))
        path.addLine(to: p(10.409, 6.1664))
        // bottom
        path.move(to: p(6.1664, 10.409))
        path.addLine(to: p(5.2825, 11.2929))
        path.addCurve(to: p(3.75368, 15.0026), control1: p(4.30182, 12.2783), control2: p(3.75201, 13.6124))
        path.addCurve(to: p(5.29136, 18.7086), control1: p(3.75534, 16.3928), control2: p(4.30833, 17.7256))
        path.addCurve(to: p(8.9974, 20.2463), control1: p(6.27439, 19.6917), control2: p(7.60719, 20.2447))
        path.addCurve(to: p(12.7071, 18.7175), control1: p(10.3876, 20.248), control2: p(11.7217, 19.6982))
        path.addLine(to: p(13.591, 17.8336))
        // bar
        path.move(to: p(9.5251, 14.4749))
        path.addLine(to: p(14.4749, 9.5251))
        return path
    }

    /// 16 × 16 pt, 1.5 pt line, in the current foreground style.
    static var icon: some View {
        LinkMark()
            .stroke(style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
            .frame(width: 16, height: 16)
    }
}

/// The link, or an SF Symbol in its place (the check after a clean, the undo arrow after Restore). Link and symbol
/// swap with a quick scale and fade; one symbol to another uses the symbol's own replace effect. Size the symbol with
/// `.font`, colour both with `.foregroundStyle`.
struct LinkOrSymbol: View {
    let symbol: String?

    var body: some View {
        ZStack {
            if let symbol {
                Image(systemName: symbol)
                    .contentTransition(.symbolEffect(.replace))
                    .transition(Self.swap)
            } else {
                LinkMark.icon
                    .transition(Self.swap)
            }
        }
    }

    private static let swap = AnyTransition.scale(scale: 0.4).combined(with: .opacity)
}
