import SwiftUI

/// The engraved glyphs of Cinderdice (F5-119, ART_ASSET_MANIFEST §3): our own line drawings in place of SF Symbols in the
/// play area. Each glyph is defined once as a small path text on a 24 × 24 grid (`M`, `L`, `Q`, `C`, `Z` as in SVG,
/// and `O cx cy r` for a circle): a stroked part and a filled part. Replaceable: an image asset named
/// `assetName` (e.g. `glyph_gate`) in the asset catalog takes the place of the drawing (`GlyphView`, `ArtSlot`).
nonisolated enum Glyph: String, CaseIterable, Sendable {
    case gate, beacon, moonLantern, cards, blade, swords, eclipse, crackedEye, eye, candle, wheel, pouch, crucible, road, blank, heart, coin, flask, seal, die, floor, weapon, shield, glove, boot, flame, frost, chain, rune, crown, skull

    /// The name of an image asset that replaces this drawing.
    var assetName: String { "glyph_" + rawValue }

    /// The stroked and the filled part on the 24 × 24 grid.
    var definition: (stroke: String, fill: String) {
        switch self {
        case .gate: return ("M 4 21 L 4 10 C 4 5.58 7.58 2 12 2 C 16.42 2 20 5.58 20 10 L 20 21 M 1.5 21 L 22.5 21 M 8.5 21 L 8.5 12 C 8.5 10.07 10.07 8.5 12 8.5 C 13.93 8.5 15.5 10.07 15.5 12 L 15.5 21", "")
        case .beacon: return ("M 7 21.5 L 9 9.5 L 15 9.5 L 17 21.5 Z M 5.5 9.5 L 18.5 9.5 M 10 15 L 14 15", "M 12 1.5 C 14.6 4.43 14.86 8 12 8 C 9.14 8 9.4 4.43 12 1.5 Z")
        case .moonLantern: return ("M 11 3 C 2 4 2 20 11 21 C 6.5 17 6.5 7 11 3 Z M 18 2.5 L 18 6 M 16.7 6 L 19.3 6 Q 20.5 6 20.5 7.2 L 20.5 11.3 Q 20.5 12.5 19.3 12.5 L 16.7 12.5 Q 15.5 12.5 15.5 11.3 L 15.5 7.2 Q 15.5 6 16.7 6 Z", "M 18 8 L 18 10.5")
        case .cards: return ("M 3 6 L 11.5 4 L 13.5 18 L 5 20 Z M 11 5 L 19.5 6.5 L 18 21 L 9.5 19.5 Z", "M 14.8 9.5 L 16.6 12.8 L 14.4 16 L 12.7 12.7 Z")
        case .blade: return ("M 12 1.5 L 12 16.5 M 6.5 16.5 L 17.5 16.5 M 12 16.5 L 12 22.5 M 12 1.5 L 10 5 L 10 16.5 M 12 1.5 L 14 5 L 14 16.5", "M 18.5 7 C 20.7 9.93 20.92 13.5 18.5 13.5 C 16.08 13.5 16.3 9.93 18.5 7 Z")
        case .swords: return ("M 3.5 3.5 L 19 19 M 20.5 3.5 L 5 19 M 3 15.5 L 8.5 21 M 21 15.5 L 15.5 21", "")
        case .eclipse: return ("O 12 12 8.5", "M 13 3.6 C 18.5 4.5 20.5 8 20.5 12 C 20.5 16 18.5 19.5 13 20.4 C 16.5 17.5 17.5 15 17.5 12 C 17.5 9 16.5 6.5 13 3.6 Z")
        case .crackedEye: return ("M 2 12 Q 12 1 22 12 Q 12 23 2 12 Z O 12 12 3.2 M 14.5 2.5 L 12 8 L 15 11 L 12.5 17 L 14 21", "")
        case .eye: return ("M 2 12.5 Q 12 2 22 12.5 Q 12 23 2 12.5 Z M 12 4 L 12 1.5 M 5.5 5.5 L 4 4 M 18.5 5.5 L 20 4", "O 12 12.5 3.3")
        case .candle: return ("M 8.5 22 L 8.5 12.5 L 15.5 12.5 L 15.5 22 M 12 12.5 L 12 10.5 M 3 22 L 3 11 C 3 6.03 7.03 2 12 2 C 16.97 2 21 6.03 21 11 L 21 22 M 1.5 22 L 22.5 22", "M 12 3.5 C 14.4 6.43 14.64 10 12 10 C 9.36 10 9.6 6.43 12 3.5 Z")
        case .wheel: return ("O 12 12 9.5 M 15.2 12 L 21 12 M 13.6 14.77 L 16.5 19.79 M 10.4 14.77 L 7.5 19.79 M 8.8 12 L 3 12 M 10.4 9.23 L 7.5 4.21 M 13.6 9.23 L 16.5 4.21", "O 12 12 2.4 O 12 2.5 1.2")
        case .pouch: return ("M 6 9.5 C 2 13 2 22 12 22 C 22 22 22 13 18 9.5 Z M 7.5 9.5 L 9.5 4 L 14.5 4 L 16.5 9.5 M 8 2.5 L 16 2.5", "O 12 15.5 2.2")
        case .crucible: return ("M 2.5 9.5 L 21.5 9.5 M 4 9.5 L 7 20.5 L 17 20.5 L 20 9.5 M 7 23 L 9 20.5 M 17 23 L 15 20.5", "M 12 1 C 14.6 4.15 14.86 8 12 8 C 9.14 8 9.4 4.15 12 1 Z M 8 13 L 16 13 L 15.4 15.5 L 8.6 15.5 Z")
        case .road: return ("M 5 22.5 C 5 16 14 16.5 11.5 10.5 C 9.5 5.5 15 4.5 15.5 1.5 M 19 22.5 C 19 19 21 18 21 15.5", "O 4 7 1.1 O 19 9 1.1 O 8 14 0.9")
        case .blank: return ("O 12 12 6", "")
        case .heart: return ("", "M 12 21 C 3 15 1.5 8 6 4.6 C 9 2.6 11.4 4.5 12 7 C 12.6 4.5 15 2.6 18 4.6 C 22.5 8 21 15 12 21 Z")
        case .coin: return ("O 12 12 9 O 12 12 6.2", "M 12 8.6 L 14.6 12 L 12 15.4 L 9.4 12 Z")
        case .flask: return ("M 9 2.5 L 15 2.5 M 10 2.5 L 10 8.5 L 4 19 Q 3.3 21 5.5 21 L 18.5 21 Q 20.7 21 20 19 L 14 8.5 L 14 2.5", "M 6.6 15 L 17.4 15 L 19.6 19.3 Q 19.8 20 19 20 L 5 20 Q 4.2 20 4.4 19.3 Z")
        case .seal: return ("O 12 12 9", "M 12 5.5 L 13.6 10.4 L 18.5 12 L 13.6 13.6 L 12 18.5 L 10.4 13.6 L 5.5 12 L 10.4 10.4 Z")
        case .die: return ("M 7 3.5 L 17 3.5 Q 20.5 3.5 20.5 7 L 20.5 17 Q 20.5 20.5 17 20.5 L 7 20.5 Q 3.5 20.5 3.5 17 L 3.5 7 Q 3.5 3.5 7 3.5 Z", "O 8 8 1.5 O 16 8 1.5 O 12 12 1.5 O 8 16 1.5 O 16 16 1.5")
        case .floor: return ("M 2.5 21.5 L 2.5 16 L 8.5 16 L 8.5 10 L 14.5 10 L 14.5 4 L 21.5 4 L 21.5 21.5 Z", "")
        case .weapon: return ("M 20.5 3.5 L 9 15 M 6 12 L 12 18 M 9 15 L 4 20 M 20.5 3.5 L 16 4.5 M 20.5 3.5 L 19.5 8", "O 3.6 20.4 1.3")
        case .shield: return ("M 12 2 L 20 5 L 20 11 C 20 17 16 20.5 12 22 C 8 20.5 4 17 4 11 L 4 5 Z M 12 5.5 L 12 18.5", "")
        case .glove: return ("M 7 22 L 7 8 Q 7 5 9.5 5 Q 12 5 12 8 L 12 6 Q 12 3 14.5 3 Q 17 3 17 6 L 17 13.5 L 19 11.5 Q 21.5 10.5 21.5 13 L 16.5 20 L 16.5 22 M 6 18.5 L 17.5 18.5", "")
        case .boot: return ("M 7.5 2.5 L 14 2.5 L 14.5 14.5 Q 20.5 15 20.5 19 L 20.5 21.5 L 3.5 21.5 L 3.5 18.5 L 7.5 15.5 Z M 3.5 18.5 L 20.5 18.5", "")
        case .flame: return ("", "M 12 2 C 19.5 11 20.25 22 12 22 C 3.75 22 4.5 11 12 2 Z M 12 10 C 14.5 14 15 21 12 21 C 9 21 9.5 14 12 10 Z")
        case .frost: return ("M 20.23 16.75 L 3.77 7.25 M 12 21.5 L 12 2.5 M 3.77 16.75 L 20.23 7.25 M 16.76 14.75 L 17.64 17.62 M 16.76 14.75 L 19.69 14.08 M 12 17.5 L 9.96 19.7 M 12 17.5 L 14.04 19.7 M 7.24 14.75 L 4.31 14.08 M 7.24 14.75 L 6.36 17.62 M 7.24 9.25 L 6.36 6.38 M 7.24 9.25 L 4.31 9.92 M 12 6.5 L 14.04 4.3 M 12 6.5 L 9.96 4.3 M 16.76 9.25 L 19.69 9.92 M 16.76 9.25 L 17.64 6.38", "")
        case .chain: return ("M 6 8 L 9 8 Q 13 8 13 12 L 13 12 Q 13 16 9 16 L 6 16 Q 2 16 2 12 L 2 12 Q 2 8 6 8 Z M 15 8 L 18 8 Q 22 8 22 12 L 22 12 Q 22 16 18 16 L 15 16 Q 11 16 11 12 L 11 12 Q 11 8 15 8 Z", "")
        case .rune: return ("M 12 2 L 12 22 M 12 7 L 18 3.5 M 12 13 L 6 9.5 M 12 17 L 18 13.5", "")
        case .crown: return ("", "M 3 19 L 3 7.5 L 8 12.5 L 12 4 L 16 12.5 L 21 7.5 L 21 19 Z")
        case .skull: return ("M 5 13 C 3 5 8 2.5 12 2.5 C 16 2.5 21 5 19 13 L 17 15 L 17 19 L 7 19 L 7 15 Z M 10 19 L 10 21.5 M 14 19 L 14 21.5", "O 9 11 2 O 15 11 2")
        }
    }

    /// The stroked part, scaled into the square in the middle of `rect`.
    func strokePath(in rect: CGRect) -> Path { GlyphPath.path(definition.stroke, in: rect) }
    /// The filled part, scaled into the square in the middle of `rect`.
    func fillPath(in rect: CGRect) -> Path { GlyphPath.path(definition.fill, in: rect) }
    /// The line width that matches the drawing at this size.
    static func lineWidth(for rect: CGRect, weight: CGFloat = 1.7) -> CGFloat { weight * min(rect.width, rect.height) / 24 }
}

/// Reads the path texts of `Glyph`.
nonisolated enum GlyphPath {
    static func path(_ text: String, in rect: CGRect) -> Path {
        let scale = min(rect.width, rect.height) / 24
        let originX = rect.midX - 12 * scale
        let originY = rect.midY - 12 * scale
        func point(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: originX + x * scale, y: originY + y * scale) }
        let tokens = text.split(separator: " ")
        var index = 0
        func number() -> Double {
            defer { index += 1 }
            return index < tokens.count ? Double(tokens[index]) ?? 0 : 0
        }
        var path = Path()
        while index < tokens.count {
            let command = tokens[index]
            index += 1
            switch command {
            case "M":
                let x = number(), y = number()
                path.move(to: point(x, y))
            case "L":
                let x = number(), y = number()
                path.addLine(to: point(x, y))
            case "Q":
                let cx = number(), cy = number(), x = number(), y = number()
                path.addQuadCurve(to: point(x, y), control: point(cx, cy))
            case "C":
                let ax = number(), ay = number(), bx = number(), by = number(), x = number(), y = number()
                path.addCurve(to: point(x, y), control1: point(ax, ay), control2: point(bx, by))
            case "Z":
                path.closeSubpath()
            case "O":
                let x = number(), y = number(), r = number()
                path.addEllipse(in: CGRect(x: originX + (x - r) * scale, y: originY + (y - r) * scale,
                                           width: 2 * r * scale, height: 2 * r * scale))
            default:
                continue
            }
        }
        return path
    }
}

/// A glyph as a shape (for strokes, fills and masks).
nonisolated struct GlyphShape: Shape {
    enum Part: Sendable { case stroke, fill }
    let glyph: Glyph
    let part: Part

    func path(in rect: CGRect) -> Path {
        part == .stroke ? glyph.strokePath(in: rect) : glyph.fillPath(in: rect)
    }
}

/// A glyph in one colour, engraved: a faint dark offset under the line. An image asset named `glyph.assetName`
/// replaces the drawing.
struct GlyphView: View {
    let glyph: Glyph
    var color: Color = Theme.gold
    var weight: CGFloat = 1.7
    var engraved = true

    var body: some View {
        ArtSlot(glyph.assetName) {
            GeometryReader { proxy in
                let rect = CGRect(origin: .zero, size: proxy.size)
                let style = StrokeStyle(lineWidth: Glyph.lineWidth(for: rect, weight: weight), lineCap: .round, lineJoin: .round)
                ZStack {
                    if engraved {
                        Group {
                            GlyphShape(glyph: glyph, part: .fill).fill(Color.black.opacity(0.55))
                            GlyphShape(glyph: glyph, part: .stroke).stroke(Color.black.opacity(0.55), style: style)
                        }
                        .offset(y: max(0.6, rect.height / 40))
                    }
                    GlyphShape(glyph: glyph, part: .fill).fill(color)
                    GlyphShape(glyph: glyph, part: .stroke).stroke(color, style: style)
                }
            }
            .aspectRatio(1, contentMode: .fit)
        }
        .accessibilityHidden(true)
    }
}
