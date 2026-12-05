import SwiftUI

/// The INVARIANT mark: one half of the split parallelogram (viewBox 0 0 32 32, as in landing/assets/vector/mark-cobalt.svg).
struct MarkHalf: Shape {
    var right: Bool

    func path(in rect: CGRect) -> Path {
        let s = min(rect.width, rect.height) / 32
        let points: [(CGFloat, CGFloat)] = right
            ? [(24, 5), (31, 5), (23, 27), (16, 27)]
            : [(16, 5), (9, 5), (1, 27), (8, 27)]
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + points[0].0 * s, y: rect.minY + points[0].1 * s))
        for point in points.dropFirst() { path.addLine(to: CGPoint(x: rect.minX + point.0 * s, y: rect.minY + point.1 * s)) }
        return path
    }
}

/// The mark draws itself, then its halves part: the same moment as the landing's page heroes.
struct AnimatedMark: View {
    var lineWidth: CGFloat = 2
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var drawn: CGFloat = 0
    @State private var parted = false

    var body: some View {
        GeometryReader { proxy in
            let unit = min(proxy.size.width, proxy.size.height) / 32
            ZStack {
                half(right: false).offset(x: parted ? -unit : unit * 1.5)
                half(right: true).offset(x: parted ? unit : -unit * 1.5)
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
        .task {
            guard !reduceMotion else { drawn = 1; parted = true; return }
            withAnimation(.timingCurve(0.22, 1, 0.36, 1, duration: 1.3)) { drawn = 1 }
            try? await Task.sleep(for: .milliseconds(1000))
            withAnimation(.spring(duration: 0.8, bounce: 0.25)) { parted = true }
        }
    }

    private func half(right: Bool) -> some View {
        MarkHalf(right: right)
            .trim(from: 0, to: drawn)
            .stroke(style: StrokeStyle(lineWidth: lineWidth, lineCap: .square, lineJoin: .round))
    }
}

/// Fades and lifts a block in on first appearance, staggered by `order`.
private struct Reveal: ViewModifier {
    var order: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false

    func body(content: Content) -> some View {
        content
            .opacity(shown || reduceMotion ? 1 : 0)
            .offset(y: shown || reduceMotion ? 0 : 12)
            .onAppear {
                withAnimation(reduceMotion ? nil : .smooth(duration: 0.6).delay(Double(min(order, 8)) * 0.06)) {
                    shown = true
                }
            }
    }
}

extension View {
    func reveal(_ order: Int = 0) -> some View { modifier(Reveal(order: order)) }
}

/// A subtle background and press feedback for selectable rows.
struct HoverRow: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(Brand.accent.opacity(configuration.isPressed ? 0.12 : hovering ? 0.06 : 0))
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.995 : 1)
            .animation(reduceMotion ? nil : .snappy(duration: 0.18), value: hovering)
            .animation(reduceMotion ? nil : .snappy(duration: 0.12), value: configuration.isPressed)
            .onHover { hovering = $0 }
    }
}
