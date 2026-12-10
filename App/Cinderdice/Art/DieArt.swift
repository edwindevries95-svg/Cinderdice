import SwiftUI
import CinderCore

/// The material of each kind of die (F5-119, P2_4_VISUAL_DESIGN §4.1): every die of the content looks like what it is,
/// bone, iron, cracked grave stone with gold, blood glass, beaten gold, marble, obsidian, silver; the enemy's dice rough
/// stone, iron, bell bronze, basalt and slate; the fate die violet night stone. Presentation only: values and faces always
/// come from the engine's roll. An image asset `art_die_<kind>` (e.g. `art_die_bone`) replaces the drawn material.
nonisolated struct DieMaterial: Sendable {
    enum Feature: Sendable { case pores, rivets, kintsugi, glass, metal, marble, crown, mirror, rough, chain, cracks, stars, plain }

    let top: Color
    let side: Color
    let dark: Color
    let pip: Color
    let feature: Feature
    /// The colour of its glow when it shows its highest face or is selected.
    let glow: Color

    private static func rgb(_ hex: UInt32) -> Color {
        Color(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }

    private init(_ top: UInt32, _ side: UInt32, _ dark: UInt32, pip: UInt32, _ feature: Feature, glow: UInt32 = 0xE0782E) {
        self.top = Self.rgb(top)
        self.side = Self.rgb(side)
        self.dark = Self.rgb(dark)
        self.pip = Self.rgb(pip)
        self.feature = feature
        self.glow = Self.rgb(glow)
    }

    /// The asset name of a die kind's material: `die.enemy.chain` → `art_die_enemy_chain`.
    static func assetName(_ id: ContentID) -> String { "art_" + id.rawValue.replacingOccurrences(of: ".", with: "_") }

    static func of(_ id: ContentID?) -> DieMaterial {
        switch id?.rawValue {
        case "die.bone": return DieMaterial(0xEFE4CC, 0xC9B892, 0x8F7D5C, pip: 0x3A2C1C, .pores, glow: 0xF3DCA0)
        case "die.iron": return DieMaterial(0x7A7F86, 0x4B4F55, 0x26282B, pip: 0xE8E2D6, .rivets, glow: 0xC9D2DC)
        case "die.broken": return DieMaterial(0x5A544D, 0x3A3530, 0x1C1916, pip: 0xE3C069, .kintsugi, glow: 0xE3C069)
        case "die.blood": return DieMaterial(0xB2232B, 0x6E0F16, 0x2C0508, pip: 0xFFD9C8, .glass, glow: 0xFF3A2A)
        case "die.gold": return DieMaterial(0xF6E3A8, 0xC99A45, 0x6D4A1A, pip: 0x3A2410, .metal, glow: 0xF3B84A)
        case "die.blessed": return DieMaterial(0xF4F1EA, 0xCFD6DC, 0x8E9AA6, pip: 0x2D4A7A, .marble, glow: 0xA8C4E0)
        case "die.crown": return DieMaterial(0x2B2430, 0x17121B, 0x08060A, pip: 0xF3DCA0, .crown, glow: 0xF3B84A)
        case "die.mirror": return DieMaterial(0xE7ECF2, 0x9AA7B6, 0x4A5563, pip: 0x1B2230, .mirror, glow: 0xDDE6F0)
        case "die.enemy.d6": return DieMaterial(0x3A1D1B, 0x211010, 0x0C0606, pip: 0xE0442E, .rough, glow: 0xE0442E)
        case "die.enemy.chain": return DieMaterial(0x5B5F64, 0x303337, 0x121314, pip: 0xC23A32, .chain, glow: 0xC23A32)
        case "die.enemy.bell": return DieMaterial(0xB48A45, 0x6F5124, 0x2C1F0D, pip: 0x1C120A, .metal, glow: 0xE3C069)
        case "die.enemy.colossus": return DieMaterial(0x4A4440, 0x2C2826, 0x121010, pip: 0xC9BBA8, .cracks, glow: 0xE0682E)
        case "die.enemy.abbey": return DieMaterial(0x4A5560, 0x2C343C, 0x12171C, pip: 0xA8C4E0, .plain, glow: 0x8FC8E8)
        case "die.system.fate": return DieMaterial(0x5A3E86, 0x2E1F4A, 0x120B20, pip: 0xF3DCA0, .stars, glow: 0xB48AF0)
        default: return DieMaterial(0xE8DCC8, 0xB8A486, 0x7A684E, pip: 0x2A1A10, .plain, glow: 0xE0782E)
        }
    }
}

/// How a die is shown: at rest, chosen, not available, or showing a result that glows.
nonisolated enum DieState: Sendable { case normal, selected, disabled }

/// Draws one die centred on the origin of `context` (move and rotate the context first): its depth, the material, the
/// gold or dark rim, a soft top light, the feature of its kind and engraved pips (1–6) or its number (0, 7–9).
nonisolated struct DieRenderer {
    let material: DieMaterial
    /// A texture that replaces the drawn material (`art_die_<kind>`), resolved by the view.
    var texture: Image? = nil

    /// `value` nil draws the bare die (the Slagrij at rest, where no face is rolled).
    func draw(in context: GraphicsContext, edge: CGFloat, value: Int?, glow: Double = 0, state: DieState = .normal) {
        var c = context
        if state == .disabled { c.opacity = 0.38 }
        let body = CGRect(x: -edge / 2, y: -edge / 2, width: edge, height: edge)
        let radius = edge * 0.2
        let shape = Path(roundedRect: body, cornerRadius: radius)

        let halo = state == .selected ? max(glow, 0.8) : glow
        if halo > 0 {
            c.fill(Path(ellipseIn: body.insetBy(dx: -edge * 0.38, dy: -edge * 0.38)), with: .radialGradient(
                Gradient(colors: [material.glow.opacity(0.55 * halo), .clear]), center: .zero, startRadius: edge * 0.3,
                endRadius: edge * 0.88))
        }
        // The die's depth: its darker side under and to the right of the face.
        c.fill(Path(roundedRect: body.offsetBy(dx: edge * 0.06, dy: edge * 0.1), cornerRadius: radius), with: .color(material.dark))
        if let texture {
            var t = c
            t.clip(to: shape)
            t.draw(texture, in: body)
        } else {
            c.fill(shape, with: .linearGradient(Gradient(colors: [material.top, material.side]),
                                                startPoint: CGPoint(x: -edge / 2, y: -edge / 2), endPoint: CGPoint(x: edge / 2, y: edge / 2)))
            drawFeature(in: c, body: body, shape: shape, edge: edge)
        }
        // A soft light on the upper part of the face.
        c.fill(Path(roundedRect: CGRect(x: -edge / 2 + edge * 0.06, y: -edge / 2 + edge * 0.05, width: edge * 0.88, height: edge * 0.32),
                    cornerRadius: radius * 0.8), with: .color(.white.opacity(0.13)))
        c.stroke(shape, with: .color(state == .selected ? Theme.goldHighlight : Color.black.opacity(0.55)),
                 lineWidth: state == .selected ? max(2, edge * 0.05) : max(0.8, edge * 0.02))
        if let value { drawValue(in: c, edge: edge, value: value) }
    }

    private func drawFeature(in context: GraphicsContext, body: CGRect, shape: Path, edge: CGFloat) {
        var c = context
        c.clip(to: shape)
        let e = edge
        switch material.feature {
        case .pores:
            for k in 0..<14 {
                let p = CGPoint(x: (Self.noise(Double(k) * 3.1) - 0.5) * e * 0.9, y: (Self.noise(Double(k) * 7.7) - 0.5) * e * 0.9)
                c.fill(Path(ellipseIn: CGRect(x: p.x, y: p.y, width: e * 0.025, height: e * 0.025)), with: .color(material.dark.opacity(0.35)))
            }
        case .rivets:
            for (x, y) in [(-1.0, -1.0), (1.0, -1.0), (-1.0, 1.0), (1.0, 1.0)] {
                let p = CGPoint(x: x * e * 0.38, y: y * e * 0.38), r = e * 0.04
                c.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r)), with: .color(Color(white: 0.7)))
                c.fill(Path(ellipseIn: CGRect(x: p.x - r * 0.4, y: p.y - r * 0.6, width: r * 0.7, height: r * 0.6)), with: .color(.white.opacity(0.6)))
            }
        case .kintsugi:
            var crack = Path()
            crack.move(to: CGPoint(x: -e * 0.5, y: -e * 0.12))
            crack.addLine(to: CGPoint(x: -e * 0.12, y: -e * 0.04))
            crack.addLine(to: CGPoint(x: e * 0.04, y: e * 0.24))
            crack.addLine(to: CGPoint(x: e * 0.5, y: e * 0.3))
            crack.move(to: CGPoint(x: -e * 0.12, y: -e * 0.04))
            crack.addLine(to: CGPoint(x: e * 0.08, y: -e * 0.5))
            c.stroke(crack, with: .color(Color(red: 0.89, green: 0.75, blue: 0.41)), style: StrokeStyle(lineWidth: max(1, e * 0.03), lineJoin: .round))
        case .glass:
            c.fill(Path(ellipseIn: CGRect(x: -e * 0.1, y: -e * 0.1, width: e * 0.5, height: e * 0.5)),
                   with: .radialGradient(Gradient(colors: [Color(red: 1, green: 0.3, blue: 0.25).opacity(0.5), .clear]),
                                         center: CGPoint(x: e * 0.15, y: e * 0.15), startRadius: 0, endRadius: e * 0.3))
            c.fill(Path(ellipseIn: CGRect(x: -e * 0.36, y: -e * 0.34, width: e * 0.34, height: e * 0.14)), with: .color(.white.opacity(0.35)))
        case .metal:
            c.fill(Path(CGRect(x: -e * 0.5, y: -e * 0.06, width: e, height: e * 0.1)), with: .color(.white.opacity(0.18)))
        case .marble:
            var vein = Path()
            vein.move(to: CGPoint(x: -e * 0.5, y: e * 0.2))
            vein.addCurve(to: CGPoint(x: e * 0.5, y: -e * 0.3), control1: CGPoint(x: -e * 0.1, y: e * 0.05), control2: CGPoint(x: e * 0.1, y: -e * 0.05))
            c.stroke(vein, with: .color(Color(red: 0.6, green: 0.66, blue: 0.75).opacity(0.5)), lineWidth: max(0.8, e * 0.015))
        case .crown:
            c.stroke(Path(roundedRect: body.insetBy(dx: e * 0.07, dy: e * 0.07), cornerRadius: e * 0.14),
                     with: .color(Theme.gold.opacity(0.7)), lineWidth: max(0.8, e * 0.025))
        case .mirror:
            var streak = Path()
            streak.move(to: CGPoint(x: -e * 0.5, y: e * 0.25))
            streak.addLine(to: CGPoint(x: e * 0.25, y: -e * 0.5))
            c.stroke(streak, with: .color(.white.opacity(0.55)), lineWidth: e * 0.09)
            streak = Path()
            streak.move(to: CGPoint(x: -e * 0.2, y: e * 0.5))
            streak.addLine(to: CGPoint(x: e * 0.5, y: -e * 0.2))
            c.stroke(streak, with: .color(.white.opacity(0.3)), lineWidth: e * 0.04)
        case .rough:
            for k in 0..<22 {
                let p = CGPoint(x: (Self.noise(Double(k) * 1.9) - 0.5) * e, y: (Self.noise(Double(k) * 5.3) - 0.5) * e)
                let r = e * (0.015 + 0.02 * Self.noise(Double(k) * 9.1))
                c.fill(Path(ellipseIn: CGRect(x: p.x, y: p.y, width: r, height: r)), with: .color(.black.opacity(0.35)))
            }
        case .chain:
            let band = CGRect(x: -e * 0.5, y: -e * 0.07, width: e, height: e * 0.14)
            c.stroke(Path(roundedRect: band, cornerRadius: e * 0.07), with: .color(Color(white: 0.55).opacity(0.6)), lineWidth: max(0.8, e * 0.02))
        case .cracks:
            var crack = Path()
            crack.move(to: CGPoint(x: -e * 0.45, y: -e * 0.3))
            crack.addLine(to: CGPoint(x: -e * 0.1, y: -e * 0.15))
            crack.addLine(to: CGPoint(x: -e * 0.18, y: e * 0.2))
            crack.addLine(to: CGPoint(x: e * 0.3, y: e * 0.45))
            c.stroke(crack, with: .color(Theme.emberHot.opacity(0.75)), lineWidth: max(0.8, e * 0.025))
        case .stars:
            for k in 0..<7 {
                let p = CGPoint(x: (Self.noise(Double(k) * 2.3) - 0.5) * e * 0.85, y: (Self.noise(Double(k) * 6.1) - 0.5) * e * 0.85)
                let r = e * 0.012
                c.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r)), with: .color(Theme.goldHighlight.opacity(0.8)))
            }
        case .plain:
            break
        }
    }

    private func drawValue(in context: GraphicsContext, edge: CGFloat, value: Int) {
        let spots = Self.pips[value] ?? []
        if spots.isEmpty {
            let text = Text(verbatim: "\(value)")
                .font(.system(size: edge * 0.55, weight: .bold, design: .serif))
                .foregroundColor(material.pip)
            context.draw(text, at: .zero)
            return
        }
        let r = edge * 0.088
        for spot in spots {
            let m = CGPoint(x: spot.x * edge * 0.26, y: spot.y * edge * 0.26)
            // Engraved: a light lower edge, the pip, a dark upper rim.
            context.fill(Path(ellipseIn: CGRect(x: m.x - r, y: m.y - r + r * 0.25, width: 2 * r, height: 2 * r)), with: .color(.white.opacity(0.22)))
            context.fill(Path(ellipseIn: CGRect(x: m.x - r, y: m.y - r, width: 2 * r, height: 2 * r)), with: .color(material.pip))
            context.fill(Path(ellipseIn: CGRect(x: m.x - r * 0.7, y: m.y - r * 0.85, width: r * 1.4, height: r * 0.8)),
                         with: .color(.black.opacity(0.25)))
        }
    }

    /// Pip positions per face, in units of a quarter of the face, from the centre.
    static let pips: [Int: [CGPoint]] = [
        1: [CGPoint(x: 0, y: 0)],
        2: [CGPoint(x: -1, y: -1), CGPoint(x: 1, y: 1)],
        3: [CGPoint(x: -1, y: -1), CGPoint(x: 0, y: 0), CGPoint(x: 1, y: 1)],
        4: [CGPoint(x: -1, y: -1), CGPoint(x: 1, y: -1), CGPoint(x: -1, y: 1), CGPoint(x: 1, y: 1)],
        5: [CGPoint(x: -1, y: -1), CGPoint(x: 1, y: -1), CGPoint(x: 0, y: 0), CGPoint(x: -1, y: 1), CGPoint(x: 1, y: 1)],
        6: [CGPoint(x: -1, y: -1), CGPoint(x: 1, y: -1), CGPoint(x: -1, y: 0), CGPoint(x: 1, y: 0), CGPoint(x: -1, y: 1),
            CGPoint(x: 1, y: 1)],
    ]

    static func noise(_ value: Double) -> Double {
        let x = sin(value * 12.9898 + 78.233) * 43758.5453
        return x - x.rounded(.down)
    }
}

/// One resting die as a view (panels, the Slagrij, the arena): its kind's material and the engine's value.
struct DieView: View {
    let kind: ContentID?
    /// The engine's value; nil shows the bare die.
    let value: Int?
    var state: DieState = .normal
    var glow: Double = 0

    var body: some View {
        let texture = kind.flatMap { ArtLibrary.image(named: DieMaterial.assetName($0)) }.map { Image(nsImage: $0) }
        Canvas { context, size in
            var c = context
            let edge = min(size.width, size.height) * 0.78
            c.translateBy(x: size.width / 2 - edge * 0.03, y: size.height / 2 - edge * 0.05)
            DieRenderer(material: DieMaterial.of(kind), texture: texture).draw(in: c, edge: edge, value: value, glow: glow, state: state)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: value.map { "\($0)" } ?? ""))
    }
}
