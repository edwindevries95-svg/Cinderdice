import SwiftUI

/// Colours and styles of the dark, glowing look (start screen, 2026-12-10). Shapes, gradients and colours only; the
/// drawn art follows in P4. Plain colours, so usable from any isolation (also from `Canvas` drawing code).
nonisolated enum Theme {
    static let ember = Color(red: 0xF2 / 255, green: 0xA6 / 255, blue: 0x5A / 255)       // title, outlines
    static let emberHot = Color(red: 0xE0 / 255, green: 0x78 / 255, blue: 0x2E / 255)    // button fill, top
    static let emberDeep = Color(red: 0xB4 / 255, green: 0x46 / 255, blue: 0x1C / 255)   // button fill, bottom
    static let ash = Color(red: 0xC9 / 255, green: 0xBB / 255, blue: 0xA8 / 255)         // body text
    static let coal = Color(red: 0x0B / 255, green: 0x09 / 255, blue: 0x08 / 255)        // background edge
    static let glow = Color(red: 0x3A / 255, green: 0x1A / 255, blue: 0x10 / 255)        // background centre
    static let bronze = Color(red: 0x8A / 255, green: 0x72 / 255, blue: 0x54 / 255)      // ornaments, frames (lore card)
    static let warning = Color(red: 0xFF / 255, green: 0x7A / 255, blue: 0x6B / 255)     // problem messages
}

/// Background: a warm glow in the middle that fades to coal, with a soft vignette at the edges.
struct EmberBackground: View {
    var body: some View {
        GeometryReader { proxy in
            let radius = max(proxy.size.width, proxy.size.height)
            ZStack {
                Theme.coal
                RadialGradient(colors: [Theme.glow, Theme.coal], center: UnitPoint(x: 0.5, y: 0.42),
                               startRadius: 0, endRadius: radius * 0.55)
                RadialGradient(colors: [.clear, .black.opacity(0.55)], center: .center,
                               startRadius: radius * 0.35, endRadius: radius * 0.75)
            }
        }
        .ignoresSafeArea()
    }
}

/// A button in the ember look: `prominent` is filled, otherwise outlined.
struct EmberButtonStyle: ButtonStyle {
    var prominent = false

    func makeBody(configuration: Configuration) -> some View {
        EmberButton(configuration: configuration, prominent: prominent)
    }

    private struct EmberButton: View {
        let configuration: ButtonStyleConfiguration
        let prominent: Bool
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
            configuration.label
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(prominent ? Theme.coal : Theme.ember)
                .padding(.horizontal, 28)
                .padding(.vertical, 12)
                .frame(minWidth: 160)
                .background {
                    if prominent {
                        shape.fill(LinearGradient(colors: [Theme.emberHot, Theme.emberDeep], startPoint: .top,
                                                  endPoint: .bottom))
                    } else {
                        shape.fill(Color.black.opacity(0.3))
                    }
                }
                .overlay { shape.strokeBorder(Theme.ember.opacity(prominent ? 0.0 : 0.7), lineWidth: 1.5) }
                .shadow(color: Theme.emberHot.opacity(prominent && isEnabled ? 0.45 : 0), radius: 14)
                .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.35)
                .scaleEffect(configuration.isPressed ? 0.98 : 1)
                .contentShape(shape)
        }
    }
}
