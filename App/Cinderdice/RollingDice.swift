import SwiftUI
import CinderCore
import CinderSession

/// The movement roll in the dice tray (P2-4, F5-114): while the EventPlayer plays `movementRolled`, the dice tumble
/// across the felt and settle on the values the engine rolled. Presentation only: the engine has already
/// rolled; the tumbling faces come from a fixed noise of the app, never from a stream of the game. The time comes from
/// the EventPlayer, so the speed, Skip and Instant apply as to every other moment.
struct RollingDiceView: View {
    /// The final values, in roll order.
    let values: [Int]
    /// 0 when the roll starts, 1 when it ends.
    let progress: Double

    var body: some View {
        Canvas { context, size in
            RollingDiceRenderer(values: values, progress: progress).draw(in: &context, size: size)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Pure drawing code for `RollingDiceView`, independent of the main actor.
nonisolated struct RollingDiceRenderer {
    let values: [Int]
    let progress: Double

    private static let bone = Color(red: 0xE8 / 255, green: 0xDC / 255, blue: 0xC8 / 255)
    private static let boneDark = Color(red: 0xB8 / 255, green: 0xA4 / 255, blue: 0x86 / 255)
    private static let pip = Color(red: 0x1A / 255, green: 0x10 / 255, blue: 0x0C / 255)

    /// From this point of the roll on, the dice show their final faces.
    private static let settleAt = 0.72

    func draw(in context: inout GraphicsContext, size: CGSize) {
        guard !values.isEmpty else { return }
        let p = min(max(progress, 0), 1)
        let count = values.count
        // Up to three dice keep their size; more dice shrink so that the row always fits.
        let edge = min(size.width * 0.2, size.width / (CGFloat(count) * 1.45 + 0.4), size.height * 0.5)
        let gap = edge * 0.45
        let row = CGFloat(count) * edge + CGFloat(count - 1) * gap
        let center = CGPoint(x: size.width / 2, y: size.height / 2)

        for (slot, value) in values.enumerated() {
            let fromLeft = slot % 2 == 0
            // Where the die comes to rest, side by side in the middle.
            let rest = CGPoint(x: center.x - row / 2 + edge / 2 + CGFloat(slot) * (edge + gap), y: center.y)
            // It is thrown in from the side of the board, slows down and bounces lower each time.
            let start = CGPoint(x: fromLeft ? -edge : size.width + edge, y: center.y + (fromLeft ? -1 : 1) * edge * 0.8)
            let travel = 1 - pow(1 - p, 3)
            let bounce = abs(sin(p * .pi * 3.2)) * (1 - p) * Double(edge) * 0.9
            let x = start.x + (rest.x - start.x) * CGFloat(travel)
            let y = start.y + (rest.y - start.y) * CGFloat(travel) - CGFloat(bounce)
            let spin = (fromLeft ? 1.0 : -1.0) * (1 - p) * (1 - p) * 7 * .pi

            let face: Int
            if p >= Self.settleAt {
                face = value
            } else {
                let tick = Double(Int(p * 16))
                face = 1 + Int(Self.noise(tick * 3.7 + Double(slot) * 11.3) * 6) % 6
            }

            // A soft shadow on the board under the die, smaller while it is in the air.
            let lift = CGFloat(bounce) / edge
            let shadow = CGRect(x: x - edge * 0.5, y: rest.y + edge * 0.38 + (start.y - rest.y) * CGFloat(1 - travel),
                                width: edge * (1 - lift * 0.3), height: edge * 0.22)
            context.fill(Path(ellipseIn: shadow), with: .color(.black.opacity(0.45 * Double(1 - lift * 0.5))))

            var die = context
            die.translateBy(x: x, y: y)
            die.rotate(by: .radians(spin))
            drawDie(in: die, edge: edge, value: face, glow: p >= Self.settleAt ? (p - Self.settleAt) / (1 - Self.settleAt) : 0)
        }
    }

    /// One die centred on the origin: a bone body with an ember edge, pips for 1–6 and the number otherwise (0, 7–9).
    private func drawDie(in context: GraphicsContext, edge: CGFloat, value: Int, glow: Double) {
        let body = CGRect(x: -edge / 2, y: -edge / 2, width: edge, height: edge)
        let shape = Path(roundedRect: body, cornerRadius: edge * 0.18)
        if glow > 0 {
            let halo = body.insetBy(dx: -edge * 0.25, dy: -edge * 0.25)
            context.fill(Path(ellipseIn: halo), with: .radialGradient(
                Gradient(colors: [Theme.emberHot.opacity(0.45 * glow), .clear]), center: .zero, startRadius: edge * 0.3,
                endRadius: edge * 0.8))
        }
        context.fill(shape, with: .linearGradient(Gradient(colors: [Self.bone, Self.boneDark]),
                                                  startPoint: CGPoint(x: -edge / 2, y: -edge / 2),
                                                  endPoint: CGPoint(x: edge / 2, y: edge / 2)))
        context.stroke(shape, with: .color(Theme.emberDeep.opacity(0.85)), lineWidth: max(1.5, edge * 0.04))

        let spots = Self.pips[value] ?? []
        if spots.isEmpty {
            let text = Text(verbatim: "\(value)")
                .font(.system(size: edge * 0.55, weight: .bold, design: .serif))
                .foregroundColor(Self.pip)
            context.draw(text, at: .zero)
        } else {
            let r = edge * 0.09
            for spot in spots {
                let c = CGPoint(x: spot.x * edge * 0.27, y: spot.y * edge * 0.27)
                context.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)), with: .color(Self.pip))
            }
        }
    }

    /// Pip positions per face, in units of a quarter of the face, from the centre.
    private static let pips: [Int: [CGPoint]] = [
        1: [CGPoint(x: 0, y: 0)],
        2: [CGPoint(x: -1, y: -1), CGPoint(x: 1, y: 1)],
        3: [CGPoint(x: -1, y: -1), CGPoint(x: 0, y: 0), CGPoint(x: 1, y: 1)],
        4: [CGPoint(x: -1, y: -1), CGPoint(x: 1, y: -1), CGPoint(x: -1, y: 1), CGPoint(x: 1, y: 1)],
        5: [CGPoint(x: -1, y: -1), CGPoint(x: 1, y: -1), CGPoint(x: 0, y: 0), CGPoint(x: -1, y: 1), CGPoint(x: 1, y: 1)],
        6: [CGPoint(x: -1, y: -1), CGPoint(x: 1, y: -1), CGPoint(x: -1, y: 0), CGPoint(x: 1, y: 0), CGPoint(x: -1, y: 1),
            CGPoint(x: 1, y: 1)],
    ]

    private static func noise(_ value: Double) -> Double {
        let x = sin(value * 12.9898 + 78.233) * 43758.5453
        return x - x.rounded(.down)
    }
}
