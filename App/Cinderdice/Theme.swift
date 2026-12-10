import SwiftUI

/// Colours and styles of Cinderdice: Obsidian & Gold (F5-119, `docs/design/P2_4_VISUAL_DESIGN.md` §1). Black obsidian and
/// anthracite, weathered gold and brass, dark leather, old stone, and fire only as an accent. Plain colours, so usable
/// from any isolation (also from `Canvas` drawing code).
nonisolated enum Theme {
    // Obsidian & Gold (F5-119).
    static let obsidian = Color(red: 0x0D / 255, green: 0x0B / 255, blue: 0x0A / 255)    // background, board plate
    static let anthracite = Color(red: 0x1B / 255, green: 0x19 / 255, blue: 0x17 / 255)  // panels, bars
    static let stone = Color(red: 0x2A / 255, green: 0x26 / 255, blue: 0x22 / 255)       // tile stones, pedestals
    static let stoneLight = Color(red: 0x3A / 255, green: 0x34 / 255, blue: 0x2E / 255)
    static let leather = Color(red: 0x3B / 255, green: 0x24 / 255, blue: 0x17 / 255)     // straps, side panel
    static let leatherDark = Color(red: 0x22 / 255, green: 0x14 / 255, blue: 0x0C / 255)
    static let gold = Color(red: 0xD4 / 255, green: 0xB0 / 255, blue: 0x6A / 255)        // lines, edges, headings
    static let goldHighlight = Color(red: 0xF3 / 255, green: 0xDC / 255, blue: 0xA0 / 255) // rim light, active text
    static let goldDeep = Color(red: 0x7D / 255, green: 0x5A / 255, blue: 0x28 / 255)    // gold in shadow
    static let brass = Color(red: 0x8C / 255, green: 0x6A / 255, blue: 0x38 / 255)       // second lines, ornaments
    static let ashDim = Color(red: 0x8D / 255, green: 0x80 / 255, blue: 0x6F / 255)      // captions
    static let crimson = Color(red: 0xC2 / 255, green: 0x3A / 255, blue: 0x32 / 255)     // enemy HP, danger
    static let heal = Color(red: 0x8C / 255, green: 0xC0 / 255, blue: 0x6E / 255)
    static let frost = Color(red: 0x8F / 255, green: 0xC8 / 255, blue: 0xE8 / 255)
    static let shieldBlue = Color(red: 0xA8 / 255, green: 0xC4 / 255, blue: 0xE0 / 255)
    static let violet = Color(red: 0x8A / 255, green: 0x5A / 255, blue: 0xD0 / 255)

    /// Weathered gold, top lit: for rims and gilded lines.
    static var goldGradient: LinearGradient {
        LinearGradient(colors: [Color(red: 0xF6 / 255, green: 0xE3 / 255, blue: 0xA8 / 255),
                                                      Color(red: 0xD4 / 255, green: 0xAD / 255, blue: 0x62 / 255), goldDeep],
                                             startPoint: .top, endPoint: .bottom)
    }

    // The earlier ember look; still used by the start screen and the camp.
    static let ember = Color(red: 0xF2 / 255, green: 0xA6 / 255, blue: 0x5A / 255)       // title, outlines
    static let emberHot = Color(red: 0xE0 / 255, green: 0x78 / 255, blue: 0x2E / 255)    // fire accent
    static let emberDeep = Color(red: 0xB4 / 255, green: 0x46 / 255, blue: 0x1C / 255)
    static let ash = Color(red: 0xC9 / 255, green: 0xBB / 255, blue: 0xA8 / 255)         // body text
    static let coal = Color(red: 0x0B / 255, green: 0x09 / 255, blue: 0x08 / 255)        // background edge
    static let glow = Color(red: 0x3A / 255, green: 0x1A / 255, blue: 0x10 / 255)        // background centre
    static let bronze = Color(red: 0x8A / 255, green: 0x72 / 255, blue: 0x54 / 255)      // ornaments, frames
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

/// A button of Cinderdice (F5-119): `prominent` is weathered gold with a faint fire glow and dark engraved text; otherwise
/// obsidian with a gold rim. Scales with the control size.
struct EmberButtonStyle: ButtonStyle {
    var prominent = false

    func makeBody(configuration: Configuration) -> some View {
        EmberButton(configuration: configuration, prominent: prominent)
    }

    private struct EmberButton: View {
        let configuration: ButtonStyleConfiguration
        let prominent: Bool
        @Environment(\.isEnabled) private var isEnabled
        @Environment(\.controlSize) private var controlSize
        @State private var hovering = false

        var body: some View {
            let small = controlSize == .small || controlSize == .mini
            let shape = RoundedRectangle(cornerRadius: small ? 7 : 9, style: .continuous)
            configuration.label
                .font(.system(size: small ? 13 : 16, weight: .semibold, design: .serif))
                .tracking(small ? 0.4 : 0.8)
                .foregroundStyle(prominent ? Theme.obsidian : Theme.goldHighlight)
                .padding(.horizontal, small ? 14 : 26)
                .padding(.vertical, small ? 6 : 11)
                .frame(minWidth: small ? 0 : 150)
                .background {
                    if prominent {
                        shape.fill(LinearGradient(colors: [Theme.goldHighlight, Theme.gold, Theme.brass],
                                                  startPoint: .top, endPoint: .bottom))
                    } else {
                        shape.fill(LinearGradient(colors: [Theme.anthracite, Theme.obsidian], startPoint: .top,
                                                  endPoint: .bottom))
                    }
                }
                .overlay {
                    shape.strokeBorder(prominent ? Theme.goldDeep : Theme.gold.opacity(hovering ? 0.95 : 0.6),
                                       lineWidth: 1)
                }
                .overlay(alignment: .top) {
                    // A thin rim light along the top edge.
                    Capsule().fill(Color.white.opacity(prominent ? 0.45 : 0.12)).frame(height: 1).padding(.horizontal, 8)
                        .padding(.top, 1.5)
                }
                .shadow(color: Theme.emberHot.opacity(prominent && isEnabled ? (hovering ? 0.55 : 0.35) : 0), radius: 12)
                .shadow(color: .black.opacity(0.6), radius: 3, y: 2)
                .opacity(isEnabled ? (configuration.isPressed ? 0.82 : 1) : 0.35)
                .scaleEffect(configuration.isPressed ? 0.98 : 1)
                .contentShape(shape)
                .onHover { hovering = $0 }
        }
    }
}
