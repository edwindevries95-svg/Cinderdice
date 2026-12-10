import SwiftUI

/// The scene of the start screen (2026-12-10, F5-110): a dark-fantasy knight behind the gold die who strikes it with
/// his sword every few seconds. Bronze-black armour with gold filigree, a closed helm with a glowing visor slit, a teal
/// cape and plume. A strike leaves a trail; on impact there is a flash, a shock ring and a burst of sparks, the die
/// shakes and its core flares. Drawn with `Canvas`, no image files; with Reduce Motion the knight stands still, sword
/// raised.
struct KnightScene: View {
    /// The height of the view; the width follows from the design (420 × 360).
    var height: CGFloat = 320
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: reduceMotion)) { timeline in
            let time = timeline.date.timeIntervalSinceReferenceDate
            Canvas { context, size in
                KnightRenderer(time: time, animated: !reduceMotion).draw(in: &context, size: size)
            }
        }
        .frame(width: height * KnightRenderer.design.width / KnightRenderer.design.height, height: height)
        .accessibilityHidden(true)
    }
}

/// Pure drawing code in design coordinates (420 × 360, scaled to the view). Independent of the main actor.
nonisolated struct KnightRenderer {
    static let design = CGSize(width: 420, height: 360)

    let time: Double
    let animated: Bool

    // Fixed points of the design.
    private static let shoulder = CGPoint(x: 170, y: 130)        // pivot of the grip (middle of the shoulders)
    private static let leftShoulder = CGPoint(x: 146, y: 128)
    private static let rightShoulder = CGPoint(x: 194, y: 128)
    private static let dieCenter = CGPoint(x: 268, y: 250)
    private static let dieEdge: CGFloat = 66
    private static let bladeLength: CGFloat = 100
    // Poses: the grip in polar coordinates around `shoulder` and the direction of the blade (degrees, y down).
    private static let raised = (angle: -130.0, radius: 60.0, blade: -40.0)
    private static let strike = (angle: 39.8, radius: 54.7, blade: 37.6)

    // The strike cycle in seconds.
    private static let cycle = 4.0
    private static let windUpStart = 1.8, strikeStart = 2.25, impactAt = 2.42, holdEnd = 2.9

    func draw(in context: inout GraphicsContext, size: CGSize) {
        context.scaleBy(x: size.width / Self.design.width, y: size.height / Self.design.height)

        let phase = animated ? time.truncatingRemainder(dividingBy: Self.cycle) : 0
        let swing = Self.swing(at: phase)
        let impactAge: Double? = animated && phase >= Self.impactAt && phase < Self.impactAt + 0.9
            ? phase - Self.impactAt : nil
        let breath = animated ? CGFloat(sin(time * 2 * .pi / 3.6)) * 1.2 : 0
        let sway = animated ? time : 0

        drawBackdrop(in: context)
        drawCape(in: context, sway: sway)
        drawLegsAndSkirt(in: context)

        var upper = context
        upper.translateBy(x: 0, y: breath)
        drawTorso(in: upper)
        let (grip, blade) = Self.pose(swing)
        drawArms(in: upper, grip: grip)
        drawPauldrons(in: upper)
        drawPlume(in: upper, sway: sway)
        drawHelm(in: upper, flare: impactAge.map { exp(-4 * $0) } ?? 0)

        // The die, shaken by the impact.
        var dieCenter = Self.dieCenter
        var boost = 0.0
        if let age = impactAge {
            dieCenter.x += CGFloat(3 * exp(-7 * age) * sin(60 * age))
            dieCenter.y += CGFloat(5 * exp(-9 * age))
            boost = 1.2 * exp(-5 * age)
        }
        EmberDieRenderer(time: animated ? time : 0, edge: Self.dieEdge, center: dieCenter, boost: boost)
            .draw(in: &context, size: Self.design)

        // The sword after the die, so that the blade lands on it instead of disappearing behind it.
        if animated && phase >= Self.strikeStart && phase < Self.impactAt + 0.12 {
            drawTrail(in: upper, swing: swing)
        }
        drawSword(in: upper, grip: grip, direction: blade)

        if let age = impactAge {
            let (strikeGrip, strikeBlade) = Self.pose(1)
            let contact = Self.point(strikeGrip, strikeBlade, Self.bladeLength)
            drawImpact(in: context, at: contact, age: age)
        }
    }

    // MARK: Motion

    /// 0 = raised, 1 = struck; a little below 0 while winding up.
    private static func swing(at phase: Double) -> Double {
        func ease(_ x: Double) -> Double { x * x * (3 - 2 * x) }
        switch phase {
        case ..<windUpStart: return 0
        case ..<strikeStart: return -0.15 * ease((phase - windUpStart) / (strikeStart - windUpStart))
        case ..<impactAt:
            let x = (phase - strikeStart) / (impactAt - strikeStart)
            return -0.15 + 1.15 * x * x
        case ..<holdEnd: return 1 - 0.04 * sin((phase - impactAt) / (holdEnd - impactAt) * .pi)
        default: return 1 - ease((phase - holdEnd) / (cycle - holdEnd))
        }
    }

    /// The grip and the direction of the blade (degrees) for a swing value.
    private static func pose(_ swing: Double) -> (CGPoint, Double) {
        let angle = raised.angle + (strike.angle - raised.angle) * swing
        let radius = raised.radius + (strike.radius - raised.radius) * swing
        let blade = raised.blade + (strike.blade - raised.blade) * swing
        return (point(shoulder, angle, CGFloat(radius)), blade)
    }

    private static func point(_ origin: CGPoint, _ degrees: Double, _ length: CGFloat) -> CGPoint {
        let radians = degrees * .pi / 180
        return CGPoint(x: origin.x + length * CGFloat(cos(radians)), y: origin.y + length * CGFloat(sin(radians)))
    }

    // MARK: Parts

    private func drawBackdrop(in context: GraphicsContext) {
        // A faint warm light behind the knight and a shadow on the ground.
        context.fill(Path(ellipseIn: CGRect(x: 20, y: 0, width: 300, height: 320)),
                     with: .radialGradient(Gradient(colors: [Theme.emberHot.opacity(0.16), .clear]),
                                           center: CGPoint(x: 170, y: 150), startRadius: 0, endRadius: 160))
        var shadow = context
        shadow.addFilter(.blur(radius: 8))
        shadow.fill(Path(ellipseIn: CGRect(x: 60, y: 336, width: 290, height: 18)), with: .color(.black.opacity(0.6)))
    }

    private func drawCape(in context: GraphicsContext, sway: Double) {
        let s1 = CGFloat(sin(sway * 1.3)) * 8, s2 = CGFloat(sin(sway * 1.1 + 1)) * 6
        var cape = Path()
        cape.move(to: CGPoint(x: 140, y: 122))
        cape.addQuadCurve(to: CGPoint(x: 70 + s2, y: 190), control: CGPoint(x: 95, y: 128))
        cape.addQuadCurve(to: CGPoint(x: 28 + s1, y: 318), control: CGPoint(x: 38 + s2, y: 240))
        cape.addQuadCurve(to: CGPoint(x: 120, y: 340), control: CGPoint(x: 70 + s1, y: 350))
        cape.addQuadCurve(to: CGPoint(x: 242, y: 330), control: CGPoint(x: 180, y: 348))
        cape.addQuadCurve(to: CGPoint(x: 214, y: 200), control: CGPoint(x: 240, y: 268))
        cape.addQuadCurve(to: CGPoint(x: 200, y: 122), control: CGPoint(x: 216, y: 150))
        cape.closeSubpath()
        context.fill(cape, with: .linearGradient(Gradient(colors: [Self.rgb(0x2E7F8F), Self.rgb(0x164452),
                                                                   Self.rgb(0x0B2229)]),
                                                 startPoint: CGPoint(x: 60, y: 130), endPoint: CGPoint(x: 200, y: 330)))
        // Folds and a light edge.
        var folds = Path()
        folds.move(to: CGPoint(x: 120, y: 150)); folds.addQuadCurve(to: CGPoint(x: 70 + s1, y: 330),
                                                                    control: CGPoint(x: 80, y: 240))
        folds.move(to: CGPoint(x: 135, y: 170)); folds.addQuadCurve(to: CGPoint(x: 120, y: 338),
                                                                    control: CGPoint(x: 115, y: 260))
        context.stroke(folds, with: .color(Self.rgb(0x08191E).opacity(0.7)), lineWidth: 3)
        var edge = Path()
        edge.move(to: CGPoint(x: 140, y: 122))
        edge.addQuadCurve(to: CGPoint(x: 70 + s2, y: 190), control: CGPoint(x: 95, y: 128))
        edge.addQuadCurve(to: CGPoint(x: 28 + s1, y: 318), control: CGPoint(x: 38 + s2, y: 240))
        context.stroke(edge, with: .color(Self.rgb(0x6FC3CF).opacity(0.5)), lineWidth: 1.2)
        // Tassels along the hem.
        for index in 0..<10 {
            let t = CGFloat(index) / 9
            let x = 34 + s1 * (1 - t) + t * 200
            let y = 320 + t * 14 - t * t * 4
            var cord = Path()
            cord.move(to: CGPoint(x: x, y: y)); cord.addLine(to: CGPoint(x: x, y: y + 8))
            context.stroke(cord, with: .color(Self.rgb(0xB07A2A)), lineWidth: 1)
            context.fill(Path(ellipseIn: CGRect(x: x - 2.2, y: y + 7, width: 4.4, height: 7)),
                         with: .color(Self.rgb(0x8A5A2A)))
        }
    }

    private func drawLegsAndSkirt(in context: GraphicsContext) {
        let steel = Gradient(colors: [Self.rgb(0x5A5E66), Self.rgb(0x1C1E22)])
        let legs = [[Self.pt(150, 262), Self.pt(166, 262), Self.pt(164, 332), Self.pt(150, 332)],
                    [Self.pt(176, 262), Self.pt(192, 262), Self.pt(192, 332), Self.pt(178, 332)]]
        for leg in legs {
            context.fill(Self.polygon(leg), with: .linearGradient(steel, startPoint: leg[0], endPoint: leg[1]))
            let knee = CGRect(x: leg[0].x - 1, y: 288, width: 18, height: 11)
            context.fill(Path(ellipseIn: knee), with: .color(Self.rgb(0x3A3C42)))
            context.stroke(Path(ellipseIn: knee), with: .color(Self.gold.opacity(0.8)), lineWidth: 1)
        }
        // Pointed sabatons.
        let feet = [[Self.pt(148, 330), Self.pt(166, 330), Self.pt(167, 342), Self.pt(136, 345)],
                    [Self.pt(176, 330), Self.pt(194, 330), Self.pt(208, 345), Self.pt(177, 342)]]
        for foot in feet {
            context.fill(Self.polygon(foot), with: .color(Self.rgb(0x2A2C31)))
            context.stroke(Self.polygon(foot), with: .color(Self.rgb(0x7A7F88).opacity(0.6)), lineWidth: 0.8)
        }
        // Mail skirt with a fringe.
        let skirt = Self.polygon([CGPoint(x: 138, y: 212), CGPoint(x: 202, y: 212), CGPoint(x: 216, y: 272),
                                  CGPoint(x: 124, y: 272)])
        context.fill(skirt, with: .linearGradient(Gradient(colors: [Self.rgb(0x46484E), Self.rgb(0x18191C)]),
                                                  startPoint: Self.pt(170, 212), endPoint: Self.pt(170, 272)))
        var mail = Path()
        var y: CGFloat = 216
        while y < 270 {
            let inset = (y - 212) / 60 * 14
            var x: CGFloat = 140 - inset
            while x < 200 + inset {
                mail.addEllipse(in: CGRect(x: x, y: y, width: 2.2, height: 2.2))
                x += 4
            }
            y += 4
        }
        context.fill(mail, with: .color(Self.rgb(0x0E0F11).opacity(0.6)))
        var fringe = Path()
        var fx: CGFloat = 125
        while fx < 216 {
            fringe.move(to: CGPoint(x: fx, y: 271))
            fringe.addLine(to: CGPoint(x: fx + 0.6, y: 278))
            fx += 3
        }
        context.stroke(fringe, with: .color(Self.rgb(0xB07A2A)), lineWidth: 1.2)
        // Teal tabard with a gold lattice.
        let tabard = Self.polygon([CGPoint(x: 160, y: 214), CGPoint(x: 180, y: 214), CGPoint(x: 186, y: 284),
                                   CGPoint(x: 154, y: 284)])
        context.fill(tabard, with: .color(Self.rgb(0x1F6474)))
        var lattice = Path()
        var ly: CGFloat = 218
        while ly < 280 {
            lattice.move(to: CGPoint(x: 160, y: ly)); lattice.addLine(to: CGPoint(x: 170, y: ly + 7))
            lattice.addLine(to: CGPoint(x: 181, y: ly))
            ly += 9
        }
        context.stroke(lattice, with: .color(Self.gold.opacity(0.85)), lineWidth: 0.9)
        context.stroke(tabard, with: .color(Self.gold.opacity(0.6)), lineWidth: 0.8)
    }

    private func drawTorso(in context: GraphicsContext) {
        var plate = Path()
        plate.move(to: CGPoint(x: 140, y: 124))
        plate.addLine(to: CGPoint(x: 200, y: 124))
        plate.addQuadCurve(to: CGPoint(x: 192, y: 212), control: CGPoint(x: 212, y: 170))
        plate.addLine(to: CGPoint(x: 148, y: 212))
        plate.addQuadCurve(to: CGPoint(x: 140, y: 124), control: CGPoint(x: 128, y: 170))
        plate.closeSubpath()
        context.fill(plate, with: .linearGradient(Self.bronze, startPoint: CGPoint(x: 140, y: 124),
                                                  endPoint: CGPoint(x: 200, y: 212)))
        // Gold lines: a ridge, a collar arc, lines along the edges and an ember sigil in the middle of the chest.
        var filigree = Path()
        filigree.move(to: CGPoint(x: 170, y: 132)); filigree.addLine(to: CGPoint(x: 170, y: 160))
        filigree.move(to: CGPoint(x: 170, y: 184)); filigree.addLine(to: CGPoint(x: 170, y: 204))
        filigree.move(to: CGPoint(x: 146, y: 140)); filigree.addQuadCurve(to: CGPoint(x: 194, y: 140),
                                                                          control: CGPoint(x: 170, y: 156))
        for side: CGFloat in [-1, 1] {
            func q(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: 170 + side * x, y: y) }
            filigree.move(to: q(10, 172)); filigree.addQuadCurve(to: q(24, 146), control: q(24, 166))
            filigree.move(to: q(24, 152)); filigree.addQuadCurve(to: q(18, 206), control: q(30, 182))
        }
        let sigil = Self.polygon([CGPoint(x: 170, y: 160), CGPoint(x: 180, y: 172), CGPoint(x: 170, y: 184),
                                  CGPoint(x: 160, y: 172)])
        filigree.addPath(sigil)
        context.stroke(filigree, with: .color(Theme.emberHot.opacity(0.25)), lineWidth: 4)
        context.stroke(filigree, with: .color(Self.gold), lineWidth: 1.5)
        context.stroke(plate, with: .color(Self.gold.opacity(0.7)), lineWidth: 1.2)
        context.fill(Path(ellipseIn: CGRect(x: 163, y: 165, width: 14, height: 14)),
                     with: .radialGradient(Gradient(colors: [Theme.ember, Theme.emberHot.opacity(0.4), .clear]),
                                           center: CGPoint(x: 170, y: 172), startRadius: 0, endRadius: 7))
        // Belt with a buckle, and a pointed fauld below it.
        context.fill(Path(CGRect(x: 146, y: 205, width: 48, height: 9)), with: .color(Self.rgb(0x2A1A10)))
        context.stroke(Path(CGRect(x: 165, y: 205, width: 10, height: 9)), with: .color(Self.gold), lineWidth: 1.2)
        let fauld = Self.polygon([CGPoint(x: 150, y: 214), CGPoint(x: 190, y: 214), CGPoint(x: 185, y: 234),
                                  CGPoint(x: 170, y: 250), CGPoint(x: 155, y: 234)])
        context.fill(fauld, with: .linearGradient(Self.bronze, startPoint: CGPoint(x: 150, y: 214),
                                                  endPoint: CGPoint(x: 190, y: 250)))
        context.stroke(fauld, with: .color(Self.gold.opacity(0.85)), lineWidth: 1.2)
        // Scarf at the neck.
        context.fill(Path(ellipseIn: CGRect(x: 152, y: 112, width: 36, height: 16)),
                     with: .linearGradient(Gradient(colors: [Self.rgb(0xD8D2C4), Self.rgb(0x8E887C)]),
                                           startPoint: CGPoint(x: 152, y: 112), endPoint: CGPoint(x: 188, y: 128)))
    }

    /// Two-part arms: upper arm, elbow, forearm and gauntlet. The elbow follows from the shoulder and the grip (two-bone
    /// inverse kinematics) and always bends downwards.
    private func drawArms(in context: GraphicsContext, grip: CGPoint) {
        let upper: CGFloat = 38, lower: CGFloat = 38
        for shoulder in [Self.leftShoulder, Self.rightShoulder] {
            let dx = grip.x - shoulder.x, dy = grip.y - shoulder.y
            let distance = min(max(hypot(dx, dy), 1), upper + lower - 0.5)
            let cosine = (upper * upper + distance * distance - lower * lower) / (2 * upper * distance)
            let bend = acos(min(1, max(-1, Double(cosine))))
            let base = atan2(Double(dy), Double(dx))
            func elbow(_ sign: Double) -> CGPoint {
                CGPoint(x: shoulder.x + upper * CGFloat(cos(base + sign * bend)),
                        y: shoulder.y + upper * CGFloat(sin(base + sign * bend)))
            }
            let first = elbow(1), second = elbow(-1)
            let joint = first.y >= second.y ? first : second

            var arm = Path()
            arm.move(to: shoulder)
            arm.addLine(to: joint)
            arm.addLine(to: grip)
            context.stroke(arm, with: .color(Self.rgb(0x1C1916)),
                           style: StrokeStyle(lineWidth: 14, lineCap: .round, lineJoin: .round))
            context.stroke(arm, with: .color(Self.rgb(0x3A332B)),
                           style: StrokeStyle(lineWidth: 11, lineCap: .round, lineJoin: .round))
            context.stroke(arm, with: .color(Self.rgb(0x8A7A5E).opacity(0.45)),
                           style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
            // Elbow cop and a gold band on the vambrace.
            let cop = CGRect(x: joint.x - 7, y: joint.y - 7, width: 14, height: 14)
            context.fill(Path(ellipseIn: cop), with: .linearGradient(Self.bronze, startPoint: cop.origin,
                                                                     endPoint: CGPoint(x: cop.maxX, y: cop.maxY)))
            context.stroke(Path(ellipseIn: cop), with: .color(Self.gold), lineWidth: 1.1)
            let band = CGPoint(x: grip.x + (joint.x - grip.x) * 0.35, y: grip.y + (joint.y - grip.y) * 0.35)
            var cuff = Path()
            cuff.move(to: CGPoint(x: band.x, y: band.y))
            cuff.addLine(to: CGPoint(x: band.x + (joint.x - grip.x) * 0.12, y: band.y + (joint.y - grip.y) * 0.12))
            context.stroke(cuff, with: .color(Self.gold.opacity(0.85)), style: StrokeStyle(lineWidth: 12, lineCap: .butt))
        }
        let fist = CGRect(x: grip.x - 8, y: grip.y - 8, width: 16, height: 16)
        context.fill(Path(ellipseIn: fist), with: .color(Self.rgb(0x2E2924)))
        context.stroke(Path(ellipseIn: fist), with: .color(Self.gold), lineWidth: 1.2)
    }

    private func drawPauldrons(in context: GraphicsContext) {
        for (x, side) in [(CGFloat(136), CGFloat(-1)), (CGFloat(204), CGFloat(1))] {
            // A lame below, then the domed plate on top.
            let lame = CGRect(x: x - 20 + side * 3, y: 128, width: 40, height: 16)
            context.fill(Path(ellipseIn: lame), with: .linearGradient(Self.bronze, startPoint: lame.origin,
                                                                      endPoint: CGPoint(x: lame.maxX, y: lame.maxY)))
            context.stroke(Path(ellipseIn: lame), with: .color(Self.gold), lineWidth: 1.1)
            var dome = Path()
            dome.move(to: CGPoint(x: x - 25, y: 132))
            dome.addQuadCurve(to: CGPoint(x: x + 25, y: 132), control: CGPoint(x: x, y: 96))
            dome.addQuadCurve(to: CGPoint(x: x - 25, y: 132), control: CGPoint(x: x, y: 142))
            dome.closeSubpath()
            context.fill(dome, with: .linearGradient(Self.bronze, startPoint: CGPoint(x: x - 20, y: 108),
                                                     endPoint: CGPoint(x: x + 22, y: 138)))
            context.stroke(dome, with: .color(Self.gold), lineWidth: 1.4)
            // An embossed line and a highlight on the dome.
            var line = Path()
            line.move(to: CGPoint(x: x - 16, y: 128))
            line.addQuadCurve(to: CGPoint(x: x + 16, y: 128), control: CGPoint(x: x, y: 104))
            context.stroke(line, with: .color(Self.gold.opacity(0.8)), lineWidth: 1)
            var shine = Path()
            shine.move(to: CGPoint(x: x - 12 * side - 6, y: 116))
            shine.addQuadCurve(to: CGPoint(x: x + 4, y: 110), control: CGPoint(x: x - 4, y: 108))
            context.stroke(shine, with: .color(Self.rgb(0xFFE9A8).opacity(0.35)),
                           style: StrokeStyle(lineWidth: 2, lineCap: .round))
        }
    }

    private func drawPlume(in context: GraphicsContext, sway: Double) {
        let colors = [0x2C8FA3, 0x237A8C, 0x1B6676, 0x155463]
        for (index, color) in colors.enumerated() {
            let i = CGFloat(index), s = CGFloat(sin(sway * 1.7 + Double(index))) * 6
            var plume = Path()
            plume.move(to: CGPoint(x: 172, y: 58))
            plume.addCurve(to: CGPoint(x: 258 + s - i * 6, y: 104 + i * 12 + s),
                           control1: CGPoint(x: 200, y: 34 + i * 4), control2: CGPoint(x: 240 + s, y: 60 + i * 10))
            context.stroke(plume, with: .color(Self.rgb(UInt32(color))),
                           style: StrokeStyle(lineWidth: 10 - i * 2, lineCap: .round))
        }
    }

    private func drawHelm(in context: GraphicsContext, flare: Double) {
        var helm = Path()
        helm.move(to: CGPoint(x: 150, y: 112))
        helm.addLine(to: CGPoint(x: 150, y: 82))
        helm.addQuadCurve(to: CGPoint(x: 170, y: 56), control: CGPoint(x: 150, y: 58))
        helm.addQuadCurve(to: CGPoint(x: 190, y: 82), control: CGPoint(x: 190, y: 58))
        helm.addLine(to: CGPoint(x: 190, y: 112))
        helm.addQuadCurve(to: CGPoint(x: 150, y: 112), control: CGPoint(x: 170, y: 120))
        helm.closeSubpath()
        context.fill(helm, with: .linearGradient(Gradient(colors: [Self.rgb(0x9A9DA2), Self.rgb(0x4A4D52),
                                                                   Self.rgb(0x1E2023)]),
                                                 startPoint: CGPoint(x: 152, y: 60), endPoint: CGPoint(x: 192, y: 114)))
        var trim = Path()
        trim.move(to: CGPoint(x: 170, y: 57)); trim.addLine(to: CGPoint(x: 170, y: 86))
        trim.move(to: CGPoint(x: 150, y: 86)); trim.addQuadCurve(to: CGPoint(x: 190, y: 86),
                                                                 control: CGPoint(x: 170, y: 78))
        trim.move(to: CGPoint(x: 156, y: 70)); trim.addQuadCurve(to: CGPoint(x: 164, y: 80),
                                                                 control: CGPoint(x: 156, y: 78))
        trim.move(to: CGPoint(x: 184, y: 70)); trim.addQuadCurve(to: CGPoint(x: 176, y: 80),
                                                                 control: CGPoint(x: 184, y: 78))
        context.stroke(trim, with: .color(Self.gold), lineWidth: 1.4)
        context.stroke(helm, with: .color(Self.gold.opacity(0.6)), lineWidth: 1)
        // Visor slit with an ember glow inside; it flares on impact.
        var slit = Path()
        slit.move(to: CGPoint(x: 154, y: 94))
        slit.addQuadCurve(to: CGPoint(x: 186, y: 94), control: CGPoint(x: 170, y: 100))
        let glow = min(1, 0.65 + 0.35 * flare)
        context.stroke(slit, with: .color(Theme.emberHot.opacity(0.35 * glow)), lineWidth: 7 + 4 * CGFloat(flare))
        context.stroke(slit, with: .color(Self.rgb(0x0A0806)), lineWidth: 3.5)
        context.stroke(slit, with: .color(Theme.ember.opacity(glow)), lineWidth: 1.6)
        // Breathing holes.
        var holes = Path()
        for row in 0..<3 {
            for column in 0..<3 {
                holes.addEllipse(in: CGRect(x: 175 + CGFloat(column) * 4, y: 101 + CGFloat(row) * 3.5,
                                            width: 1.6, height: 1.6))
            }
        }
        context.fill(holes, with: .color(Self.rgb(0x0A0806)))
    }

    private func drawSword(in context: GraphicsContext, grip: CGPoint, direction: Double) {
        let radians = direction * .pi / 180
        let u = CGPoint(x: CGFloat(cos(radians)), y: CGFloat(sin(radians)))
        let n = CGPoint(x: -u.y, y: u.x)
        func at(_ along: CGFloat, _ across: CGFloat) -> CGPoint {
            CGPoint(x: grip.x + u.x * along + n.x * across, y: grip.y + u.y * along + n.y * across)
        }
        let length = Self.bladeLength
        // Handle and pommel behind the hands.
        var handle = Path()
        handle.move(to: at(-14, 0)); handle.addLine(to: at(8, 0))
        context.stroke(handle, with: .color(Self.rgb(0x3A2416)), style: StrokeStyle(lineWidth: 4, lineCap: .round))
        let pommel = at(-17, 0)
        context.fill(Path(ellipseIn: CGRect(x: pommel.x - 4, y: pommel.y - 4, width: 8, height: 8)),
                     with: .color(Self.gold))
        // Blade with a fuller.
        let blade = Self.polygon([at(9, 3.6), at(length - 12, 3.2), at(length, 0), at(length - 12, -3.2), at(9, -3.6)])
        context.fill(blade, with: .linearGradient(Gradient(colors: [Self.rgb(0xE6E9EC), Self.rgb(0x8A9098),
                                                                    Self.rgb(0x4A4F56)]),
                                                  startPoint: at(20, 3.6), endPoint: at(20, -3.6)))
        var fuller = Path()
        fuller.move(to: at(13, 0)); fuller.addLine(to: at(length - 22, 0))
        context.stroke(fuller, with: .color(Self.rgb(0x5A6068)), lineWidth: 1)
        // Crossguard with gold ends.
        var guardBar = Path()
        guardBar.move(to: at(9, 16)); guardBar.addLine(to: at(9, -16))
        context.stroke(guardBar, with: .color(Self.rgb(0x2A2622)), style: StrokeStyle(lineWidth: 5, lineCap: .round))
        for end in [at(9, 16), at(9, -16)] {
            context.fill(Path(ellipseIn: CGRect(x: end.x - 3, y: end.y - 3, width: 6, height: 6)),
                         with: .color(Self.gold))
        }
    }

    /// A pale arc behind the blade during the strike.
    private func drawTrail(in context: GraphicsContext, swing: Double) {
        var trail = Path()
        let (grip, _) = Self.pose(swing)
        trail.move(to: grip)
        var step = max(-0.15, swing - 0.45)
        while step <= swing {
            let (g, b) = Self.pose(step)
            trail.addLine(to: Self.point(g, b, Self.bladeLength))
            step += 0.05
        }
        trail.closeSubpath()
        context.fill(trail, with: .color(Self.rgb(0xF5E6C8).opacity(0.18)))
    }

    /// Flash, shock ring and sparks at the point of impact.
    private func drawImpact(in context: GraphicsContext, at contact: CGPoint, age: Double) {
        let fade = max(0, 1 - age / 0.7)
        let flash = CGFloat(10 + 60 * age)
        context.fill(Path(ellipseIn: CGRect(x: contact.x - flash, y: contact.y - flash, width: 2 * flash,
                                            height: 2 * flash)),
                     with: .radialGradient(Gradient(colors: [Color.white.opacity(fade * fade),
                                                             Theme.ember.opacity(0.7 * fade * fade), .clear]),
                                           center: contact, startRadius: 0, endRadius: flash))
        if age < 0.5 {
            let ring = CGFloat(8 + 90 * age)
            context.stroke(Path(ellipseIn: CGRect(x: contact.x - ring, y: contact.y - ring * 0.45, width: 2 * ring,
                                                  height: 0.9 * ring)),
                           with: .color(Theme.ember.opacity(0.5 * (1 - age / 0.5))), lineWidth: 1.5)
        }
        for index in 0..<20 {
            let seed = Self.noise(Double(index) * 1.37)
            let angle = (-170 + 160 * Self.noise(Double(index) + 0.3)) * .pi / 180
            let speed = 120 + 160 * seed
            let x = contact.x + CGFloat(cos(angle) * speed * age)
            let y = contact.y + CGFloat(sin(angle) * speed * age + 0.5 * 420 * age * age)
            let vx = cos(angle) * speed, vy = sin(angle) * speed + 420 * age
            var streak = Path()
            streak.move(to: CGPoint(x: x, y: y))
            streak.addLine(to: CGPoint(x: x - CGFloat(vx * 0.03), y: y - CGFloat(vy * 0.03)))
            context.stroke(streak, with: .color(Theme.ember.opacity(fade)), style: StrokeStyle(lineWidth: 1.6,
                                                                                                lineCap: .round))
        }
    }

    // MARK: Helpers

    private static let gold = rgb(0xD9A441)
    private static let bronze = Gradient(colors: [rgb(0x5A4626), rgb(0x2A2012), rgb(0x120D08)])

    private static func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

    private static func polygon(_ points: [CGPoint]) -> Path {
        var path = Path()
        path.addLines(points)
        path.closeSubpath()
        return path
    }

    private static func noise(_ value: Double) -> Double {
        let x = sin(value * 12.9898 + 78.233) * 43758.5453
        return x - x.rounded(.down)
    }

    private static func rgb(_ hex: UInt32) -> Color {
        Color(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
              blue: Double(hex & 0xFF) / 255)
    }
}
