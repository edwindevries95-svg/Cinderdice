import SwiftUI

/// A portrait painting as the background of a wide window (start screen F5-112, camp F5-113): the painting stands at
/// full height in the middle, its sides fade into a blurred, darkened copy that fills the window, and it "breathes"
/// with a slow zoom. `decoration` is laid exactly on the painting and zooms with it, so effects can sit on a spot of the
/// picture (e.g. the fire); it gets the size of the painting. Stands still with Reduce Motion.
struct PortraitBackdrop<Decoration: View>: View {
    let image: String
    /// How far the painting zooms in at most (0.03 = 3 %).
    var breath: CGFloat = 0.03
    /// Seconds for one zoom in (and as many back out).
    var period: Double = 24
    @ViewBuilder var decoration: (CGSize) -> Decoration

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var zoomed = false

    var body: some View {
        ZStack {
            Theme.coal

            // The blurred copy, in an overlay so its filled size does not make the screen larger than the window.
            Color.clear
                .overlay {
                    Image(image)
                        .resizable()
                        .scaledToFill()
                        .blur(radius: 28)
                        .brightness(-0.4)
                }
                .clipped()

            Image(image)
                .resizable()
                .scaledToFit()
                .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.18),
                                             .init(color: .black, location: 0.82), .init(color: .clear, location: 1)],
                                     startPoint: .leading, endPoint: .trailing))
                .overlay { GeometryReader { proxy in decoration(proxy.size) } }
                .scaleEffect(zoomed ? 1 + breath : 1)
        }
        .clipped()
        .accessibilityHidden(true)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: period).repeatForever(autoreverses: true)) { zoomed = true }
        }
    }
}

extension PortraitBackdrop where Decoration == EmptyView {
    init(image: String, breath: CGFloat = 0.03, period: Double = 24) {
        self.init(image: image, breath: breath, period: period) { _ in EmptyView() }
    }
}

/// Gothic corner ornaments, after the user's lore card: an L of aged bronze in each corner, a smaller L inside it and
/// a small diamond at the bend.
struct CornerOrnaments: View {
    var body: some View {
        Canvas { context, size in
            let inset: CGFloat = 22, arm: CGFloat = 46, d: CGFloat = 4
            let corners: [(CGPoint, CGFloat, CGFloat)] = [
                (CGPoint(x: inset, y: inset), 1, 1),
                (CGPoint(x: size.width - inset, y: inset), -1, 1),
                (CGPoint(x: inset, y: size.height - inset), 1, -1),
                (CGPoint(x: size.width - inset, y: size.height - inset), -1, -1),
            ]
            for (corner, dx, dy) in corners {
                let strokes: [(CGFloat, CGFloat, CGFloat)] = [(0, arm, 1.5), (7, arm * 0.55, 1)]
                for (offset, length, width) in strokes {
                    let bend = CGPoint(x: corner.x + dx * offset, y: corner.y + dy * offset)
                    var path = Path()
                    path.move(to: CGPoint(x: bend.x + dx * length, y: bend.y))
                    path.addLine(to: bend)
                    path.addLine(to: CGPoint(x: bend.x, y: bend.y + dy * length))
                    context.stroke(path, with: .color(Theme.bronze.opacity(0.5)), lineWidth: width)
                }
                var diamond = Path()
                diamond.addLines([CGPoint(x: corner.x, y: corner.y - d), CGPoint(x: corner.x + d, y: corner.y),
                                  CGPoint(x: corner.x, y: corner.y + d), CGPoint(x: corner.x - d, y: corner.y)])
                diamond.closeSubpath()
                context.fill(diamond, with: .color(Theme.bronze.opacity(0.5)))
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
