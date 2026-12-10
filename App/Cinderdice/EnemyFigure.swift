import SwiftUI
import CinderCore

/// An enemy of the arena, drawn in code (P2-5, F5-115; user decision 2026-12-10): a dark silhouette per kind of enemy
/// (armoured, hooded, ghost, beast, crawler, moth, serpent, colossus) with its own colour and glowing eyes, on a glow
/// of that colour. It breathes slowly (still with Reduce Motion). Own art can replace it later.
struct EnemyFigure: View {
    let enemy: ContentID
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 24.0, paused: reduceMotion)) { timeline in
            let time = reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate
            Canvas { context, size in
                EnemyFigureRenderer(kind: EnemyFigureRenderer.kind(of: enemy), time: time).draw(in: &context, size: size)
            }
        }
        .accessibilityHidden(true)
    }
}

/// Pure drawing code for `EnemyFigure`, independent of the main actor.
nonisolated struct EnemyFigureRenderer {
    enum Shape { case armoured, hooded, ghost, beast, crawler, moth, serpent, colossus }

    struct Kind {
        let shape: Shape
        let glow: Color
        let eyes: Color
        let crown: Bool
    }

    let kind: Kind
    let time: Double

    /// The look of an enemy, by its ID; an unknown enemy is a hooded figure.
    static func kind(of id: ContentID) -> Kind {
        let ember = Color(red: 0.95, green: 0.45, blue: 0.15), violet = Color(red: 0.6, green: 0.35, blue: 0.9)
        let ice = Color(red: 0.45, green: 0.75, blue: 0.95), bone = Color(red: 0.85, green: 0.8, blue: 0.6)
        let blood = Color(red: 0.85, green: 0.15, blue: 0.15), sick = Color(red: 0.55, green: 0.8, blue: 0.35)
        switch id.rawValue {
        case "enemy.grave_crawler": return Kind(shape: .crawler, glow: sick, eyes: sick, crown: false)
        case "enemy.chain_knight", "enemy.champion": return Kind(shape: .armoured, glow: blood, eyes: ember, crown: false)
        case "enemy.extinguished_knight": return Kind(shape: .armoured, glow: ember, eyes: ember, crown: false)
        case "enemy.shadow_warden": return Kind(shape: .armoured, glow: violet, eyes: violet, crown: false)
        case "enemy.ash_wraith", "enemy.weir_ghost": return Kind(shape: .ghost, glow: ice, eyes: ice, crown: false)
        case "enemy.lanternless_monk", "enemy.bell_ringer", "enemy.thief": return Kind(shape: .hooded, glow: bone, eyes: ember, crown: false)
        case "enemy.cinder_witch": return Kind(shape: .hooded, glow: ember, eyes: ember, crown: false)
        case "enemy.mourning_wolf": return Kind(shape: .beast, glow: ice, eyes: ice, crown: false)
        case "enemy.sky_moth": return Kind(shape: .moth, glow: bone, eyes: ember, crown: false)
        case "enemy.mirror_serpent": return Kind(shape: .serpent, glow: ice, eyes: violet, crown: false)
        case "enemy.crater_colossus": return Kind(shape: .colossus, glow: ember, eyes: ember, crown: false)
        case "boss.pale_toll": return Kind(shape: .hooded, glow: bone, eyes: ice, crown: true)
        case "boss.mother_of_chains": return Kind(shape: .colossus, glow: blood, eyes: blood, crown: true)
        case "boss.extinguished_star": return Kind(shape: .colossus, glow: violet, eyes: ember, crown: true)
        default: return Kind(shape: .hooded, glow: violet, eyes: ember, crown: false)
        }
    }

    private static let body = Color(red: 0.07, green: 0.05, blue: 0.06)
    private static let edge = Color(red: 0.25, green: 0.2, blue: 0.2)

    func draw(in context: inout GraphicsContext, size: CGSize) {
        let w = size.width, h = size.height
        let breath = CGFloat(sin(time * 2 * .pi / 3.2)) * 0.012
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * w, y: (y - breath) * h) }

        // The glow behind the figure and its shadow on the floor.
        context.fill(Path(ellipseIn: CGRect(x: w * 0.05, y: h * 0.05, width: w * 0.9, height: h * 0.9)),
                     with: .radialGradient(Gradient(colors: [kind.glow.opacity(0.45), kind.glow.opacity(0.08), .clear]),
                                           center: p(0.5, 0.5), startRadius: 0, endRadius: w * 0.48))
        context.fill(Path(ellipseIn: CGRect(x: w * 0.22, y: h * 0.88, width: w * 0.56, height: h * 0.08)),
                     with: .color(.black.opacity(0.6)))

        var figure = Path()
        var eyes: [CGPoint] = []
        switch kind.shape {
        case .armoured:
            figure.move(to: p(0.38, 0.2)); figure.addQuadCurve(to: p(0.62, 0.2), control: p(0.5, 0.06))
            figure.addLine(to: p(0.63, 0.34)); figure.addLine(to: p(0.8, 0.4)); figure.addLine(to: p(0.76, 0.66))
            figure.addLine(to: p(0.66, 0.62)); figure.addLine(to: p(0.64, 0.9)); figure.addLine(to: p(0.54, 0.9))
            figure.addLine(to: p(0.5, 0.68)); figure.addLine(to: p(0.46, 0.9)); figure.addLine(to: p(0.36, 0.9))
            figure.addLine(to: p(0.34, 0.62)); figure.addLine(to: p(0.24, 0.66)); figure.addLine(to: p(0.2, 0.4))
            figure.addLine(to: p(0.37, 0.34)); figure.closeSubpath()
            eyes = [p(0.45, 0.24), p(0.55, 0.24)]
        case .hooded:
            figure.move(to: p(0.5, 0.1)); figure.addQuadCurve(to: p(0.68, 0.36), control: p(0.68, 0.12))
            figure.addQuadCurve(to: p(0.74, 0.9), control: p(0.82, 0.6)); figure.addLine(to: p(0.26, 0.9))
            figure.addQuadCurve(to: p(0.32, 0.36), control: p(0.18, 0.6)); figure.addQuadCurve(to: p(0.5, 0.1), control: p(0.32, 0.12))
            eyes = [p(0.45, 0.28), p(0.55, 0.28)]
        case .ghost:
            figure.move(to: p(0.5, 0.1)); figure.addQuadCurve(to: p(0.72, 0.4), control: p(0.72, 0.1))
            figure.addLine(to: p(0.74, 0.78))
            for k in 0..<5 {
                let x0 = 0.74 - CGFloat(k) * 0.096
                figure.addQuadCurve(to: p(x0 - 0.096, 0.8), control: p(x0 - 0.048, 0.92 + 0.02 * CGFloat(sin(time * 3 + Double(k)))))
            }
            figure.addLine(to: p(0.28, 0.4)); figure.addQuadCurve(to: p(0.5, 0.1), control: p(0.28, 0.1))
            eyes = [p(0.43, 0.3), p(0.57, 0.3)]
        case .beast:
            figure.move(to: p(0.12, 0.5)); figure.addLine(to: p(0.2, 0.36)); figure.addLine(to: p(0.24, 0.24))
            figure.addLine(to: p(0.3, 0.34)); figure.addQuadCurve(to: p(0.78, 0.44), control: p(0.55, 0.3))
            figure.addLine(to: p(0.92, 0.36)); figure.addLine(to: p(0.84, 0.5)); figure.addLine(to: p(0.8, 0.88))
            figure.addLine(to: p(0.72, 0.88)); figure.addLine(to: p(0.68, 0.62)); figure.addLine(to: p(0.4, 0.62))
            figure.addLine(to: p(0.34, 0.88)); figure.addLine(to: p(0.26, 0.88)); figure.addLine(to: p(0.26, 0.58))
            figure.addLine(to: p(0.1, 0.56)); figure.closeSubpath()
            eyes = [p(0.22, 0.4)]
        case .crawler:
            figure.move(to: p(0.1, 0.86)); figure.addLine(to: p(0.2, 0.62)); figure.addQuadCurve(to: p(0.42, 0.5), control: p(0.26, 0.5))
            figure.addQuadCurve(to: p(0.76, 0.62), control: p(0.62, 0.38)); figure.addLine(to: p(0.92, 0.86))
            figure.addLine(to: p(0.82, 0.86)); figure.addLine(to: p(0.7, 0.72)); figure.addLine(to: p(0.56, 0.88))
            figure.addLine(to: p(0.46, 0.88)); figure.addLine(to: p(0.4, 0.72)); figure.addLine(to: p(0.22, 0.88)); figure.closeSubpath()
            eyes = [p(0.4, 0.58), p(0.47, 0.57)]
        case .moth:
            let flap = CGFloat(sin(time * 6)) * 0.04
            figure.addEllipse(in: CGRect(x: w * 0.44, y: h * (0.3 - breath), width: w * 0.12, height: h * 0.42))
            figure.move(to: p(0.48, 0.38)); figure.addQuadCurve(to: p(0.1, 0.3 - flap), control: p(0.2, 0.08))
            figure.addQuadCurve(to: p(0.48, 0.56), control: p(0.24, 0.6)); figure.closeSubpath()
            figure.move(to: p(0.52, 0.38)); figure.addQuadCurve(to: p(0.9, 0.3 - flap), control: p(0.8, 0.08))
            figure.addQuadCurve(to: p(0.52, 0.56), control: p(0.76, 0.6)); figure.closeSubpath()
            eyes = [p(0.47, 0.34), p(0.53, 0.34)]
        case .serpent:
            var coil = Path()
            coil.move(to: p(0.2, 0.86)); coil.addCurve(to: p(0.8, 0.7), control1: p(0.4, 0.98), control2: p(0.9, 0.9))
            coil.addCurve(to: p(0.4, 0.5), control1: p(0.7, 0.5), control2: p(0.5, 0.62))
            coil.addCurve(to: p(0.56, 0.2), control1: p(0.3, 0.38), control2: p(0.44, 0.2))
            figure = coil.strokedPath(StrokeStyle(lineWidth: w * 0.1, lineCap: .round, lineJoin: .round))
            figure.addEllipse(in: CGRect(x: w * 0.5, y: h * (0.13 - breath), width: w * 0.16, height: h * 0.12))
            eyes = [p(0.6, 0.18)]
        case .colossus:
            figure.move(to: p(0.32, 0.22)); figure.addQuadCurve(to: p(0.68, 0.22), control: p(0.5, 0.06))
            figure.addLine(to: p(0.7, 0.3)); figure.addQuadCurve(to: p(0.92, 0.62), control: p(0.92, 0.32))
            figure.addLine(to: p(0.8, 0.64)); figure.addLine(to: p(0.74, 0.9)); figure.addLine(to: p(0.56, 0.9))
            figure.addLine(to: p(0.5, 0.74)); figure.addLine(to: p(0.44, 0.9)); figure.addLine(to: p(0.26, 0.9))
            figure.addLine(to: p(0.2, 0.64)); figure.addLine(to: p(0.08, 0.62)); figure.addQuadCurve(to: p(0.3, 0.3), control: p(0.08, 0.32))
            figure.closeSubpath()
            eyes = [p(0.43, 0.2), p(0.57, 0.2)]
        }
        context.fill(figure, with: .linearGradient(Gradient(colors: [Self.edge, Self.body]), startPoint: p(0.5, 0.1), endPoint: p(0.5, 0.9)))
        context.stroke(figure, with: .color(kind.glow.opacity(0.55)), lineWidth: 1.5)

        if kind.crown {
            var crown = Path()
            let top = kind.shape == .colossus ? 0.1 : 0.06
            crown.move(to: p(0.38, top + 0.06))
            for k in 0..<5 {
                let x = 0.38 + CGFloat(k) * 0.06
                crown.addLine(to: p(x + 0.03, top - (k % 2 == 0 ? 0.06 : 0.02)))
                crown.addLine(to: p(x + 0.06, top + 0.06))
            }
            context.stroke(crown, with: .color(Color(red: 0.95, green: 0.75, blue: 0.3)), lineWidth: 2)
        }

        let pulse = 0.7 + 0.3 * sin(time * 2.4)
        for eye in eyes {
            let r = w * 0.022
            context.fill(Path(ellipseIn: CGRect(x: eye.x - r * 3, y: eye.y - r * 3, width: r * 6, height: r * 6)),
                         with: .radialGradient(Gradient(colors: [kind.eyes.opacity(0.6 * pulse), .clear]), center: eye,
                                               startRadius: 0, endRadius: r * 3))
            context.fill(Path(ellipseIn: CGRect(x: eye.x - r, y: eye.y - r * 0.6, width: r * 2, height: r * 1.2)),
                         with: .color(kind.eyes))
        }
    }
}
