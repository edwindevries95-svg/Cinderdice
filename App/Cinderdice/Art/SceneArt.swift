import SwiftUI
import CinderCore
import CinderSession

/// The scene of an event card (P2-4 §5, F5-119): each kind of moment has its own backdrop and vignette, drawn in code
/// and replaceable by an image named `art_scene_<name>` (backdrop) or `art_scene_<name>_vignette`. Presentation only:
/// which scene shows follows from the panel's kind and its tile, never from rules.
nonisolated enum SceneKind: String, Sendable {
    case shop, nightMarket, doom, omen, blessing, reward, crucible, twentyOne, plain

    static func of(_ kind: RunPanel.Kind, tile: ContentID?) -> SceneKind {
        switch kind {
        case .shop: return tile?.rawValue == "tile.night_market" ? .nightMarket : .shop
        case .event:
            switch tile.map(TileArt.family) {
            case .doom?: return .doom
            case .fortune?: return .omen
            default: return .plain
            }
        case .blessing: return .blessing
        case .reward, .victory: return .reward
        case .crucible: return .crucible
        case .twentyOne: return .twentyOne
        default: return .plain
        }
    }

    var assetName: String { "art_scene_" + rawValue }

    /// The colour of the scene's light: the lanterns, the tablet's rim, the candles …
    var light: Color {
        switch self {
        case .shop: return Theme.gold
        case .nightMarket: return Color(red: 0x9C / 255, green: 0xB4 / 255, blue: 0xF0 / 255)
        case .doom: return Theme.violet
        case .omen: return Theme.goldHighlight
        case .blessing: return Color(red: 1, green: 0.86, blue: 0.55)
        case .reward: return Theme.goldHighlight
        case .crucible: return Theme.emberHot
        case .twentyOne: return Color(red: 0x6E / 255, green: 0xC8 / 255, blue: 0x9A / 255)
        case .plain: return Theme.gold
        }
    }

    /// The ground of the card.
    var ground: (top: Color, bottom: Color) {
        switch self {
        case .nightMarket: return (Color(red: 0x16 / 255, green: 0x18 / 255, blue: 0x2E / 255), Color(red: 0x08 / 255, green: 0x08 / 255, blue: 0x14 / 255))
        case .doom: return (Color(red: 0x1C / 255, green: 0x14 / 255, blue: 0x24 / 255), Theme.obsidian)
        case .omen: return (Theme.stone, Theme.anthracite)
        case .twentyOne: return (Color(red: 0x0E / 255, green: 0x26 / 255, blue: 0x1C / 255), Color(red: 0x05 / 255, green: 0x10 / 255, blue: 0x0B / 255))
        case .crucible: return (Color(red: 0x24 / 255, green: 0x15 / 255, blue: 0x0E / 255), Theme.obsidian)
        default: return (Theme.anthracite, Theme.obsidian)
        }
    }
}

/// The backdrop of the card: its ground, the scene's dressing, a gold rim with a brass inner line, and the scene's light
/// falling on the board beneath it.
struct SceneBackdrop: View {
    let scene: SceneKind
    let accent: Color

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        ZStack {
            Ellipse()
                .fill(RadialGradient(colors: [scene.light.opacity(0.32), .clear], center: .center, startRadius: 0, endRadius: 260))
                .scaleEffect(x: 1.25, y: 0.5)
                .offset(y: 160)
                .blur(radius: 20)
                .allowsHitTesting(false)
            // A violet glow round the card, as of the light under the dome (F5-122).
            shape.fill(Theme.violet.opacity(0.001))
                .shadow(color: Theme.violet.opacity(0.45), radius: 22)
                .allowsHitTesting(false)
            ArtSlot(scene.assetName, contentMode: .fill) {
                Canvas { context, size in
                    SceneBackdropRenderer(scene: scene).draw(in: &context, size: size)
                }
            }
            .clipShape(shape)
            .shadow(color: .black.opacity(0.85), radius: 20, y: 12)
            shape.strokeBorder(LinearGradient(colors: [Theme.goldHighlight.opacity(0.9), Theme.gold.opacity(0.6), Theme.goldDeep],
                                              startPoint: .top, endPoint: .bottom), lineWidth: 1.4)
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Theme.violet.opacity(0.45), lineWidth: 0.8)
                .padding(5)
            // Gold filigree in the corners (F5-122).
            CardCorners()
                .allowsHitTesting(false)
            // The band in the colour of the tile.
            Capsule().fill(accent).frame(height: 3).padding(.horizontal, 26)
                .shadow(color: accent.opacity(0.9), radius: 5)
                .frame(maxHeight: .infinity, alignment: .top)
                .offset(y: 1)
        }
    }
}

/// Gold filigree in the four corners of a card (F5-122): a double L with a curl and a small diamond at the bend.
private struct CardCorners: View {
    var body: some View {
        Canvas { context, size in
            let inset: CGFloat = 9, arm: CGFloat = 26
            let corners: [(CGPoint, CGFloat, CGFloat)] = [
                (CGPoint(x: inset, y: inset), 1, 1), (CGPoint(x: size.width - inset, y: inset), -1, 1),
                (CGPoint(x: inset, y: size.height - inset), 1, -1), (CGPoint(x: size.width - inset, y: size.height - inset), -1, -1),
            ]
            for (c, dx, dy) in corners {
                var path = Path()
                path.move(to: CGPoint(x: c.x + dx * arm, y: c.y))
                path.addLine(to: c)
                path.addLine(to: CGPoint(x: c.x, y: c.y + dy * arm))
                // A curl inside the bend.
                path.move(to: CGPoint(x: c.x + dx * arm * 0.6, y: c.y + dy * 5))
                path.addQuadCurve(to: CGPoint(x: c.x + dx * 5, y: c.y + dy * arm * 0.6),
                                  control: CGPoint(x: c.x + dx * 5, y: c.y + dy * 5))
                context.stroke(path, with: .color(Theme.gold.opacity(0.8)), lineWidth: 1.2)
                var diamond = Path()
                let d: CGFloat = 3.5
                diamond.addLines([CGPoint(x: c.x, y: c.y - d), CGPoint(x: c.x + d, y: c.y), CGPoint(x: c.x, y: c.y + d),
                                  CGPoint(x: c.x - d, y: c.y)])
                diamond.closeSubpath()
                context.fill(diamond, with: .color(Theme.goldHighlight))
            }
        }
        .accessibilityHidden(true)
    }
}

nonisolated struct SceneBackdropRenderer {
    let scene: SceneKind

    func draw(in context: inout GraphicsContext, size: CGSize) {
        let whole = CGRect(origin: .zero, size: size)
        context.fill(Path(whole), with: .linearGradient(Gradient(colors: [scene.ground.top, scene.ground.bottom]),
                                                        startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
        StoneGrainRenderer(opacity: 0.045).draw(in: &context, size: size)
        let w = size.width, h = size.height
        switch scene {
        case .shop:
            // A leather awning along the top with brass hooks.
            var awning = Path()
            awning.move(to: .zero)
            awning.addLine(to: CGPoint(x: w, y: 0))
            awning.addLine(to: CGPoint(x: w, y: 26))
            let scallops = max(6, Int(w / 46))
            for k in stride(from: scallops, through: 0, by: -1) {
                let x = w * CGFloat(k) / CGFloat(scallops)
                awning.addQuadCurve(to: CGPoint(x: x, y: 26), control: CGPoint(x: x + w / CGFloat(scallops) / 2, y: 40))
            }
            awning.closeSubpath()
            context.fill(awning, with: .linearGradient(Gradient(colors: [Theme.leather, Theme.leatherDark]),
                                                       startPoint: .zero, endPoint: CGPoint(x: 0, y: 40)))
            context.stroke(awning, with: .color(Theme.brass.opacity(0.5)), style: StrokeStyle(lineWidth: 0.8, dash: [3, 3]))
        case .nightMarket:
            // Stars, and lanterns on a string along the top.
            for index in 0..<46 {
                let i = Double(index)
                let p = CGPoint(x: StoneGrainRenderer.noise(i * 9.1 + 0.2) * w, y: StoneGrainRenderer.noise(i * 4.7 + 0.9) * h * 0.55)
                let r = 0.6 + StoneGrainRenderer.noise(i * 2.3) * 1.2
                context.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r)),
                             with: .color(.white.opacity(0.25 + 0.4 * StoneGrainRenderer.noise(i * 1.7))))
            }
            var string = Path()
            string.move(to: CGPoint(x: 0, y: 14))
            string.addQuadCurve(to: CGPoint(x: w, y: 14), control: CGPoint(x: w / 2, y: 46))
            context.stroke(string, with: .color(Theme.brass.opacity(0.6)), lineWidth: 1)
            for k in 1..<6 {
                let t = CGFloat(k) / 6
                let x = w * t, y = 14 + 4 * 16 * t * (1 - t)
                context.fill(Path(ellipseIn: CGRect(x: x - 26, y: y - 14, width: 52, height: 52)),
                             with: .radialGradient(Gradient(colors: [Color(red: 1, green: 0.78, blue: 0.4).opacity(0.35), .clear]),
                                                   center: CGPoint(x: x, y: y + 12), startRadius: 0, endRadius: 26))
                context.fill(Path(roundedRect: CGRect(x: x - 6, y: y + 4, width: 12, height: 16), cornerRadius: 4),
                             with: .color(Color(red: 1, green: 0.74, blue: 0.36)))
                context.stroke(Path(roundedRect: CGRect(x: x - 6, y: y + 4, width: 12, height: 16), cornerRadius: 4),
                               with: .color(Theme.goldDeep), lineWidth: 1)
            }
        case .doom, .omen:
            // A stone tablet: a raised inner field, its rim cracked and violet (doom) or radiant gold (omen).
            let tablet = Path(roundedRect: whole.insetBy(dx: 14, dy: 14), cornerRadius: 10)
            context.stroke(tablet, with: .color(scene.light.opacity(0.55)), lineWidth: 2)
            context.fill(Path(whole), with: .radialGradient(Gradient(colors: [scene.light.opacity(scene == .omen ? 0.16 : 0.12), .clear]),
                                                            center: CGPoint(x: w / 2, y: 70), startRadius: 0, endRadius: max(w, h) * 0.6))
            if scene == .doom {
                for crack in 0..<5 {
                    let c = Double(crack)
                    var path = Path()
                    let edge = crack % 2 == 0
                    var p = CGPoint(x: edge ? 14 : w - 14, y: 30 + StoneGrainRenderer.noise(c * 5.1) * (h - 60))
                    path.move(to: p)
                    for step in 0..<5 {
                        let s = Double(step)
                        p.x += (edge ? 1 : -1) * CGFloat(8 + StoneGrainRenderer.noise(c * 3 + s) * 16)
                        p.y += CGFloat(StoneGrainRenderer.noise(c * 7 + s * 1.3) * 22 - 11)
                        path.addLine(to: p)
                    }
                    context.stroke(path, with: .color(scene.light.opacity(0.55)), lineWidth: 1)
                }
            } else {
                for ray in 0..<16 {
                    let a = Double(ray) / 16 * 2 * .pi
                    var path = Path()
                    path.move(to: CGPoint(x: w / 2 + cos(a) * 40, y: 62 + sin(a) * 40))
                    path.addLine(to: CGPoint(x: w / 2 + cos(a) * 110, y: 62 + sin(a) * 110))
                    context.stroke(path, with: .color(scene.light.opacity(0.07)), lineWidth: 3)
                }
            }
        case .blessing:
            // Three candle niches in the back wall, their light warm on the stone.
            for k in 0..<3 {
                let x = w * (0.2 + 0.3 * CGFloat(k))
                var niche = Path()
                niche.addRoundedRect(in: CGRect(x: x - 22, y: 18, width: 44, height: 70), cornerSize: CGSize(width: 22, height: 22))
                context.fill(niche, with: .color(Color.black.opacity(0.45)))
                context.fill(Path(ellipseIn: CGRect(x: x - 50, y: 10, width: 100, height: 100)),
                             with: .radialGradient(Gradient(colors: [scene.light.opacity(0.22), .clear]),
                                                   center: CGPoint(x: x, y: 50), startRadius: 0, endRadius: 50))
            }
        case .reward:
            context.fill(Path(whole), with: .radialGradient(Gradient(colors: [Theme.gold.opacity(0.18), .clear]),
                                                            center: CGPoint(x: w / 2, y: 60), startRadius: 0, endRadius: max(w, h) * 0.55))
        case .crucible:
            context.fill(Path(whole), with: .radialGradient(Gradient(colors: [Theme.emberHot.opacity(0.26), .clear]),
                                                            center: CGPoint(x: w / 2, y: h), startRadius: 0, endRadius: max(w, h) * 0.7))
            // The workbench: dark planks along the bottom.
            for plank in 0..<3 {
                let y = h - 18 - CGFloat(plank) * 12
                context.stroke(Path { $0.move(to: CGPoint(x: 10, y: y)); $0.addLine(to: CGPoint(x: w - 10, y: y)) },
                               with: .color(Color.black.opacity(0.35)), lineWidth: 1)
            }
        case .twentyOne:
            // The green baize of the crypt's table, with a gold oval.
            let oval = Path(ellipseIn: whole.insetBy(dx: 26, dy: h * 0.18))
            context.stroke(oval, with: .color(Theme.gold.opacity(0.3)), lineWidth: 1.2)
            context.fill(Path(whole), with: .radialGradient(Gradient(colors: [scene.light.opacity(0.12), .clear]),
                                                            center: CGPoint(x: w / 2, y: h / 2), startRadius: 0, endRadius: max(w, h) * 0.6))
        case .plain:
            break
        }
        // Dark edges.
        context.fill(Path(whole), with: .radialGradient(Gradient(colors: [.clear, .clear, Color.black.opacity(0.45)]),
                                                        center: CGPoint(x: w / 2, y: h / 2), startRadius: 0, endRadius: max(w, h) * 0.75))
    }
}

/// The vignette at the head of the card: the scene's own small picture (candles, an open chest, anvil and crucible, a
/// tablet's eye, lanterns, a hanging purse, the crypt's cards), with the tile's glyph where a scene has none.
struct SceneVignette: View {
    let scene: SceneKind
    let glyph: Glyph
    let accent: Color
    var size: CGFloat = 64

    var body: some View {
        ArtSlot(scene.assetName + "_vignette") {
            ZStack {
                Circle()
                    .fill(RadialGradient(colors: [Theme.stoneLight, Theme.obsidian], center: .topLeading, startRadius: 2,
                                         endRadius: size))
                Circle().fill(RadialGradient(colors: [scene.light.opacity(0.35), .clear], center: .center, startRadius: 0,
                                             endRadius: size * 0.5))
                Canvas { context, canvasSize in
                    SceneVignetteRenderer(scene: scene).draw(in: &context, size: canvasSize)
                }
                .padding(size * 0.14)
                if !SceneVignetteRenderer.draws(scene) {
                    GlyphView(glyph: glyph, color: accent, weight: 2)
                        .padding(size * 0.25)
                }
                Circle().strokeBorder(Theme.goldGradient, lineWidth: 2)
                Circle().strokeBorder(accent.opacity(0.6), lineWidth: 1).padding(5)
            }
        }
        .frame(width: size, height: size)
        .shadow(color: scene.light.opacity(0.45), radius: 10)
        .accessibilityHidden(true)
    }
}

nonisolated struct SceneVignetteRenderer {
    let scene: SceneKind

    static func draws(_ scene: SceneKind) -> Bool {
        switch scene {
        case .blessing, .reward, .crucible, .twentyOne, .nightMarket: return true
        default: return false
        }
    }

    func draw(in context: inout GraphicsContext, size: CGSize) {
        let w = size.width, h = size.height
        let gold = Theme.gold, light = scene.light
        switch scene {
        case .blessing:
            // Three candles, the middle one tallest.
            for (k, height) in [(0, 0.38), (1, 0.52), (2, 0.38)] {
                let x = w * (0.26 + 0.24 * CGFloat(k)), top = h * (0.9 - height)
                context.fill(Path(roundedRect: CGRect(x: x - w * 0.06, y: top, width: w * 0.12, height: h * 0.9 - top), cornerRadius: 2),
                             with: .linearGradient(Gradient(colors: [Color(red: 0.95, green: 0.9, blue: 0.78), Color(red: 0.7, green: 0.62, blue: 0.5)]),
                                                   startPoint: CGPoint(x: x - w * 0.06, y: 0), endPoint: CGPoint(x: x + w * 0.06, y: 0)))
                var flame = Path()
                flame.move(to: CGPoint(x: x, y: top - h * 0.2))
                flame.addQuadCurve(to: CGPoint(x: x, y: top - h * 0.01), control: CGPoint(x: x + w * 0.09, y: top - h * 0.06))
                flame.addQuadCurve(to: CGPoint(x: x, y: top - h * 0.2), control: CGPoint(x: x - w * 0.09, y: top - h * 0.06))
                context.fill(flame, with: .color(light))
            }
        case .reward:
            // An open chest with gold inside.
            let body = CGRect(x: w * 0.14, y: h * 0.5, width: w * 0.72, height: h * 0.36)
            context.fill(Path(ellipseIn: CGRect(x: w * 0.18, y: h * 0.36, width: w * 0.64, height: h * 0.3)),
                         with: .radialGradient(Gradient(colors: [Theme.goldHighlight, gold.opacity(0)]),
                                               center: CGPoint(x: w / 2, y: h * 0.5), startRadius: 0, endRadius: w * 0.34))
            var lid = Path()
            lid.move(to: CGPoint(x: body.minX, y: body.minY))
            lid.addLine(to: CGPoint(x: body.minX + w * 0.06, y: h * 0.2))
            lid.addLine(to: CGPoint(x: body.maxX - w * 0.06, y: h * 0.2))
            lid.addLine(to: CGPoint(x: body.maxX, y: body.minY))
            context.stroke(lid, with: .color(gold), lineWidth: 1.6)
            context.fill(Path(roundedRect: body, cornerRadius: 3), with: .color(Theme.leather))
            context.stroke(Path(roundedRect: body, cornerRadius: 3), with: .color(gold), lineWidth: 1.6)
            context.fill(Path(roundedRect: CGRect(x: w * 0.45, y: body.minY + 2, width: w * 0.1, height: h * 0.12), cornerRadius: 1.5),
                         with: .color(gold))
            for k in 0..<4 {
                let x = w * (0.3 + 0.13 * CGFloat(k))
                context.fill(Path(ellipseIn: CGRect(x: x - w * 0.06, y: h * 0.42, width: w * 0.12, height: h * 0.08)),
                             with: .color(Theme.goldHighlight))
            }
        case .crucible:
            // An anvil, and the crucible glowing over it.
            var anvil = Path()
            anvil.move(to: CGPoint(x: w * 0.1, y: h * 0.62))
            anvil.addLine(to: CGPoint(x: w * 0.9, y: h * 0.62))
            anvil.addQuadCurve(to: CGPoint(x: w * 0.66, y: h * 0.74), control: CGPoint(x: w * 0.8, y: h * 0.72))
            anvil.addLine(to: CGPoint(x: w * 0.72, y: h * 0.9))
            anvil.addLine(to: CGPoint(x: w * 0.28, y: h * 0.9))
            anvil.addLine(to: CGPoint(x: w * 0.34, y: h * 0.74))
            anvil.addQuadCurve(to: CGPoint(x: w * 0.1, y: h * 0.62), control: CGPoint(x: w * 0.12, y: h * 0.7))
            context.fill(anvil, with: .color(Theme.stoneLight))
            context.stroke(anvil, with: .color(gold.opacity(0.8)), lineWidth: 1)
            var pot = Path()
            pot.move(to: CGPoint(x: w * 0.32, y: h * 0.2))
            pot.addLine(to: CGPoint(x: w * 0.68, y: h * 0.2))
            pot.addQuadCurve(to: CGPoint(x: w * 0.5, y: h * 0.56), control: CGPoint(x: w * 0.68, y: h * 0.56))
            pot.addQuadCurve(to: CGPoint(x: w * 0.32, y: h * 0.2), control: CGPoint(x: w * 0.32, y: h * 0.56))
            context.fill(pot, with: .linearGradient(Gradient(colors: [Theme.goldHighlight, light, Theme.emberDeep]),
                                                    startPoint: CGPoint(x: 0, y: h * 0.2), endPoint: CGPoint(x: 0, y: h * 0.56)))
            context.stroke(pot, with: .color(Theme.goldDeep), lineWidth: 1)
        case .twentyOne:
            // Two dice and a stack of chips.
            let kinds: [ContentID] = ["die.bone", "die.gold"]
            for (k, angle) in [(0, -0.25), (1, 0.2)] {
                var c = context
                c.translateBy(x: w * (0.36 + 0.26 * CGFloat(k)), y: h * 0.42)
                c.rotate(by: .radians(angle))
                DieRenderer(material: DieMaterial.of(kinds[k])).draw(in: c, edge: w * 0.32, value: k == 0 ? 6 : 5)
            }
            for k in 0..<3 {
                let y = h * (0.82 - 0.06 * CGFloat(k))
                context.fill(Path(ellipseIn: CGRect(x: w * 0.3, y: y, width: w * 0.4, height: h * 0.1)),
                             with: .color(k % 2 == 0 ? Theme.crimson : Theme.goldHighlight))
                context.stroke(Path(ellipseIn: CGRect(x: w * 0.3, y: y, width: w * 0.4, height: h * 0.1)),
                               with: .color(Color.black.opacity(0.5)), lineWidth: 0.6)
            }
        case .nightMarket:
            // A crescent moon and a lantern.
            var moon = Path()
            moon.addArc(center: CGPoint(x: w * 0.4, y: h * 0.45), radius: w * 0.3, startAngle: .degrees(-60), endAngle: .degrees(160),
                        clockwise: false)
            moon.addArc(center: CGPoint(x: w * 0.5, y: h * 0.38), radius: w * 0.26, startAngle: .degrees(150), endAngle: .degrees(-50),
                        clockwise: true)
            moon.closeSubpath()
            context.fill(moon, with: .color(light))
            let lantern = CGRect(x: w * 0.62, y: h * 0.46, width: w * 0.2, height: h * 0.3)
            context.fill(Path(ellipseIn: lantern.insetBy(dx: -w * 0.12, dy: -h * 0.1)),
                         with: .radialGradient(Gradient(colors: [Color(red: 1, green: 0.78, blue: 0.4).opacity(0.6), .clear]),
                                               center: CGPoint(x: lantern.midX, y: lantern.midY), startRadius: 0, endRadius: w * 0.22))
            context.fill(Path(roundedRect: lantern, cornerRadius: 3), with: .color(Color(red: 1, green: 0.74, blue: 0.36)))
            context.stroke(Path(roundedRect: lantern, cornerRadius: 3), with: .color(Theme.goldDeep), lineWidth: 1.2)
            context.stroke(Path { $0.move(to: CGPoint(x: lantern.midX, y: lantern.minY)); $0.addLine(to: CGPoint(x: lantern.midX, y: h * 0.32)) },
                           with: .color(gold), lineWidth: 1)
        default:
            break
        }
    }
}
