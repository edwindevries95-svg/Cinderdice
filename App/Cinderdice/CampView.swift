import SwiftUI
import CinderCore
import CinderSession

/// The camp (F5-111): the screen between the start screen and a run. A night camp around a crackling fire with five
/// buildings: Training Grounds, Forge, Appraiser, Companions and Codex. They belong to the meta progression of phase 7
/// and are locked ("Coming soon") until then. Below: the state of the current run, Continue, New run (with a
/// confirmation before a run is replaced, S-3) and Settings. In the chosen language; holds no game rules.
struct CampView: View {
    let model: AppModel
    let session: GameSession
    @State private var confirmReplace = false
    @State private var showSettings = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// A building and where it stands, as a fraction of the scene (x, y of the bottom middle).
    private struct Spot: Identifiable {
        let kind: CampBuilding.Kind, name: UIKey, x: CGFloat, y: CGFloat
        var id: UIKey { name }
    }

    private static let spots = [
        Spot(kind: .training, name: .campTraining, x: 0.13, y: 0.66),
        Spot(kind: .forge, name: .campForge, x: 0.30, y: 0.50),
        Spot(kind: .appraiser, name: .campAppraiser, x: 0.50, y: 0.40),
        Spot(kind: .companions, name: .campCompanions, x: 0.70, y: 0.50),
        Spot(kind: .codex, name: .campCodex, x: 0.87, y: 0.66),
    ]

    var body: some View {
        VStack(spacing: 0) {
            Text(model.text(.campTitle))
                .font(.system(size: 40, weight: .bold, design: .serif))
                .tracking(2)
                .foregroundStyle(LinearGradient(colors: [Theme.ember, Theme.emberHot], startPoint: .top,
                                                endPoint: .bottom))
                .shadow(color: Theme.emberHot.opacity(0.5), radius: 16)
                .padding(.top, 24)

            GeometryReader { proxy in
                ZStack {
                    TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: reduceMotion)) { timeline in
                        let time = reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate
                        Canvas { context, size in
                            CampRenderer(time: time).draw(in: &context, size: size)
                        }
                    }
                    ForEach(Self.spots) { spot in
                        building(spot.kind, name: spot.name)
                            .position(x: proxy.size.width * spot.x, y: proxy.size.height * spot.y - 70)
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Theme.ember.opacity(0.25), lineWidth: 1))
            .padding(.horizontal, 32)
            .padding(.vertical, 16)

            controls
                .padding(.bottom, 28)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(EmberBackground())
        .environment(\.colorScheme, .dark)
        .confirmationDialog(model.text(.replaceTitle), isPresented: $confirmReplace) {
            Button(model.text(.replaceConfirm), role: .destructive) { _ = model.newRun(replacing: true) }
            Button(model.text(.cancel), role: .cancel) {}
        } message: {
            Text(model.text(.replaceMessage))
        }
    }

    private func building(_ kind: CampBuilding.Kind, name: UIKey) -> some View {
        VStack(spacing: 4) {
            CampBuilding(kind: kind)
                .frame(width: 130, height: 110)
            Text(model.text(name))
                .font(.system(size: 15, weight: .semibold, design: .serif))
                .foregroundStyle(Theme.ember)
                .shadow(color: .black, radius: 3)
            Label(model.text(.campComingSoon), systemImage: "lock.fill")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Theme.ash.opacity(0.75))
        }
        .help(model.text(.campComingSoon))
        .accessibilityElement(children: .combine)
    }

    private var controls: some View {
        VStack(spacing: 16) {
            Group {
                if let run = session.run {
                    Text(model.text(UILine(.startRunInfo, UIMessages.runInfo(run))))
                        .foregroundStyle(Theme.ash)
                } else {
                    Text(model.text(.startNoRun))
                        .foregroundStyle(Theme.ash.opacity(0.7))
                }
            }
            .font(.system(size: 17, weight: .medium))

            if let problem = session.problem {
                Text(model.message(problem))
                    .foregroundStyle(Theme.warning)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 640)
            }

            HStack(spacing: 18) {
                Button(model.text(.startContinue)) { model.screen = .run }
                    .buttonStyle(EmberButtonStyle(prominent: session.run != nil))
                    .disabled(session.run == nil)
                    .keyboardShortcut(.defaultAction)
                Button(model.text(.startNewRun)) {
                    if model.newRun(replacing: false) == .needsConfirmation { confirmReplace = true }
                }
                .buttonStyle(EmberButtonStyle(prominent: session.run == nil))
                .keyboardShortcut("n", modifiers: .command)
                Button {
                    showSettings = true
                } label: {
                    Label(model.text(.settings), systemImage: "gearshape.fill")
                }
                .buttonStyle(EmberButtonStyle())
                .keyboardShortcut(",", modifiers: .command)
                .popover(isPresented: $showSettings, arrowEdge: .top) { SettingsPanel(model: model) }
            }
        }
    }
}

/// One building of the camp, drawn in 0...100 × 0...100 (bottom middle at 50, 100). Locked buildings have dark windows
/// with only a faint glow.
struct CampBuilding: View {
    enum Kind { case training, forge, appraiser, companions, codex }
    let kind: Kind

    var body: some View {
        Canvas { context, size in
            context.scaleBy(x: size.width / 100, y: size.height / 100)
            CampBuildingRenderer(kind: kind).draw(in: context)
        }
    }
}

nonisolated private struct CampBuildingRenderer {
    let kind: CampBuilding.Kind

    private static let wall = Gradient(colors: [rgb(0x2E221C), rgb(0x150F0C)])
    private static let roof = Gradient(colors: [rgb(0x3A2A20), rgb(0x1A120E)])
    private static let gold = rgb(0xD9A441)

    func draw(in context: GraphicsContext) {
        // Shadow on the ground.
        context.fill(Path(ellipseIn: CGRect(x: 8, y: 94, width: 84, height: 8)), with: .color(.black.opacity(0.55)))
        switch kind {
        case .training: drawTraining(context)
        case .forge: drawForge(context)
        case .appraiser: drawAppraiser(context)
        case .companions: drawCompanions(context)
        case .codex: drawCodex(context)
        }
    }

    /// A fenced yard with a straw dummy and a weapon rack.
    private func drawTraining(_ context: GraphicsContext) {
        var fence = Path()
        for x in stride(from: CGFloat(10), through: 90, by: 10) {
            fence.move(to: CGPoint(x: x, y: 98)); fence.addLine(to: CGPoint(x: x, y: 80))
        }
        fence.move(to: CGPoint(x: 8, y: 85)); fence.addLine(to: CGPoint(x: 92, y: 85))
        fence.move(to: CGPoint(x: 8, y: 92)); fence.addLine(to: CGPoint(x: 92, y: 92))
        context.stroke(fence, with: .color(Self.rgb(0x4A3424)), style: StrokeStyle(lineWidth: 2.4, lineCap: .round))
        // Dummy: a post, a cross bar and a straw body.
        var post = Path()
        post.move(to: CGPoint(x: 38, y: 96)); post.addLine(to: CGPoint(x: 38, y: 34))
        post.move(to: CGPoint(x: 24, y: 50)); post.addLine(to: CGPoint(x: 52, y: 50))
        context.stroke(post, with: .color(Self.rgb(0x5A3E28)), style: StrokeStyle(lineWidth: 4, lineCap: .round))
        context.fill(Path(ellipseIn: CGRect(x: 29, y: 46, width: 18, height: 30)), with: .color(Self.rgb(0x8A6A34)))
        context.fill(Path(ellipseIn: CGRect(x: 31, y: 28, width: 14, height: 14)), with: .color(Self.rgb(0x9A7A40)))
        context.stroke(Path(ellipseIn: CGRect(x: 29, y: 46, width: 18, height: 30)), with: .color(Self.gold.opacity(0.5)),
                       lineWidth: 0.8)
        // Rack with three blades.
        var rack = Path()
        rack.move(to: CGPoint(x: 60, y: 96)); rack.addLine(to: CGPoint(x: 60, y: 56))
        rack.move(to: CGPoint(x: 84, y: 96)); rack.addLine(to: CGPoint(x: 84, y: 56))
        rack.move(to: CGPoint(x: 58, y: 60)); rack.addLine(to: CGPoint(x: 86, y: 60))
        context.stroke(rack, with: .color(Self.rgb(0x4A3424)), style: StrokeStyle(lineWidth: 3, lineCap: .round))
        for x in [66, 72, 78] as [CGFloat] {
            var blade = Path()
            blade.move(to: CGPoint(x: x, y: 92)); blade.addLine(to: CGPoint(x: x, y: 52))
            context.stroke(blade, with: .color(Self.rgb(0xA8ADB4)), style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
            context.fill(Path(CGRect(x: x - 3, y: 80, width: 6, height: 1.6)), with: .color(Self.gold))
        }
    }

    /// A stone smithy with a chimney, a glowing door and an anvil in front.
    private func drawForge(_ context: GraphicsContext) {
        let body = polygon([(14, 98), (14, 52), (86, 52), (86, 98)])
        context.fill(body, with: .linearGradient(Self.wall, startPoint: CGPoint(x: 14, y: 52), endPoint: CGPoint(x: 86, y: 98)))
        let roof = polygon([(8, 54), (50, 26), (92, 54)])
        context.fill(roof, with: .linearGradient(Self.roof, startPoint: CGPoint(x: 50, y: 26), endPoint: CGPoint(x: 50, y: 54)))
        context.fill(Path(CGRect(x: 66, y: 18, width: 10, height: 24)), with: .color(Self.rgb(0x2A201A)))
        // Smoke from the chimney.
        for (index, y) in [12, 4].enumerated() {
            let r = CGFloat(5 + index * 2)
            context.fill(Path(ellipseIn: CGRect(x: 69 + CGFloat(index) * 4 - r, y: CGFloat(y) - r, width: 2 * r, height: 2 * r)),
                         with: .color(Self.rgb(0x3A3236).opacity(0.5)))
        }
        // Door: a dim glow, the forge is cold until phase 7.
        let door = Path(roundedRect: CGRect(x: 40, y: 70, width: 20, height: 28), cornerRadius: 9)
        context.fill(door, with: .linearGradient(Gradient(colors: [Theme.emberHot.opacity(0.45), Self.rgb(0x3A1A0C)]),
                                                 startPoint: CGPoint(x: 50, y: 98), endPoint: CGPoint(x: 50, y: 70)))
        context.stroke(body, with: .color(Self.gold.opacity(0.45)), lineWidth: 0.9)
        context.stroke(roof, with: .color(Self.gold.opacity(0.6)), lineWidth: 1.1)
        // Anvil.
        let anvil = polygon([(18, 88), (34, 88), (30, 92), (30, 97), (22, 97), (22, 92)])
        context.fill(anvil, with: .color(Self.rgb(0x5A5E66)))
    }

    /// A slender tower with a round window and a pointed roof.
    private func drawAppraiser(_ context: GraphicsContext) {
        let tower = polygon([(34, 98), (36, 34), (64, 34), (66, 98)])
        context.fill(tower, with: .linearGradient(Self.wall, startPoint: CGPoint(x: 34, y: 34), endPoint: CGPoint(x: 66, y: 98)))
        let roof = polygon([(30, 36), (50, 2), (70, 36)])
        context.fill(roof, with: .linearGradient(Self.roof, startPoint: CGPoint(x: 50, y: 2), endPoint: CGPoint(x: 50, y: 36)))
        context.stroke(tower, with: .color(Self.gold.opacity(0.45)), lineWidth: 0.9)
        context.stroke(roof, with: .color(Self.gold.opacity(0.6)), lineWidth: 1.1)
        let window = Path(ellipseIn: CGRect(x: 43, y: 46, width: 14, height: 14))
        context.fill(window, with: .color(Theme.emberHot.opacity(0.25)))
        context.stroke(window, with: .color(Self.gold), lineWidth: 1.2)
        var cross = Path()
        cross.move(to: CGPoint(x: 50, y: 46)); cross.addLine(to: CGPoint(x: 50, y: 60))
        cross.move(to: CGPoint(x: 43, y: 53)); cross.addLine(to: CGPoint(x: 57, y: 53))
        context.stroke(cross, with: .color(Self.gold.opacity(0.8)), lineWidth: 0.8)
        context.fill(Path(roundedRect: CGRect(x: 44, y: 80, width: 12, height: 18), cornerRadius: 6),
                     with: .color(Self.rgb(0x0E0A08)))
        // A small gold scale above the door: the appraiser's sign.
        var scale = Path()
        scale.move(to: CGPoint(x: 50, y: 66)); scale.addLine(to: CGPoint(x: 50, y: 76))
        scale.move(to: CGPoint(x: 43, y: 68)); scale.addLine(to: CGPoint(x: 57, y: 68))
        context.stroke(scale, with: .color(Self.gold), lineWidth: 1)
        context.fill(Path(ellipseIn: CGRect(x: 40, y: 70, width: 6, height: 3)), with: .color(Self.gold))
        context.fill(Path(ellipseIn: CGRect(x: 54, y: 70, width: 6, height: 3)), with: .color(Self.gold))
    }

    /// A large tent with an open flap and a banner.
    private func drawCompanions(_ context: GraphicsContext) {
        let tent = polygon([(8, 98), (50, 30), (92, 98)])
        context.fill(tent, with: .linearGradient(Gradient(colors: [Self.rgb(0x1F6474), Self.rgb(0x0D2A33)]),
                                                 startPoint: CGPoint(x: 30, y: 40), endPoint: CGPoint(x: 80, y: 98)))
        context.stroke(tent, with: .color(Self.gold.opacity(0.6)), lineWidth: 1.1)
        let flap = polygon([(50, 52), (38, 98), (62, 98)])
        context.fill(flap, with: .color(Self.rgb(0x08161B)))
        context.fill(Path(ellipseIn: CGRect(x: 44, y: 86, width: 12, height: 8)), with: .color(Theme.emberHot.opacity(0.25)))
        var seams = Path()
        seams.move(to: CGPoint(x: 50, y: 30)); seams.addLine(to: CGPoint(x: 24, y: 98))
        seams.move(to: CGPoint(x: 50, y: 30)); seams.addLine(to: CGPoint(x: 76, y: 98))
        context.stroke(seams, with: .color(Self.rgb(0x08161B).opacity(0.7)), lineWidth: 1)
        // Pole with a pennant.
        var pole = Path()
        pole.move(to: CGPoint(x: 50, y: 32)); pole.addLine(to: CGPoint(x: 50, y: 10))
        context.stroke(pole, with: .color(Self.rgb(0x5A3E28)), lineWidth: 1.6)
        context.fill(polygon([(50, 10), (66, 14), (50, 18)]), with: .color(Self.gold))
    }

    /// A small temple of knowledge with pillars and a glowing book sign.
    private func drawCodex(_ context: GraphicsContext) {
        let base = Path(CGRect(x: 12, y: 90, width: 76, height: 8))
        context.fill(base, with: .color(Self.rgb(0x2A221E)))
        let roof = polygon([(8, 44), (50, 20), (92, 44)])
        context.fill(roof, with: .linearGradient(Self.roof, startPoint: CGPoint(x: 50, y: 20), endPoint: CGPoint(x: 50, y: 44)))
        context.fill(Path(CGRect(x: 12, y: 44, width: 76, height: 6)), with: .color(Self.rgb(0x2E241E)))
        context.fill(Path(CGRect(x: 24, y: 50, width: 52, height: 40)), with: .color(Self.rgb(0x0E0A08)))
        for x in [16, 32, 62, 78] as [CGFloat] {
            let pillar = Path(CGRect(x: x, y: 50, width: 7, height: 40))
            context.fill(pillar, with: .linearGradient(Gradient(colors: [Self.rgb(0x6A5E54), Self.rgb(0x2E2620)]),
                                                       startPoint: CGPoint(x: x, y: 50), endPoint: CGPoint(x: x + 7, y: 50)))
        }
        context.stroke(roof, with: .color(Self.gold.opacity(0.6)), lineWidth: 1.1)
        // Open book.
        var book = Path()
        book.move(to: CGPoint(x: 41, y: 66)); book.addQuadCurve(to: CGPoint(x: 50, y: 68), control: CGPoint(x: 46, y: 64))
        book.addQuadCurve(to: CGPoint(x: 59, y: 66), control: CGPoint(x: 54, y: 64))
        book.addLine(to: CGPoint(x: 59, y: 76)); book.addQuadCurve(to: CGPoint(x: 50, y: 78), control: CGPoint(x: 54, y: 74))
        book.addQuadCurve(to: CGPoint(x: 41, y: 76), control: CGPoint(x: 46, y: 74))
        book.closeSubpath()
        context.fill(book, with: .color(Theme.ember.opacity(0.35)))
        context.stroke(book, with: .color(Self.gold), lineWidth: 0.9)
    }

    private func polygon(_ points: [(CGFloat, CGFloat)]) -> Path {
        var path = Path()
        path.addLines(points.map { CGPoint(x: $0.0, y: $0.1) })
        path.closeSubpath()
        return path
    }

    private static func rgb(_ hex: UInt32) -> Color {
        Color(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
              blue: Double(hex & 0xFF) / 255)
    }
}

/// The night behind the camp: sky with stars, mountains, the ground and a crackling fire in the middle.
nonisolated private struct CampRenderer {
    let time: Double

    func draw(in context: inout GraphicsContext, size: CGSize) {
        let w = size.width, h = size.height
        let horizon = h * 0.58
        // Sky.
        context.fill(Path(CGRect(origin: .zero, size: size)),
                     with: .linearGradient(Gradient(colors: [Self.rgb(0x07070C), Self.rgb(0x150E14), Self.rgb(0x2A140C)]),
                                           startPoint: .zero, endPoint: CGPoint(x: 0, y: horizon)))
        // Stars that twinkle.
        for index in 0..<70 {
            let x = CGFloat(Self.noise(Double(index))) * w
            let y = CGFloat(Self.noise(Double(index) + 0.31)) * horizon * 0.8
            let twinkle = 0.45 + 0.55 * (0.5 + 0.5 * sin(time * (1 + Self.noise(Double(index) + 0.7) * 2) + Double(index)))
            let r = 0.6 + 1.1 * CGFloat(Self.noise(Double(index) + 0.53))
            context.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)),
                         with: .color(Self.rgb(0xF3E7D0).opacity(0.7 * twinkle)))
        }
        // A pale moon.
        let moon = CGRect(x: w * 0.82, y: h * 0.07, width: 38, height: 38)
        context.fill(Path(ellipseIn: moon.insetBy(dx: -24, dy: -24)),
                     with: .radialGradient(Gradient(colors: [Self.rgb(0xE8DCC4).opacity(0.18), .clear]),
                                           center: CGPoint(x: moon.midX, y: moon.midY), startRadius: 0, endRadius: 43))
        context.fill(Path(ellipseIn: moon), with: .color(Self.rgb(0xE8DCC4).opacity(0.85)))
        context.fill(Path(ellipseIn: moon.offsetBy(dx: 9, dy: -4)), with: .color(Self.rgb(0x0B0A10)))
        // Two ranges of mountains.
        for (layer, color) in [(0, 0x1A1016), (1, 0x110B0D)] {
            var range = Path()
            range.move(to: CGPoint(x: 0, y: horizon))
            let peaks = 9 + layer * 3
            for index in 0...peaks {
                let x = w * CGFloat(index) / CGFloat(peaks)
                let height = CGFloat(Self.noise(Double(index) + Double(layer) * 10)) * h * (0.16 - 0.05 * CGFloat(layer))
                range.addLine(to: CGPoint(x: x, y: horizon - height - h * 0.03 * CGFloat(1 - layer)))
            }
            range.addLine(to: CGPoint(x: w, y: horizon))
            range.closeSubpath()
            context.fill(range, with: .color(Self.rgb(UInt32(color))))
        }
        // Ground.
        context.fill(Path(CGRect(x: 0, y: horizon, width: w, height: h - horizon)),
                     with: .linearGradient(Gradient(colors: [Self.rgb(0x140C09), Self.rgb(0x0A0706)]),
                                           startPoint: CGPoint(x: 0, y: horizon), endPoint: CGPoint(x: 0, y: h)))
        drawFire(in: context, at: CGPoint(x: w * 0.5, y: h * 0.8), scale: min(w, h) / 420)
    }

    /// Logs, three layers of flickering flames, a pool of light and rising sparks.
    private func drawFire(in context: GraphicsContext, at base: CGPoint, scale: CGFloat) {
        let flicker = 0.85 + 0.15 * sin(time * 9) * sin(time * 5.3)
        let light = 220 * scale
        context.fill(Path(ellipseIn: CGRect(x: base.x - light, y: base.y - light * 0.45, width: 2 * light,
                                            height: light * 0.9)),
                     with: .radialGradient(Gradient(colors: [Theme.emberHot.opacity(0.32 * flicker), .clear]),
                                           center: base, startRadius: 0, endRadius: light))
        // Stones around the fire and two crossed logs.
        for index in 0..<9 {
            let angle = Double(index) / 9 * 2 * .pi
            let p = CGPoint(x: base.x + CGFloat(cos(angle)) * 34 * scale, y: base.y + CGFloat(sin(angle)) * 10 * scale)
            context.fill(Path(ellipseIn: CGRect(x: p.x - 6 * scale, y: p.y - 4 * scale, width: 12 * scale,
                                                height: 8 * scale)), with: .color(Self.rgb(0x2E2622)))
        }
        for (dx, dy) in [(-1.0, 1.0), (1.0, 1.0)] {
            var log = Path()
            log.move(to: CGPoint(x: base.x - CGFloat(dx) * 26 * scale, y: base.y + CGFloat(dy) * 2 * scale))
            log.addLine(to: CGPoint(x: base.x + CGFloat(dx) * 22 * scale, y: base.y - 8 * scale))
            context.stroke(log, with: .color(Self.rgb(0x3A2416)), style: StrokeStyle(lineWidth: 7 * scale, lineCap: .round))
        }
        // Flames: outer red, middle orange, inner yellow.
        let layers: [(CGFloat, CGFloat, Color)] = [(30, 70, Self.rgb(0xB4381C)), (22, 54, Theme.emberHot),
                                                   (12, 34, Self.rgb(0xFFD98A))]
        for (index, layer) in layers.enumerated() {
            let sway = CGFloat(sin(time * (6 + Double(index)) + Double(index))) * 6 * scale
            let tall = layer.1 * scale * CGFloat(flicker)
            let half = layer.0 * scale
            var flame = Path()
            flame.move(to: CGPoint(x: base.x - half, y: base.y - 4 * scale))
            flame.addQuadCurve(to: CGPoint(x: base.x + sway, y: base.y - tall),
                               control: CGPoint(x: base.x - half * 0.9, y: base.y - tall * 0.55))
            flame.addQuadCurve(to: CGPoint(x: base.x + half, y: base.y - 4 * scale),
                               control: CGPoint(x: base.x + half * 0.9 + sway * 0.5, y: base.y - tall * 0.5))
            flame.closeSubpath()
            context.fill(flame, with: .color(layer.2.opacity(0.9)))
        }
        // Sparks.
        for index in 0..<14 {
            let period = 1.6 + 1.4 * Self.noise(Double(index) + 0.4)
            let phase = (time / period + Self.noise(Double(index))).truncatingRemainder(dividingBy: 1)
            let x = base.x + CGFloat(Self.noise(Double(index) + 0.2) - 0.5) * 40 * scale
                + CGFloat(sin(time * 2 + Double(index))) * 8 * scale
            let y = base.y - 30 * scale - CGFloat(phase) * 140 * scale
            let r = (0.8 + CGFloat(Self.noise(Double(index) + 0.9))) * scale
            context.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)),
                         with: .color(Theme.ember.opacity(sin(phase * .pi) * 0.9)))
        }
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
