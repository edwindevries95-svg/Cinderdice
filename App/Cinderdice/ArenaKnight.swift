import SwiftUI
import RealityKit
import simd
import AppKit

/// The pose of the arena's knight at one moment, worked out from the played events (`ArenaMoment.knightPose`).
struct ArenaKnightPose: Equatable {
    /// One swing of the legs (0…1) while it dashes at the enemy and walks back; 0 stands.
    var stride: Double = 0
    /// How far its sword stroke has played (0…1); nil for none.
    var strike: Double?
    /// The red flash of a hit it takes (0…1).
    var hurt: Double = 0
    /// How far it has fallen (0…1): it tips over backwards when the fight is lost.
    var fallen: Double = 0
    /// The slow breath of standing (−1…1); 0 with Reduce Motion.
    var breath: Double = 0

    static let still = ArenaKnightPose()
}

/// The hero in the arena (F5-142, user 2026-12-13: "ook in de battles graag het poppetje gebruiken dat ik stuurde"): the
/// same knight as on the board (`KnightRig`, the user's design) in a small RealityKit scene of its own, turned towards
/// the enemy and lit in the ember colours of the Ashen Order. It holds no clock: `apply(_:)` puts it in the pose of a
/// moment, and `ArenaView` works that pose out from the EventPlayer, so speed, Skip, Instant and Reduce Motion work as
/// for the rest of the arena.
@MainActor
final class ArenaKnightScene {
    let root = Entity()
    private let holder = Entity()
    private let knight = KnightRig()
    private let hurtLight = PointLight()
    /// The knight's look: towards the enemy on the right, turned three quarters to the viewer.
    private static let yaw: Float = 0.95

    init() {
        root.name = "ArenaKnight"
        knight.face(yaw: Self.yaw)
        holder.addChild(knight.root)
        root.addChild(holder)
        root.addChild(Self.makePlinth())
        buildLights()
        buildCamera()
        apply(.still)
    }

    func apply(_ pose: ArenaKnightPose) {
        knight.pose(stride: pose.stride, strike: pose.strike)
        // Falling: it tips over backwards (away from the enemy) around its heels.
        let fall = Float(min(max(pose.fallen, 0), 1))
        holder.orientation = simd_quatf(angle: fall * .pi * 0.45, axis: SIMD3<Float>(0, 0, 1))
        holder.position = SIMD3<Float>(-0.012 * fall, 0, 0)
        holder.scale = SIMD3<Float>(1, 1 + 0.012 * Float(pose.breath), 1)
        hurtLight.light.intensity = Float(min(max(pose.hurt, 0), 1)) * 900
    }

    private func buildLights() {
        let key = DirectionalLight()
        key.light.color = NSColor(red: 0.98, green: 0.86, blue: 0.70, alpha: 1)
        key.light.intensity = 2600
        key.look(at: SIMD3<Float>(0, 0.04, 0), from: SIMD3<Float>(-0.25, 0.35, 0.45), relativeTo: nil)
        root.addChild(key)

        let rim = PointLight()
        rim.light.color = NSColor(red: 0.52, green: 0.28, blue: 0.95, alpha: 1)
        rim.light.intensity = 700
        rim.light.attenuationRadius = 0.6
        rim.position = SIMD3<Float>(0.10, 0.12, -0.12)
        root.addChild(rim)

        // The hero's own glow, in the ember colour of the Ashen Order (as on the board).
        let glow = PointLight()
        glow.light.color = NSColor(red: 0.98, green: 0.55, blue: 0.20, alpha: 1)
        glow.light.intensity = 260
        glow.light.attenuationRadius = 0.35
        glow.position = SIMD3<Float>(0.02, 0.10, 0.08)
        root.addChild(glow)

        hurtLight.light.color = NSColor(red: 1.0, green: 0.18, blue: 0.12, alpha: 1)
        hurtLight.light.intensity = 0
        hurtLight.light.attenuationRadius = 0.4
        hurtLight.position = SIMD3<Float>(0.05, 0.06, 0.10)
        root.addChild(hurtLight)
    }

    private func buildCamera() {
        let camera = PerspectiveCamera()
        camera.camera.fieldOfViewInDegrees = 30
        let eye = SIMD3<Float>(0, 0.075, 0.23)
        camera.look(at: SIMD3<Float>(0, 0.042, 0), from: eye, relativeTo: nil)
        root.addChild(camera)
    }

    /// A low ember-lit disc under the knight's feet, so it stands on something.
    private static func makePlinth() -> Entity {
        let plinth = Entity()
        var stone = PhysicallyBasedMaterial()
        stone.baseColor = .init(tint: NSColor(red: 0.10, green: 0.09, blue: 0.11, alpha: 1))
        stone.roughness = .init(floatLiteral: 0.85)
        let disc = ModelEntity(mesh: .generateCylinder(height: 0.006, radius: 0.046), materials: [stone])
        disc.position = SIMD3<Float>(0, -0.003, 0)
        plinth.addChild(disc)
        var ember = UnlitMaterial(color: NSColor(red: 0.95, green: 0.45, blue: 0.14, alpha: 1))
        ember.blending = .transparent(opacity: .init(floatLiteral: 0.55))
        let ring = ModelEntity(mesh: .generateCylinder(height: 0.0015, radius: 0.049), materials: [ember])
        ring.position = SIMD3<Float>(0, -0.0045, 0)
        plinth.addChild(ring)
        return plinth
    }
}

/// The arena's knight in a `RealityView`, brought to `pose` whenever it changes; standing, it breathes slowly (not with
/// Reduce Motion).
struct ArenaKnightView: View {
    let pose: ArenaKnightPose
    let reduceMotion: Bool
    /// Built once, on first use: the arena redraws this view every frame of a fight, and a `@State` default value is
    /// evaluated at every redraw (only the first is kept), so the scene itself must not be that value.
    @State private var holder = SceneHolder()

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: reduceMotion)) { timeline in
            let t = reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate
            let shown = Self.breathing(pose, breath: sin(t * 2 * .pi / 3.4))
            RealityView { content in
                content.add(holder.scene.root)
            }
            .onAppear { holder.scene.apply(shown) }
            .onChange(of: shown) { _, new in holder.scene.apply(new) }
        }
        .accessibilityHidden(true)
    }

    @MainActor
    private final class SceneHolder {
        lazy var scene = ArenaKnightScene()
    }

    /// Breath only while it stands: not while it strikes, walks or has fallen.
    private static func breathing(_ pose: ArenaKnightPose, breath: Double) -> ArenaKnightPose {
        var shown = pose
        shown.breath = pose.strike == nil && pose.stride == 0 && pose.fallen == 0 ? breath : 0
        return shown
    }
}
