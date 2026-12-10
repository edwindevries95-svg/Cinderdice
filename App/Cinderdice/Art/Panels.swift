import SwiftUI

/// The panel of Cinderdice (F5-119): obsidian with a faint top light, a weathered gold rim, a thin brass inner line and
/// a deep shadow. `accent` tints the rim light (a tile family, a rarity); nil keeps it gold.
struct ObsidianPanel: View {
    var cornerRadius: CGFloat = 12
    var accent: Color? = nil
    var inset = true

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        ZStack {
            shape.fill(LinearGradient(colors: [Theme.anthracite, Theme.obsidian], startPoint: .top, endPoint: .bottom))
            shape.fill(RadialGradient(colors: [(accent ?? Theme.gold).opacity(0.08), .clear], center: .top,
                                      startRadius: 0, endRadius: 260))
            StoneGrain(opacity: 0.05)
                .clipShape(shape)
        }
        .overlay {
            shape.strokeBorder(LinearGradient(colors: [Theme.goldHighlight.opacity(0.85), Theme.gold.opacity(0.55),
                                                       Theme.goldDeep.opacity(0.8)],
                                              startPoint: .top, endPoint: .bottom), lineWidth: 1.2)
        }
        .overlay {
            if inset {
                RoundedRectangle(cornerRadius: max(cornerRadius - 4, 2), style: .continuous)
                    .strokeBorder(Theme.brass.opacity(0.35), lineWidth: 0.8)
                    .padding(4)
            }
        }
        .overlay(alignment: .top) {
            if let accent {
                Capsule().fill(accent).frame(height: 2).padding(.horizontal, cornerRadius * 1.5).offset(y: 1)
                    .shadow(color: accent.opacity(0.8), radius: 4)
            }
        }
        .shadow(color: .black.opacity(0.75), radius: 14, y: 8)
    }
}

/// A gilded divider with a small diamond in the middle.
struct GoldRule: View {
    var body: some View {
        HStack(spacing: 6) {
            LinearGradient(colors: [.clear, Theme.gold.opacity(0.7)], startPoint: .leading, endPoint: .trailing)
                .frame(height: 1)
            Rectangle().fill(Theme.gold).frame(width: 5, height: 5).rotationEffect(.degrees(45))
            LinearGradient(colors: [Theme.gold.opacity(0.7), .clear], startPoint: .leading, endPoint: .trailing)
                .frame(height: 1)
        }
        .accessibilityHidden(true)
    }
}

/// A heading in the Cinderdice style: serif small caps, letter-spaced, gold.
struct EngravedTitle: View {
    let text: String
    var size: CGFloat = 15
    var color: Color = Theme.goldHighlight

    var body: some View {
        Text(text)
            .font(.system(size: size, weight: .semibold, design: .serif).smallCaps())
            .tracking(size * 0.12)
            .foregroundStyle(color)
            .shadow(color: .black.opacity(0.8), radius: 0, y: 1)
    }
}

/// A fine, fixed grain over stone and obsidian (deterministic, no animation).
struct StoneGrain: View {
    var opacity: Double = 0.06

    var body: some View {
        Canvas { context, size in
            StoneGrainRenderer(opacity: opacity).draw(in: &context, size: size)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

nonisolated struct StoneGrainRenderer {
    let opacity: Double

    func draw(in context: inout GraphicsContext, size: CGSize) {
        let count = Int(min(900, size.width * size.height / 260))
        for index in 0..<count {
            let x = Self.noise(Double(index) * 12.9898) * size.width
            let y = Self.noise(Double(index) * 78.233) * size.height
            let light = Self.noise(Double(index) * 3.17) > 0.5
            let r = 0.4 + Self.noise(Double(index) * 5.3) * 0.9
            context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: r, height: r)),
                         with: .color((light ? Color.white : Color.black).opacity(opacity * (light ? 1 : 1.6))))
        }
    }

    static func noise(_ value: Double) -> Double {
        let s = sin(value) * 43758.5453
        return s - s.rounded(.down)
    }
}
