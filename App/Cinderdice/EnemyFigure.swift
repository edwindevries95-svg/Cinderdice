import SwiftUI
import CinderCore

/// An enemy of the arena, drawn in code (P2-5, F5-115; detailed after the first Mac screenshot): a dark figure per kind
/// of enemy (armoured, hooded, ghost, beast, crawler, moth, serpent, colossus) with its own colour, a rim light in that
/// colour, shading, its weapon or attribute (sword, chains, staff, lantern, bell, dagger, molten cracks) and glowing
/// eyes on a glow of that colour. It breathes slowly; ghosts and moths move a little more. Own art can replace it later.
struct EnemyFigure: View {
    let enemy: ContentID
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: reduceMotion)) { timeline in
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
    /// `horned`, `hound`, `magus` and `gargoyle` are the user's own designs of 2026-12-13 (F6-7): the horned knight with the
    /// cleaver, the Sintelhond, the skeleton mage and the winged gargoyle. In 2D they share the drawing of the nearest
    /// older shape; the 3D arena builds each one on its own (`EnemyRig`).
    enum Shape { case armoured, hooded, ghost, beast, crawler, moth, serpent, colossus, horned, hound, magus, gargoyle }
    enum Attribute { case none, sword, greatsword, chains, staff, lantern, bell, dagger, cracks, cleaver, crystalStaff }

    struct Kind {
        let shape: Shape
        let glow: Color
        let eyes: Color
        let attribute: Attribute
        let crown: Bool
        /// The colour of the slash of its own attack in the 3D arena; nil is the plain white one.
        var slash: Color? = nil
    }

    let kind: Kind
    let time: Double

    /// The look of an enemy, by its ID; an unknown enemy is a hooded figure.
    static func kind(of id: ContentID) -> Kind {
        let ember = Color(red: 0.95, green: 0.45, blue: 0.15), violet = Color(red: 0.6, green: 0.35, blue: 0.9)
        let ice = Color(red: 0.45, green: 0.75, blue: 0.95), bone = Color(red: 0.85, green: 0.8, blue: 0.6)
        let blood = Color(red: 0.85, green: 0.15, blue: 0.15), sick = Color(red: 0.55, green: 0.8, blue: 0.35)
        switch id.rawValue {
        case "enemy.grave_crawler": return Kind(shape: .crawler, glow: sick, eyes: sick, attribute: .none, crown: false)
        case "enemy.chain_knight": return Kind(shape: .armoured, glow: blood, eyes: ember, attribute: .chains, crown: false)
        case "enemy.champion": return Kind(shape: .armoured, glow: blood, eyes: ember, attribute: .greatsword, crown: false)
        case "enemy.extinguished_knight": return Kind(shape: .armoured, glow: ember, eyes: ember, attribute: .sword, crown: false)
        case "enemy.shadow_warden": return Kind(shape: .armoured, glow: violet, eyes: violet, attribute: .greatsword, crown: false)
        case "enemy.ash_wraith", "enemy.weir_ghost": return Kind(shape: .ghost, glow: ice, eyes: ice, attribute: .none, crown: false)
        case "enemy.lanternless_monk": return Kind(shape: .hooded, glow: bone, eyes: ember, attribute: .staff, crown: false)
        case "enemy.bell_ringer": return Kind(shape: .hooded, glow: bone, eyes: ember, attribute: .bell, crown: false)
        case "enemy.thief": return Kind(shape: .hooded, glow: sick, eyes: ember, attribute: .dagger, crown: false)
        case "enemy.cinder_witch": return Kind(shape: .hooded, glow: ember, eyes: ember, attribute: .lantern, crown: false)
        case "enemy.mourning_wolf": return Kind(shape: .beast, glow: ice, eyes: ice, attribute: .none, crown: false)
        case "enemy.sky_moth": return Kind(shape: .moth, glow: bone, eyes: ember, attribute: .none, crown: false)
        case "enemy.mirror_serpent": return Kind(shape: .serpent, glow: ice, eyes: violet, attribute: .none, crown: false)
        case "enemy.crater_colossus": return Kind(shape: .colossus, glow: ember, eyes: ember, attribute: .cracks, crown: false)
        case "enemy.cleaver_knight":
            return Kind(shape: .horned, glow: ember, eyes: ember, attribute: .cleaver, crown: false, slash: ember)
        case "enemy.cinder_hound":
            return Kind(shape: .hound, glow: ember, eyes: ember, attribute: .cracks, crown: false, slash: ember)
        case "enemy.bone_magus":
            return Kind(shape: .magus, glow: violet, eyes: violet, attribute: .crystalStaff, crown: false, slash: violet)
        case "enemy.gargoyle":
            return Kind(shape: .gargoyle, glow: ember, eyes: ember, attribute: .none, crown: false, slash: ember)
        case "boss.pale_toll": return Kind(shape: .hooded, glow: bone, eyes: ice, attribute: .bell, crown: true)
        case "boss.mother_of_chains": return Kind(shape: .colossus, glow: blood, eyes: blood, attribute: .chains, crown: true)
        case "boss.extinguished_star": return Kind(shape: .colossus, glow: violet, eyes: ember, attribute: .cracks, crown: true)
        default: return Kind(shape: .hooded, glow: violet, eyes: ember, attribute: .none, crown: false)
        }
    }

    private static let body = Color(red: 0.06, green: 0.045, blue: 0.05)
    private static let bodyLight = Color(red: 0.2, green: 0.16, blue: 0.16)
    private static let metal = Color(red: 0.55, green: 0.55, blue: 0.6)
    private static let gold = Color(red: 0.95, green: 0.75, blue: 0.3)

    func draw(in context: inout GraphicsContext, size: CGSize) {
        let w = size.width, h = size.height
        let breath = CGFloat(sin(time * 2 * .pi / 3.2)) * 0.012
        let floatY = kind.shape == .ghost || kind.shape == .moth ? CGFloat(sin(time * 1.7)) * 0.025 : 0
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * w, y: (y - breath - floatY) * h) }

        // Glow behind the figure, and its shadow on the floor (smaller while it floats).
        context.fill(Path(ellipseIn: CGRect(x: 0, y: 0, width: w, height: h)),
                     with: .radialGradient(Gradient(colors: [kind.glow.opacity(0.5), kind.glow.opacity(0.1), .clear]),
                                           center: p(0.5, 0.48), startRadius: 0, endRadius: w * 0.5))
        let shadowWidth = 0.6 - abs(floatY) * 3
        context.fill(Path(ellipseIn: CGRect(x: w * (0.5 - shadowWidth / 2), y: h * 0.89, width: w * shadowWidth, height: h * 0.07)),
                     with: .radialGradient(Gradient(colors: [.black.opacity(0.75), .clear]), center: CGPoint(x: w * 0.5, y: h * 0.925),
                                           startRadius: 0, endRadius: w * 0.3))

        var behind = Path()   // cape, wings, tail: drawn first and darker
        var figure = Path()
        var details = Path()  // lines on the body: folds, plates, ribs
        var eyes: [CGPoint] = []

        switch kind.shape {
        case .armoured, .horned:
            // Cape behind, flaring at the bottom.
            behind.move(to: p(0.36, 0.3)); behind.addQuadCurve(to: p(0.22, 0.9), control: p(0.24, 0.6))
            behind.addQuadCurve(to: p(0.78, 0.9), control: p(0.5, 0.95 + CGFloat(sin(time * 1.3)) * 0.01))
            behind.addQuadCurve(to: p(0.64, 0.3), control: p(0.76, 0.6)); behind.closeSubpath()
            // Helmet with a crest, shoulders with pauldrons, plated legs.
            figure.move(to: p(0.4, 0.22)); figure.addQuadCurve(to: p(0.6, 0.22), control: p(0.5, 0.08))
            figure.addLine(to: p(0.6, 0.31)); figure.addLine(to: p(0.66, 0.33))
            figure.addQuadCurve(to: p(0.82, 0.44), control: p(0.82, 0.32))
            figure.addLine(to: p(0.76, 0.47)); figure.addLine(to: p(0.74, 0.68)); figure.addLine(to: p(0.67, 0.66))
            figure.addLine(to: p(0.64, 0.9)); figure.addLine(to: p(0.54, 0.9)); figure.addLine(to: p(0.51, 0.7))
            figure.addLine(to: p(0.49, 0.7)); figure.addLine(to: p(0.46, 0.9)); figure.addLine(to: p(0.36, 0.9))
            figure.addLine(to: p(0.33, 0.66)); figure.addLine(to: p(0.26, 0.68)); figure.addLine(to: p(0.24, 0.47))
            figure.addLine(to: p(0.18, 0.44)); figure.addQuadCurve(to: p(0.34, 0.33), control: p(0.18, 0.32))
            figure.addLine(to: p(0.4, 0.31)); figure.closeSubpath()
            // Plates: the line of the breastplate, the belt, the knees, the pauldron rims.
            details.move(to: p(0.38, 0.38)); details.addQuadCurve(to: p(0.62, 0.38), control: p(0.5, 0.46))
            details.move(to: p(0.36, 0.56)); details.addLine(to: p(0.64, 0.56))
            details.move(to: p(0.4, 0.76)); details.addLine(to: p(0.45, 0.76))
            details.move(to: p(0.55, 0.76)); details.addLine(to: p(0.6, 0.76))
            details.move(to: p(0.2, 0.43)); details.addQuadCurve(to: p(0.34, 0.35), control: p(0.24, 0.36))
            details.move(to: p(0.8, 0.43)); details.addQuadCurve(to: p(0.66, 0.35), control: p(0.76, 0.36))
            details.move(to: p(0.5, 0.1)); details.addLine(to: p(0.5, 0.2))   // crest
            eyes = [p(0.455, 0.215), p(0.545, 0.215)]
        case .hooded, .magus:
            behind.move(to: p(0.3, 0.45)); behind.addQuadCurve(to: p(0.16, 0.92), control: p(0.18, 0.7))
            behind.addLine(to: p(0.84, 0.92)); behind.addQuadCurve(to: p(0.7, 0.45), control: p(0.82, 0.7)); behind.closeSubpath()
            figure.move(to: p(0.5, 0.08)); figure.addQuadCurve(to: p(0.7, 0.34), control: p(0.7, 0.1))
            figure.addQuadCurve(to: p(0.76, 0.9), control: p(0.84, 0.6)); figure.addLine(to: p(0.24, 0.9))
            figure.addQuadCurve(to: p(0.3, 0.34), control: p(0.16, 0.6)); figure.addQuadCurve(to: p(0.5, 0.08), control: p(0.3, 0.1))
            // The opening of the hood and the folds of the robe.
            details.move(to: p(0.4, 0.34)); details.addQuadCurve(to: p(0.6, 0.34), control: p(0.5, 0.16))
            details.addQuadCurve(to: p(0.4, 0.34), control: p(0.5, 0.42))
            for x in [0.38, 0.47, 0.56, 0.64] as [CGFloat] {
                details.move(to: p(x, 0.5)); details.addQuadCurve(to: p(x - 0.03, 0.9), control: p(x + 0.03, 0.7))
            }
            eyes = [p(0.455, 0.29), p(0.545, 0.29)]
        case .ghost:
            figure.move(to: p(0.5, 0.1)); figure.addQuadCurve(to: p(0.72, 0.38), control: p(0.72, 0.1))
            figure.addQuadCurve(to: p(0.86, 0.56), control: p(0.8, 0.46))       // a reaching arm
            figure.addQuadCurve(to: p(0.72, 0.52), control: p(0.78, 0.58))
            figure.addLine(to: p(0.74, 0.76))
            for k in 0..<5 {
                let x0 = 0.74 - CGFloat(k) * 0.096
                figure.addQuadCurve(to: p(x0 - 0.096, 0.78),
                                    control: p(x0 - 0.048, 0.92 + 0.03 * CGFloat(sin(time * 3 + Double(k)))))
            }
            figure.addLine(to: p(0.28, 0.52)); figure.addQuadCurve(to: p(0.14, 0.56), control: p(0.22, 0.58))
            figure.addQuadCurve(to: p(0.28, 0.38), control: p(0.2, 0.46))
            figure.addQuadCurve(to: p(0.5, 0.1), control: p(0.28, 0.1))
            details.move(to: p(0.44, 0.4)); details.addQuadCurve(to: p(0.56, 0.4), control: p(0.5, 0.46))  // a mouth
            eyes = [p(0.43, 0.3), p(0.57, 0.3)]
        case .beast, .hound:
            behind.move(to: p(0.8, 0.5)); behind.addQuadCurve(to: p(0.97, 0.3 + CGFloat(sin(time * 2)) * 0.03), control: p(0.95, 0.5))
            behind.addQuadCurve(to: p(0.82, 0.44), control: p(0.9, 0.4)); behind.closeSubpath()   // tail
            figure.move(to: p(0.06, 0.5)); figure.addLine(to: p(0.12, 0.42)); figure.addLine(to: p(0.18, 0.36))
            figure.addLine(to: p(0.2, 0.22)); figure.addLine(to: p(0.25, 0.32)); figure.addLine(to: p(0.28, 0.24))
            figure.addLine(to: p(0.31, 0.34))
            // The back, with tufts of fur.
            for k in 0..<6 {
                let x = 0.34 + CGFloat(k) * 0.08
                figure.addLine(to: p(x + 0.03, 0.31 - (k % 2 == 0 ? 0.04 : 0.01)))
                figure.addLine(to: p(x + 0.08, 0.36))
            }
            figure.addLine(to: p(0.84, 0.5)); figure.addLine(to: p(0.82, 0.88)); figure.addLine(to: p(0.74, 0.88))
            figure.addLine(to: p(0.7, 0.62)); figure.addLine(to: p(0.42, 0.62)); figure.addLine(to: p(0.36, 0.88))
            figure.addLine(to: p(0.28, 0.88)); figure.addLine(to: p(0.27, 0.58)); figure.addLine(to: p(0.16, 0.56))
            figure.addLine(to: p(0.1, 0.58)); figure.addLine(to: p(0.04, 0.54)); figure.closeSubpath()
            // The jaw with fangs, the ribs under the fur.
            details.move(to: p(0.06, 0.53)); details.addLine(to: p(0.16, 0.52))
            details.move(to: p(0.09, 0.53)); details.addLine(to: p(0.1, 0.56))
            details.move(to: p(0.13, 0.52)); details.addLine(to: p(0.14, 0.55))
            for x in [0.44, 0.5, 0.56] as [CGFloat] {
                details.move(to: p(x, 0.42)); details.addQuadCurve(to: p(x + 0.02, 0.58), control: p(x - 0.02, 0.5))
            }
            eyes = [p(0.17, 0.42)]
        case .crawler:
            // Thin legs on both sides, a hunched body with a spine.
            for k in 0..<4 {
                let x = 0.3 + CGFloat(k) * 0.12, lift = CGFloat(sin(time * 3 + Double(k))) * 0.015
                behind.move(to: p(x, 0.62)); behind.addLine(to: p(x - 0.1, 0.5 + lift)); behind.addLine(to: p(x - 0.16, 0.88))
                behind.move(to: p(x + 0.02, 0.64)); behind.addLine(to: p(x + 0.12, 0.54 - lift)); behind.addLine(to: p(x + 0.16, 0.88))
            }
            behind = behind.strokedPath(StrokeStyle(lineWidth: w * 0.025, lineCap: .round, lineJoin: .round))
            figure.move(to: p(0.12, 0.7)); figure.addQuadCurve(to: p(0.3, 0.5), control: p(0.14, 0.52))
            figure.addQuadCurve(to: p(0.86, 0.66), control: p(0.62, 0.32)); figure.addQuadCurve(to: p(0.12, 0.7), control: p(0.5, 0.78))
            for k in 0..<5 {
                let x = 0.4 + CGFloat(k) * 0.08
                details.move(to: p(x, 0.48 + CGFloat(k) * 0.01)); details.addLine(to: p(x + 0.02, 0.68))
            }
            eyes = [p(0.22, 0.6), p(0.28, 0.58), p(0.25, 0.64)]
        case .moth:
            let flap = CGFloat(sin(time * 7)) * 0.05
            behind.move(to: p(0.48, 0.4)); behind.addQuadCurve(to: p(0.06, 0.24 - flap), control: p(0.16, 0.02))
            behind.addQuadCurve(to: p(0.48, 0.56), control: p(0.18, 0.62)); behind.closeSubpath()
            behind.move(to: p(0.52, 0.4)); behind.addQuadCurve(to: p(0.94, 0.24 - flap), control: p(0.84, 0.02))
            behind.addQuadCurve(to: p(0.52, 0.56), control: p(0.82, 0.62)); behind.closeSubpath()
            behind.move(to: p(0.48, 0.56)); behind.addQuadCurve(to: p(0.2, 0.84 + flap / 2), control: p(0.24, 0.6))
            behind.addQuadCurve(to: p(0.48, 0.62), control: p(0.36, 0.74)); behind.closeSubpath()
            behind.move(to: p(0.52, 0.56)); behind.addQuadCurve(to: p(0.8, 0.84 + flap / 2), control: p(0.76, 0.6))
            behind.addQuadCurve(to: p(0.52, 0.62), control: p(0.64, 0.74)); behind.closeSubpath()
            figure.addEllipse(in: CGRect(x: w * 0.44, y: h * (0.28 - breath - floatY), width: w * 0.12, height: h * 0.46))
            // Antennae.
            details.move(to: p(0.48, 0.3)); details.addQuadCurve(to: p(0.38, 0.12), control: p(0.44, 0.16))
            details.move(to: p(0.52, 0.3)); details.addQuadCurve(to: p(0.62, 0.12), control: p(0.56, 0.16))
            for k in 0..<4 {
                details.move(to: p(0.45, 0.42 + CGFloat(k) * 0.07)); details.addLine(to: p(0.55, 0.42 + CGFloat(k) * 0.07))
            }
            eyes = [p(0.47, 0.33), p(0.53, 0.33)]
        case .serpent:
            var coil = Path()
            let sway = CGFloat(sin(time * 1.6)) * 0.03
            coil.move(to: p(0.16, 0.86)); coil.addCurve(to: p(0.82, 0.72), control1: p(0.36, 0.98), control2: p(0.92, 0.92))
            coil.addCurve(to: p(0.4, 0.5), control1: p(0.72, 0.5), control2: p(0.5, 0.62))
            coil.addCurve(to: p(0.56 + sway, 0.2), control1: p(0.28, 0.38), control2: p(0.42 + sway, 0.22))
            figure = coil.strokedPath(StrokeStyle(lineWidth: w * 0.11, lineCap: .round, lineJoin: .round))
            // A hood behind the head.
            figure.addEllipse(in: CGRect(x: w * (0.46 + sway), y: h * (0.08 - breath), width: w * 0.24, height: h * 0.2))
            details = coil.strokedPath(StrokeStyle(lineWidth: w * 0.05, lineCap: .round, dash: [w * 0.01, w * 0.035]))
            details.move(to: p(0.58 + sway, 0.26)); details.addLine(to: p(0.58 + sway, 0.32))   // tongue
            details.addLine(to: p(0.56 + sway, 0.35)); details.move(to: p(0.58 + sway, 0.32)); details.addLine(to: p(0.6 + sway, 0.35))
            eyes = [p(0.53 + sway, 0.17), p(0.63 + sway, 0.17)]
        case .colossus, .gargoyle:
            figure.move(to: p(0.34, 0.2)); figure.addLine(to: p(0.28, 0.06)); figure.addLine(to: p(0.38, 0.14))   // horn
            figure.addQuadCurve(to: p(0.62, 0.14), control: p(0.5, 0.06))
            figure.addLine(to: p(0.72, 0.06)); figure.addLine(to: p(0.66, 0.2))                                  // horn
            figure.addLine(to: p(0.7, 0.28)); figure.addQuadCurve(to: p(0.95, 0.6), control: p(0.96, 0.3))
            figure.addLine(to: p(0.94, 0.72)); figure.addLine(to: p(0.82, 0.7)); figure.addLine(to: p(0.78, 0.9))
            figure.addLine(to: p(0.58, 0.9)); figure.addLine(to: p(0.52, 0.72)); figure.addLine(to: p(0.48, 0.72))
            figure.addLine(to: p(0.42, 0.9)); figure.addLine(to: p(0.22, 0.9)); figure.addLine(to: p(0.18, 0.7))
            figure.addLine(to: p(0.06, 0.72)); figure.addLine(to: p(0.05, 0.6)); figure.addQuadCurve(to: p(0.3, 0.28), control: p(0.04, 0.3))
            figure.closeSubpath()
            details.move(to: p(0.32, 0.4)); details.addQuadCurve(to: p(0.68, 0.4), control: p(0.5, 0.5))
            details.move(to: p(0.36, 0.6)); details.addLine(to: p(0.64, 0.6))
            eyes = [p(0.44, 0.19), p(0.56, 0.19)]
        }

        let rim = kind.glow
        // Behind: darker, with a faint rim.
        if !behind.isEmpty {
            context.fill(behind, with: .linearGradient(Gradient(colors: [Self.bodyLight.opacity(0.8), Self.body]),
                                                       startPoint: p(0.5, 0.2), endPoint: p(0.5, 0.95)))
            context.stroke(behind, with: .color(rim.opacity(0.3)), lineWidth: 1)
        }
        // The body: shaded from the glow side, ghosts half see-through.
        let alpha = kind.shape == .ghost ? 0.78 : 1
        context.fill(figure, with: .linearGradient(Gradient(colors: [Self.bodyLight.opacity(alpha), Self.body.opacity(alpha)]),
                                                   startPoint: p(0.25, 0.1), endPoint: p(0.7, 0.95)))
        // Rim light: a wide soft stroke and a thin bright one.
        var glowing = context
        glowing.addFilter(.blur(radius: 4))
        glowing.stroke(figure, with: .color(rim.opacity(0.6)), lineWidth: 4)
        context.stroke(figure, with: .color(rim.opacity(0.85)), lineWidth: 1.2)
        context.stroke(details, with: .color(rim.opacity(0.4)), lineWidth: 1)

        drawAttribute(in: &context, p: p, w: w)

        if kind.crown {
            var crown = Path()
            let top: CGFloat = kind.shape == .colossus ? 0.08 : 0.05
            crown.move(to: p(0.38, top + 0.06))
            for k in 0..<5 {
                let x = 0.38 + CGFloat(k) * 0.048
                crown.addLine(to: p(x + 0.024, top - (k % 2 == 0 ? 0.06 : 0.02)))
                crown.addLine(to: p(x + 0.048, top + 0.06))
            }
            var shining = context
            shining.addFilter(.shadow(color: Self.gold.opacity(0.8), radius: 6))
            shining.stroke(crown, with: .color(Self.gold), lineWidth: 2.2)
        }

        let pulse = 0.7 + 0.3 * sin(time * 2.4)
        for eye in eyes {
            let r = w * 0.02
            context.fill(Path(ellipseIn: CGRect(x: eye.x - r * 4, y: eye.y - r * 4, width: r * 8, height: r * 8)),
                         with: .radialGradient(Gradient(colors: [kind.eyes.opacity(0.65 * pulse), .clear]), center: eye,
                                               startRadius: 0, endRadius: r * 4))
            context.fill(Path(ellipseIn: CGRect(x: eye.x - r, y: eye.y - r * 0.55, width: r * 2, height: r * 1.1)),
                         with: .color(kind.eyes))
            context.fill(Path(ellipseIn: CGRect(x: eye.x - r * 0.35, y: eye.y - r * 0.3, width: r * 0.7, height: r * 0.6)),
                         with: .color(.white.opacity(0.85)))
        }
    }

    /// The weapon or attribute of the enemy, in front of the body.
    private func drawAttribute(in context: inout GraphicsContext, p: (CGFloat, CGFloat) -> CGPoint, w: CGFloat) {
        let glint = 0.5 + 0.5 * sin(time * 1.9)
        switch kind.attribute {
        case .none:
            break
        case .sword, .greatsword, .cleaver:
            let long = kind.attribute != .sword
            var blade = Path()
            blade.move(to: p(0.8, 0.62)); blade.addLine(to: p(0.9, long ? 0.06 : 0.22))
            context.stroke(blade, with: .linearGradient(Gradient(colors: [Self.metal, .white.opacity(0.6 + 0.4 * glint)]),
                                                        startPoint: p(0.8, 0.62), endPoint: p(0.9, 0.1)),
                           style: StrokeStyle(lineWidth: w * (long ? 0.035 : 0.025), lineCap: .round))
            var guardBar = Path()
            guardBar.move(to: p(0.74, 0.6)); guardBar.addLine(to: p(0.86, 0.64))
            context.stroke(guardBar, with: .color(Self.gold.opacity(0.8)), style: StrokeStyle(lineWidth: w * 0.018, lineCap: .round))
        case .chains:
            // Chains across the chest and hanging from the arms: rows of links that swing a little.
            let swing = CGFloat(sin(time * 1.5)) * 0.015
            func links(from a: CGPoint, to b: CGPoint, count: Int) {
                for k in 0..<count {
                    let t = (CGFloat(k) + 0.5) / CGFloat(count)
                    let sag = sin(t * .pi) * w * 0.04
                    let c = CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t + sag)
                    let r = w * 0.016
                    let rect = k % 2 == 0 ? CGRect(x: c.x - r * 1.4, y: c.y - r, width: r * 2.8, height: r * 2)
                                          : CGRect(x: c.x - r * 0.6, y: c.y - r, width: r * 1.2, height: r * 2)
                    context.stroke(Path(ellipseIn: rect), with: .color(Self.metal.opacity(0.65 + 0.35 * glint)), lineWidth: 1.6)
                }
            }
            links(from: p(0.3, 0.36), to: p(0.7, 0.54), count: 9)
            links(from: p(0.24, 0.66), to: p(0.18 + swing, 0.86), count: 5)
            links(from: p(0.76, 0.66), to: p(0.82 - swing, 0.86), count: 5)
        case .staff:
            var staff = Path()
            staff.move(to: p(0.22, 0.92)); staff.addLine(to: p(0.28, 0.18))
            context.stroke(staff, with: .color(Color(red: 0.35, green: 0.24, blue: 0.14)), style: StrokeStyle(lineWidth: w * 0.022, lineCap: .round))
            let top = p(0.28, 0.16)
            context.fill(Path(ellipseIn: CGRect(x: top.x - w * 0.03, y: top.y - w * 0.03, width: w * 0.06, height: w * 0.06)),
                         with: .color(Color(red: 0.25, green: 0.25, blue: 0.28)))   // the extinguished lantern
        case .crystalStaff:
            var staff = Path()
            staff.move(to: p(0.22, 0.92)); staff.addLine(to: p(0.28, 0.18))
            context.stroke(staff, with: .color(Color(red: 0.8, green: 0.76, blue: 0.62)), style: StrokeStyle(lineWidth: w * 0.02, lineCap: .round))
            var crystal = Path()
            crystal.move(to: p(0.28, 0.04)); crystal.addLine(to: p(0.32, 0.14)); crystal.addLine(to: p(0.28, 0.2))
            crystal.addLine(to: p(0.24, 0.14)); crystal.closeSubpath()
            var lit = context
            lit.addFilter(.blur(radius: 3))
            lit.fill(crystal, with: .color(kind.glow.opacity(0.8 * glint)))
            context.fill(crystal, with: .color(kind.glow.opacity(0.7 + 0.3 * glint)))
        case .lantern:
            var handle = Path()
            handle.move(to: p(0.74, 0.52)); handle.addLine(to: p(0.78, 0.62))
            context.stroke(handle, with: .color(Self.metal), lineWidth: 1.5)
            let c = p(0.78, 0.68)
            let flicker = 0.8 + 0.2 * sin(time * 9)
            context.fill(Path(ellipseIn: CGRect(x: c.x - w * 0.1, y: c.y - w * 0.1, width: w * 0.2, height: w * 0.2)),
                         with: .radialGradient(Gradient(colors: [kind.glow.opacity(0.7 * flicker), .clear]), center: c,
                                               startRadius: 0, endRadius: w * 0.1))
            context.fill(Path(roundedRect: CGRect(x: c.x - w * 0.025, y: c.y - w * 0.035, width: w * 0.05, height: w * 0.07),
                              cornerRadius: 2), with: .color(Color(red: 1, green: 0.8, blue: 0.4).opacity(flicker)))
        case .bell:
            let swing = CGFloat(sin(time * 2.2)) * 0.03
            var rope = Path()
            rope.move(to: p(0.74, 0.5)); rope.addLine(to: p(0.78 + swing, 0.62))
            context.stroke(rope, with: .color(Self.metal.opacity(0.7)), lineWidth: 1.2)
            var bell = Path()
            bell.move(to: p(0.72 + swing, 0.76)); bell.addQuadCurve(to: p(0.78 + swing, 0.62), control: p(0.72 + swing, 0.62))
            bell.addQuadCurve(to: p(0.84 + swing, 0.76), control: p(0.84 + swing, 0.62)); bell.closeSubpath()
            context.fill(bell, with: .linearGradient(Gradient(colors: [Self.gold, Color(red: 0.5, green: 0.35, blue: 0.1)]),
                                                     startPoint: p(0.72, 0.62), endPoint: p(0.84, 0.76)))
        case .dagger:
            var blade = Path()
            blade.move(to: p(0.76, 0.66)); blade.addLine(to: p(0.86, 0.5))
            context.stroke(blade, with: .color(.white.opacity(0.5 + 0.5 * glint)), style: StrokeStyle(lineWidth: w * 0.015, lineCap: .round))
        case .cracks:
            // Molten cracks over the body that pulse.
            var cracks = Path()
            cracks.move(to: p(0.4, 0.3)); cracks.addLine(to: p(0.46, 0.42)); cracks.addLine(to: p(0.42, 0.52)); cracks.addLine(to: p(0.5, 0.66))
            cracks.move(to: p(0.62, 0.32)); cracks.addLine(to: p(0.58, 0.46)); cracks.addLine(to: p(0.64, 0.56))
            cracks.move(to: p(0.24, 0.5)); cracks.addLine(to: p(0.3, 0.58))
            cracks.move(to: p(0.76, 0.5)); cracks.addLine(to: p(0.7, 0.6))
            var hot = context
            hot.addFilter(.blur(radius: 3))
            hot.stroke(cracks, with: .color(kind.glow.opacity(0.9 * glint)), lineWidth: 4)
            context.stroke(cracks, with: .color(Color(red: 1, green: 0.85, blue: 0.5).opacity(0.6 + 0.4 * glint)), lineWidth: 1.4)
        }
    }
}
