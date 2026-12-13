import Foundation
import CoreGraphics
import simd
import CinderCore
import CinderSession

/// The pose of one fighter in the 3D arena at one moment (F5-147). Pure numbers, worked out from the played events.
struct BattleFighterPose: Equatable {
    /// How far it has run at the other: 0 at its own place, 1 at striking distance; below 0 it steps back to wind up.
    var advance: Double = 0
    /// One swing of the legs (0…1) while it runs in or walks back; 0 stands.
    var stride: Double = 0
    /// How far its own blow has played (0…1): wind-up, sweep through the impact, back to rest; nil for none.
    var attack: Double?
    /// Knocked back by a hit it takes (0…1, fading).
    var knock: Double = 0
    /// Shaking as it takes a hit or a status (−1…1).
    var shake: Double = 0
    /// Its dodge of a miss (0…1…0): a hop back and aside.
    var dodge: Double = 0
    /// The red of a hit it takes (0…1).
    var hurt: Double = 0
    /// How far it has fallen (0…1): the knight tips over, an enemy crumbles to embers.
    var fallen: Double = 0
}

/// What the 3D arena shows at one moment (F5-147): both fighters' poses and the effects. `ArenaView`'s timing is kept:
/// a strike winds up (to 0.18), runs in to the impact (0.45), stays until 0.6 and walks back; the blow plays from 0.2
/// to 0.7, so its sweep passes through the impact.
struct BattleArenaFrame: Equatable {
    var hero = BattleFighterPose()
    var enemy = BattleFighterPose()

    /// The slash over the defender of a strike.
    struct Slash: Equatable {
        var on: RollSide
        /// The strike's progress (0…1).
        var progress: Double
        var hit: Bool
        var crit: Bool
    }
    var slash: Slash?

    /// The glow of a heal, a potion or a status on a side.
    struct Glow: Equatable {
        enum Kind: Equatable { case heal, potion, status }
        var kind: Kind
        var on: RollSide
        var progress: Double
    }
    var glow: Glow?

    /// The camera's shake after a crit or at a boss's change of phase (0…1).
    var shake: Double = 0
    /// The fight is lost (not a duel): the arena's lights dim.
    var defeated = false

    static let still = BattleArenaFrame()

    /// The frame of the moment the EventPlayer plays now (`moment` nil: nothing plays, or Reduce Motion), with the
    /// end of the fight from `screen`.
    static func make(moment: ArenaMoment?, screen: CombatScreen) -> BattleArenaFrame {
        var frame = BattleArenaFrame()
        if let outcome = screen.outcome, !screen.isPlaying {
            if outcome == .victory { frame.enemy.fallen = 1 }
            if outcome == .defeat { frame.hero.fallen = 1 }
            frame.defeated = outcome == .defeat && screen.encounter != .duel
        }
        guard let moment else { return frame }
        let t = moment.progress
        let impact = ArenaMoment.impactAt
        switch moment.event {
        case .strike(let trace) where trace.attacker != .system:
            let defender: RollSide = trace.attacker == .hero ? .enemy : .hero
            var a = frame.pose(of: trace.attacker), d = frame.pose(of: defender)
            if t < 0.18 {
                a.advance = -0.12 * ArenaMoment.ease(t / 0.18)
            } else if t < impact {
                let k = ArenaMoment.easeIn((t - 0.18) / (impact - 0.18))
                a.advance = -0.12 + 1.12 * k
                a.stride = (t - 0.18) / (impact - 0.18)
            } else if t < 0.6 {
                a.advance = 1
            } else {
                a.advance = 1 - ArenaMoment.ease((t - 0.6) / 0.4)
                a.stride = (t - 0.6) / 0.4
            }
            if t >= 0.2 && t < 0.7 { a.attack = (t - 0.2) / 0.5 }
            if t >= impact {
                let k = (t - impact) / (1 - impact), fade = 1 - k
                if trace.hit {
                    d.knock = fade
                    d.shake = sin(k * 46) * fade
                    d.hurt = (trace.crit ? 1 : 0.8) * fade
                } else {
                    d.dodge = sin(.pi * k)
                }
                if trace.hit && trace.crit { frame.shake = fade }
            }
            frame.set(trace.attacker, a)
            frame.set(defender, d)
            frame.slash = Slash(on: defender, progress: t, hit: trace.hit, crit: trace.crit)
        case .statusTick(let tick) where tick.side != .system:
            var p = frame.pose(of: tick.side)
            p.shake = sin(t * 40) * (1 - t) * 0.5
            p.hurt = 0.4 * (1 - t)
            frame.set(tick.side, p)
            frame.glow = Glow(kind: .status, on: tick.side, progress: t)
        case .heal(let side, _, _, _, _) where side != .system:
            frame.glow = Glow(kind: .heal, on: side, progress: t)
        case .potion:
            frame.glow = Glow(kind: .potion, on: .hero, progress: t)
        case .combatEnded(let outcome):
            if outcome == .victory { frame.enemy.fallen = max(frame.enemy.fallen, t) }
            if outcome == .defeat { frame.hero.fallen = max(frame.hero.fallen, t) }
        case .bossPhase:
            if t < 0.35 { frame.shake = 1 - t / 0.35 }
        default:
            break
        }
        return frame
    }

    func pose(of side: RollSide) -> BattleFighterPose { side == .hero ? hero : enemy }

    mutating func set(_ side: RollSide, _ pose: BattleFighterPose) {
        if side == .hero { hero = pose } else if side == .enemy { enemy = pose }
    }
}

/// Where the arena's camera stands so that both fighters stand in a given part of the view (F5-147): the knight's feet
/// at the left of `zone`, the enemy's at the right, the tallest figure fitting in its height. The camera looks down at
/// a fixed pitch; its vertical field of view is `fieldOfView`. The same numbers place the 2D numbers over the fighters.
struct BattleArenaCamera: Equatable {
    /// The fighters' places: the knight at −`half`, the enemy at +`half` on the x axis, feet on the dais at `floorY`.
    static let half: Float = 0.11
    static let floorY: Float = 0.01
    /// The tallest figure (a boss with its crown), with some air above it.
    static let tallest: CGFloat = 0.16
    static let fieldOfView: Float = 30
    static let pitch: Float = 0.17

    var position = SIMD3<Float>(0, 0.1, 0.45)
    var target = SIMD3<Float>(0, 0.05, 0)

    /// The feet of both fighters on screen and the scale (points per metre) for a view of `size` with the fighters in
    /// `zone` (both in the view's coordinates).
    struct Fit: Equatable {
        var hero: CGPoint
        var enemy: CGPoint
        var pointsPerMetre: CGFloat
    }

    static func fit(view size: CGSize, zone: CGRect) -> Fit {
        let byHeight = zone.height * 0.92 / tallest
        let byWidth = zone.width * 0.62 / CGFloat(2 * half)
        let ppm = max(min(byHeight, byWidth), 1)
        let feetY = zone.maxY - zone.height * 0.03
        let spread = ppm * CGFloat(half)
        return Fit(hero: CGPoint(x: zone.midX - spread, y: feetY), enemy: CGPoint(x: zone.midX + spread, y: feetY),
                   pointsPerMetre: ppm)
    }

    /// A camera in front of the dais, before the view's size is known.
    init() {}

    /// The camera for a view of `size` with the fighters in `zone`.
    init(view size: CGSize, zone: CGRect) {
        guard size.width > 1, size.height > 1, zone.width > 1, zone.height > 1 else { return }
        let fit = Self.fit(view: size, zone: zone)
        let ppm = Float(fit.pointsPerMetre)
        let tanHalf = tan(Self.fieldOfView * .pi / 180 / 2)
        // At this distance one metre in the plane of the fighters is `ppm` points high on screen.
        let distance = Float(size.height) / (2 * tanHalf * ppm)
        let forward = SIMD3<Float>(0, -sin(Self.pitch), -cos(Self.pitch))
        let up = SIMD3<Float>(0, cos(Self.pitch), -sin(Self.pitch))
        let feet = SIMD3<Float>(0, Self.floorY, 0)
        // The point in the middle of the view, in the plane of the fighters (screen y runs down, world y up).
        let midFeet = CGPoint(x: (fit.hero.x + fit.enemy.x) / 2, y: fit.hero.y)
        let right = Float(size.width / 2 - midFeet.x) / ppm
        let above = Float(midFeet.y - size.height / 2) / ppm
        target = feet + SIMD3<Float>(right, 0, 0) + up * above
        position = target - forward * distance
    }
}
