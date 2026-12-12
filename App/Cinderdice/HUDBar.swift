import SwiftUI
import CinderCore
import CinderSession

/// The top bar of the run (P2-4 §3, F5-119): an obsidian strip with a gold rule under it. On the left the hero's
/// hit points as a bar and a number, then gold, potions, Graveertekens, the Slagrij and the floor, each with its own
/// glyph; the numbers tick when they change. On the right the camp, the side panel and the settings. Shows only what
/// `RunHUD` holds.
struct HUDBar: View {
    let model: AppModel
    let hud: RunHUD?
    /// Whether the side panel can be opened (the window is wide enough) and whether it is open.
    let sidePanelAvailable: Bool
    @Binding var sidePanelOpen: Bool
    /// Step 5.9: gives up the run (a menu action, not a move); nil when there is no run to give up.
    var onAbandon: (() -> Void)? = nil
    @State private var showSettings = false
    @State private var confirmAbandon = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 20) {
            if let hud {
                hitPoints(hud)
                counter(.coin, .hudGold, .hudGoldHelp, "\(hud.gold)", value: hud.gold)
                counter(.flask, .hudPotions, .hudPotionsHelp, "\(hud.potions) / \(hud.potionCapacity)", value: hud.potions,
                        warn: hud.potions == 0)
                counter(.seal, .hudEngravingTokens, .hudEngravingTokensHelp,
                        "\(hud.engravingTokens) / \(hud.engravingTokensMax)", value: hud.engravingTokens)
                counter(.die, .hudRow, .hudRowHelp, "\(hud.rowDice) / \(hud.combatSlots)", value: hud.rowDice)
                floor(hud)
            }
            Spacer(minLength: 12)
            if let onAbandon {
                Button(model.text(.runAbandon)) { confirmAbandon = true }
                    .buttonStyle(EmberButtonStyle())
                    .controlSize(.small)
                    .confirmationDialog(model.text(.runAbandonConfirm), isPresented: $confirmAbandon) {
                        Button(model.text(.runAbandon), role: .destructive) { onAbandon() }
                        Button(model.text(.runAbandonCancel), role: .cancel) {}
                    }
            }
            Button(model.text(.runBackToCamp)) { model.screen = .camp }
                .buttonStyle(EmberButtonStyle())
                .controlSize(.small)
            if sidePanelAvailable {
                Button {
                    sidePanelOpen.toggle()
                } label: {
                    Image(systemName: "sidebar.right")
                }
                .buttonStyle(EmberButtonStyle())
                .controlSize(.small)
                .help(model.text(.sideToggle))
                .accessibilityLabel(Text(model.text(.sideToggle)))
                .keyboardShortcut("l", modifiers: .command)
            }
            Button {
                showSettings = true
            } label: {
                Label(model.text(.settings), systemImage: "gearshape.fill")
            }
            .buttonStyle(EmberButtonStyle())
            .controlSize(.small)
            .keyboardShortcut(",", modifiers: .command)
            .popover(isPresented: $showSettings, arrowEdge: .bottom) { SettingsPanel(model: model) }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 9)
        .background(background)
    }

    // MARK: Parts

    /// The hit points: a heart, a sunk bar that fills smoothly and turns from blood red to ember when low, and the number.
    private func hitPoints(_ hud: RunHUD) -> some View {
        let fraction = hud.maxHP > 0 ? min(max(Double(hud.hp) / Double(hud.maxHP), 0), 1) : 0
        let low = fraction <= 0.3
        let label = model.text(.hudHP)
        let value = "\(hud.hp) / \(hud.maxHP)"
        return HStack(spacing: 8) {
            GlyphView(glyph: .heart, color: low ? Theme.emberHot : Theme.crimson, weight: 1.9)
                .frame(width: 20, height: 20)
            ZStack(alignment: .leading) {
                Capsule().fill(Color.black.opacity(0.65))
                    .overlay { Capsule().strokeBorder(Theme.goldDeep.opacity(0.7), lineWidth: 0.8) }
                GeometryReader { proxy in
                    Capsule()
                        .fill(LinearGradient(colors: low ? [Theme.emberHot, Theme.crimson] : [Theme.crimson.opacity(0.95),
                                                                                             Theme.crimson.opacity(0.7)],
                                             startPoint: .top, endPoint: .bottom))
                        .overlay(alignment: .top) {
                            Capsule().fill(Color.white.opacity(0.18)).frame(height: 2).padding(.horizontal, 3).offset(y: 1)
                        }
                        .frame(width: max(0, proxy.size.width * fraction))
                }
                .padding(2)
            }
            .frame(width: 110, height: 12)
            Text(value)
                .font(.system(size: 15, weight: .semibold, design: .serif).monospacedDigit())
                .foregroundStyle(Theme.ash)
                .contentTransition(.numericText(value: Double(hud.hp)))
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.45), value: hud.hp)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.45), value: hud.maxHP)
        .help(label + "\n" + model.text(.hudHPHelp))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(label): \(value)"))
        .accessibilityHint(Text(model.text(.hudHPHelp)))
    }

    /// A counter: its glyph and a number that rolls to the new value.
    private func counter(_ glyph: Glyph, _ labelKey: UIKey, _ helpKey: UIKey, _ text: String, value: Int,
                         warn: Bool = false) -> some View {
        let label = model.text(labelKey)
        let help = model.text(helpKey)
        return HStack(spacing: 6) {
            GlyphView(glyph: glyph, color: warn ? Theme.ashDim : Theme.gold)
                .frame(width: 18, height: 18)
            Text(text)
                .font(.system(size: 15, weight: .semibold, design: .serif).monospacedDigit())
                .foregroundStyle(warn ? Theme.ashDim : Theme.ash)
                .contentTransition(.numericText(value: Double(value)))
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.35), value: value)
        .help(label + "\n" + help)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(label): \(text)"))
        .accessibilityHint(Text(help))
    }

    /// The floor, engraved in gold.
    private func floor(_ hud: RunHUD) -> some View {
        HStack(spacing: 6) {
            GlyphView(glyph: .floor, color: Theme.goldHighlight)
                .frame(width: 18, height: 18)
            EngravedTitle(text: model.text(UILine(.hudFloor, ["floor": "\(hud.floor)", "floors": "\(hud.floors)"])),
                          size: 15)
        }
        .help(model.text(.hudFloorHelp))
        .accessibilityElement(children: .combine)
    }

    private var background: some View {
        ZStack {
            LinearGradient(colors: [Theme.obsidian, Theme.anthracite.opacity(0.95)], startPoint: .top, endPoint: .bottom)
            StoneGrain(opacity: 0.04)
        }
        .overlay(alignment: .bottom) {
            LinearGradient(colors: [Theme.goldDeep.opacity(0.2), Theme.gold.opacity(0.75), Theme.goldDeep.opacity(0.2)],
                           startPoint: .leading, endPoint: .trailing)
                .frame(height: 1)
        }
        .shadow(color: .black.opacity(0.7), radius: 8, y: 4)
    }
}
