import SwiftUI
import CinderCore

/// How an enemy stands in the arena (P2-5 §2, F5-119): its weight class sets its size, its plinth, whether it floats and
/// its light. One table by content ID; an unknown enemy is `medium`. Presentation only: it follows the content's
/// enemies, never adds rules.
nonisolated enum EnemyWeight: String, Sendable {
    case light, medium, heavy, boss

    static func of(_ enemy: ContentID) -> EnemyWeight {
        switch enemy.rawValue {
        case "enemy.sky_moth", "enemy.ash_wraith", "enemy.weir_ghost", "enemy.thief": return .light
        case "enemy.chain_knight", "enemy.extinguished_knight", "enemy.bell_ringer", "enemy.crater_colossus",
             "enemy.shadow_warden", "enemy.champion", "enemy.cleaver_knight", "enemy.gargoyle": return .heavy
        default: return enemy.rawValue.hasPrefix("boss.") ? .boss : .medium
        }
    }

    /// The figure's size relative to the medium class.
    var scale: CGFloat {
        switch self {
        case .light: return 0.8
        case .medium: return 1
        case .heavy: return 1.18
        case .boss: return 1.36
        }
    }

    /// Light enemies float and bob instead of standing on a plinth.
    var floats: Bool { self == .light }
}

/// The colours of a boss: its own light, which shifts with each phase (P2-5 §2.3).
nonisolated enum BossTint {
    static func color(_ enemy: ContentID, phase: Int) -> Color? {
        let late = phase > 1
        switch enemy.rawValue {
        case "boss.pale_toll": return late ? Color(red: 0.55, green: 0.8, blue: 1) : Color(red: 0.86, green: 0.84, blue: 0.76)
        case "boss.mother_of_chains": return late ? Color(red: 0.62, green: 0.05, blue: 0.08) : Theme.crimson
        case "boss.extinguished_star": return late ? Color(red: 1, green: 0.96, blue: 0.88) : Theme.violet
        default: return enemy.rawValue.hasPrefix("boss.") ? Theme.goldHighlight : nil
        }
    }
}

/// The plinth under a fighter: a low stone (medium), a broad cracked stone (heavy), a gold ring (boss); none for a
/// floating enemy, only a soft shadow. Replaceable as `art_plinth_<class>`.
struct Plinth: View {
    let weight: EnemyWeight
    var tint: Color = Theme.emberHot

    var body: some View {
        ArtSlot("art_plinth_" + weight.rawValue) {
            Canvas { context, size in
                PlinthRenderer(weight: weight, tint: tint).draw(in: &context, size: size)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

nonisolated struct PlinthRenderer {
    let weight: EnemyWeight
    let tint: Color

    func draw(in context: inout GraphicsContext, size: CGSize) {
        let w = size.width, h = size.height
        let top = CGRect(x: w * 0.08, y: h * 0.1, width: w * 0.84, height: h * 0.5)
        // The light on the floor around it.
        context.fill(Path(ellipseIn: CGRect(x: 0, y: h * 0.05, width: w, height: h * 0.8)),
                     with: .radialGradient(Gradient(colors: [tint.opacity(0.3), .clear]), center: CGPoint(x: w / 2, y: h * 0.4),
                                           startRadius: 0, endRadius: w * 0.5))
        guard weight != .light else {
            context.fill(Path(ellipseIn: top.insetBy(dx: w * 0.12, dy: h * 0.08)), with: .color(Color.black.opacity(0.45)))
            return
        }
        let depth = h * (weight == .medium ? 0.18 : 0.28)
        var side = Path()
        side.addRect(CGRect(x: top.minX, y: top.midY, width: top.width, height: depth))
        side.addEllipse(in: top.offsetBy(dx: 0, dy: depth))
        context.fill(side, with: .linearGradient(Gradient(colors: [Theme.stone, Theme.obsidian]),
                                                 startPoint: CGPoint(x: 0, y: top.midY), endPoint: CGPoint(x: 0, y: top.maxY + depth)))
        context.fill(Path(ellipseIn: top), with: .radialGradient(Gradient(colors: [Theme.stoneLight, Theme.stone]),
                                                                center: CGPoint(x: w * 0.42, y: top.minY + top.height * 0.3),
                                                                startRadius: 0, endRadius: w * 0.5))
        switch weight {
        case .heavy:
            // Cracks with the enemy's light in them.
            for k in 0..<4 {
                let x = top.minX + top.width * (0.2 + 0.2 * CGFloat(k))
                var crack = Path()
                crack.move(to: CGPoint(x: x, y: top.midY - top.height * 0.2))
                crack.addLine(to: CGPoint(x: x + w * 0.03, y: top.midY))
                crack.addLine(to: CGPoint(x: x - w * 0.01, y: top.midY + top.height * 0.25))
                context.stroke(crack, with: .color(tint.opacity(0.7)), lineWidth: 1)
            }
        case .boss:
            context.stroke(Path(ellipseIn: top.insetBy(dx: w * 0.02, dy: h * 0.02)), with: .color(Theme.goldHighlight), lineWidth: 2)
            context.stroke(Path(ellipseIn: top.insetBy(dx: w * 0.07, dy: h * 0.06)), with: .color(Theme.gold.opacity(0.6)), lineWidth: 1)
        default:
            break
        }
        context.stroke(Path(ellipseIn: top), with: .color(Theme.gold.opacity(weight == .boss ? 0.9 : 0.35)), lineWidth: 1)
    }
}
