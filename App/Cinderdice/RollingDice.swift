import SwiftUI
import CinderCore
import CinderSession

/// The movement roll in the dice tray (P2-4, F5-114; materials F5-119): while the EventPlayer plays `movementRolled`, the dice tumble
/// across the felt and settle on the values the engine rolled. Presentation only: the engine has already
/// rolled; the tumbling faces come from a fixed noise of the app, never from a stream of the game. The time comes from
/// the EventPlayer, so the speed, Skip and Instant apply as to every other moment.
struct RollingDiceView: View {
    /// The final values, in roll order.
    let values: [Int]
    /// The kind of each die (F5-119), in the same order; nil draws them all in a neutral material.
    var kinds: [ContentID]? = nil
    /// 0 when the roll starts, 1 when it ends.
    let progress: Double

    var body: some View {
        // Image assets that replace a kind's drawn material (`art_die_<kind>`), looked up here on the main actor.
        let textures: [ContentID: Image] = Dictionary(uniqueKeysWithValues: Set(kinds ?? []).compactMap { kind in
            ArtLibrary.image(named: DieMaterial.assetName(kind)).map { (kind, Image(nsImage: $0)) }
        })
        Canvas { context, size in
            RollingDiceRenderer(values: values, kinds: kinds, textures: textures, progress: progress).draw(in: &context, size: size)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Pure drawing code for `RollingDiceView`, independent of the main actor.
nonisolated struct RollingDiceRenderer {
    let values: [Int]
    var kinds: [ContentID]? = nil
    var textures: [ContentID: Image] = [:]
    let progress: Double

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

            // A puff of dust on the felt where it lands.
            if p >= Self.settleAt {
                let q = (p - Self.settleAt) / (1 - Self.settleAt)
                for k in 0..<6 {
                    let a = Double(k) / 6 * 2 * .pi + Double(slot)
                    let r = edge * (0.45 + 0.35 * CGFloat(q))
                    let m = CGPoint(x: rest.x + CGFloat(cos(a)) * r, y: rest.y + edge * 0.36 + CGFloat(sin(a)) * r * 0.25)
                    let s = edge * 0.05 * CGFloat(1 - q) + 0.5
                    context.fill(Path(ellipseIn: CGRect(x: m.x - s, y: m.y - s, width: 2 * s, height: 2 * s)),
                                 with: .color(Color(red: 0.8, green: 0.7, blue: 0.6).opacity(0.25 * (1 - q))))
                }
            }

            var die = context
            die.translateBy(x: x, y: y)
            die.rotate(by: .radians(spin))
            let kind = kinds.flatMap { slot < $0.count ? $0[slot] : nil }
            let renderer = DieRenderer(material: DieMaterial.of(kind), texture: kind.flatMap { textures[$0] })
            renderer.draw(in: die, edge: edge, value: face, glow: p >= Self.settleAt ? (p - Self.settleAt) / (1 - Self.settleAt) : 0)
        }
    }

    private static func noise(_ value: Double) -> Double {
        let x = sin(value * 12.9898 + 78.233) * 43758.5453
        return x - x.rounded(.down)
    }
}
