import SwiftUI
import CinderCore
import CinderSession

/// The table of the run screen (P2-4, F5-114; user decisions 2026-12-10): the board lies on a dark wooden table under
/// a warm lamp, and the dice tray stands in front of it. The two zones never overlap: the dice roll only in the tray.
/// The table's surface (`TableBackground`) lies under the whole row in `RunView`, so the wings stand on it too.
struct TableView: View {
    let model: AppModel
    let session: GameSession
    let screen: RunScreen
    @Binding var pointed: Int?
    /// Whether the hero wing shows the equipment; the fight then needs no tray below the arena (F5-122).
    var equipmentInWing = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Whether the hero is still walking or striking: a fight waits until it has arrived and struck its blow.
    private var walking: Bool {
        guard !screen.tiles.isEmpty else { return false }
        return session.player.heroStep(boardSize: screen.tiles.count) != nil
            || BoardView.heroStrike(session.player, reduceMotion: reduceMotion) != nil
    }

    var body: some View {
        ZStack {
            if !walking, let arena = session.combatScreen {
                // A fight is its own screen (F5-122): the 3D arena (F5-147) instead of the board.
                CombatStage(model: model, session: session, screen: screen, arena: arena, showTray: !equipmentInWing)
                    .transition(.opacity)
            } else {
                VStack(spacing: 10) {
                    BoardView(model: model, session: session, screen: screen, hovered: $pointed)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    // The equipment shows in the hero wing when that is there, not twice.
                    let equipment = equipmentInWing ? nil : screen.equipment
                    DiceTrayView(model: model, session: session, panel: screen.panel, equipment: equipment,
                                 row: screen.effects.rowSlots)
                        // Smaller since 2026-12-14 (user: "iets kleiner waardoor ik meer van het bord zie").
                        .frame(maxWidth: 620)
                        .frame(height: equipment == nil ? 144 : 128)
                }
                .padding(.horizontal, 24)
                .padding(.top, 12)
                .padding(.bottom, 12)
                .transition(.opacity)
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.5), value: !walking && session.combatScreen != nil)
    }
}

/// The table (F5-119): dark basalt with a fine grain, the warm light of the brazier falling on the board, and the
/// room falling away into black at the edges.
struct TableBackground: View {
    var body: some View {
        Canvas { context, size in
            TableRenderer().draw(in: &context, size: size)
        }
        .accessibilityHidden(true)
    }
}

nonisolated struct TableRenderer {
    func draw(in context: inout GraphicsContext, size: CGSize) {
        let whole = CGRect(origin: .zero, size: size)
        context.fill(Path(whole), with: .linearGradient(Gradient(colors: [Theme.anthracite, Theme.obsidian]),
                                                        startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
        // The basalt: faint light and dark flecks, and a few long hairline veins.
        StoneGrainRenderer(opacity: 0.05).draw(in: &context, size: size)
        for index in 0..<14 {
            let i = Double(index)
            let y = CGFloat(StoneGrainRenderer.noise(i * 7.31 + 0.4)) * size.height
            var vein = Path()
            vein.move(to: CGPoint(x: -10, y: y))
            let wave = CGFloat(StoneGrainRenderer.noise(i * 3.7 + 1.1) * 40 - 20)
            vein.addCurve(to: CGPoint(x: size.width + 10, y: y + wave * 1.5),
                          control1: CGPoint(x: size.width * 0.3, y: y - wave * 2),
                          control2: CGPoint(x: size.width * 0.7, y: y + wave * 2))
            context.stroke(vein, with: .color(Color.white.opacity(0.018)), lineWidth: 0.7)
        }
        // The brazier's light on the board, and the dark of the room.
        let lamp = CGPoint(x: size.width / 2, y: size.height * 0.4)
        let reach = max(size.width, size.height)
        context.fill(Path(whole), with: .radialGradient(Gradient(colors: [Theme.emberHot.opacity(0.10), .clear]),
                                                        center: lamp, startRadius: 0, endRadius: reach * 0.5))
        context.fill(Path(whole), with: .radialGradient(Gradient(colors: [.clear, .clear, Color.black.opacity(0.8)]),
                                                        center: lamp, startRadius: 0, endRadius: reach * 0.8))
    }
}

/// The dice tray in front of the board: a wooden box lined with red felt where the movement dice roll, and on its
/// right the total and the buttons of the roll (begin, roll, confirm, the last Poort). During a fight and its reward
/// the felt makes way for the hero's equipment (F5-118). The dice tumble while the
/// EventPlayer plays `movementRolled` (speed, Skip, Instant and Reduce Motion apply) and then rest on the engine's
/// values. Presentation only: the engine has already rolled.
struct DiceTrayView: View {
    let model: AppModel
    let session: GameSession
    let panel: RunPanel
    /// The hero's equipment during a fight and its reward (F5-118); it takes the place of the felt.
    let equipment: EquipmentView?
    /// The Slagrij slot by slot (nil = empty), for the read-only strap under the felt.
    let row: [ContentID?]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The last movement roll, so the dice keep lying in the tray after the move.
    @State private var lastDice: [Int] = []
    @State private var lastKinds: [ContentID] = []

    /// How far the movement roll has played (0…1) while the EventPlayer plays it; nil otherwise or with Reduce Motion.
    private var rollProgress: Double? {
        let player = session.player
        guard !reduceMotion, let current = player.current, case .run(.movementRolled) = current.event else { return nil }
        let total = player.duration(of: current.event)
        guard total > .zero else { return nil }
        let remaining = max(.zero, player.currentEnd - player.now)
        return min(max(1 - remaining / total, 0), 1)
    }

    var body: some View {
        let rolled = panel.preview?.dice ?? []
        let rolling = rolled.isEmpty ? nil : rollProgress
        HStack(spacing: 10) {
            if let equipment {
                EquipmentBar(model: model, session: session, equipment: equipment)
                    .transition(.opacity)
            } else {
                VStack(spacing: 6) {
                    felt(dice: rolled.isEmpty ? lastDice : rolled, kinds: rolled.isEmpty ? lastKinds : panel.preview?.diceIDs,
                         progress: rolling ?? 1, resting: rolled.isEmpty)
                    SlagrijStrap(model: model, session: session, row: row)
                        .frame(height: 24)
                }
            }
            side(rolling: rolling != nil)
                .frame(width: 170)
        }
        .padding(10)
        .background(box)
        .onChange(of: rolled) {
            if !rolled.isEmpty { lastDice = rolled; lastKinds = panel.preview?.diceIDs ?? [] }
        }
        .onAppear {
            if !rolled.isEmpty { lastDice = rolled; lastKinds = panel.preview?.diceIDs ?? [] }
        }
        .task(id: AutoMove(automatic: Self.automatic(panel) != nil, idle: session.player.isIdle,
                           enqueued: session.player.enqueuedCount)) {
            // Without a choice the move confirms itself (F5-116): once the roll has played, after a short look at the
            // result and the landing tile.
            guard let automatic = Self.automatic(panel), session.player.isIdle else { return }
            // A new run draws its board at once (F5-122); a move waits a moment so its landing can be seen.
            if model.speed != .instant && automatic != .beginRun { try? await Task.sleep(for: .milliseconds(450)) }
            guard !Task.isCancelled, let current = session.screen?.panel, let action = Self.automatic(current) else { return }
            session.perform(action)
        }
    }

    /// What the tray does by itself: the panel's own automatic move (F5-116), and in the app also beginning a new run,
    /// so the board is drawn at once without a Begin button (F5-122, user 2026-12-10). Presentation only: `beginRun` is
    /// the panel's legal action, taken by the app instead of by a click.
    static func automatic(_ panel: RunPanel) -> GameAction? {
        if let automatic = panel.automatic { return automatic }
        return panel.kind == .begin && panel.allActions.contains(.beginRun) ? .beginRun : nil
    }

    private struct AutoMove: Hashable {
        let automatic: Bool
        let idle: Bool
        let enqueued: Int
    }

    // MARK: Parts

    private func felt(dice: [Int], kinds: [ContentID]?, progress: Double, resting: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return ZStack {
            shape.fill(RadialGradient(colors: [Self.feltLight, Self.felt, Self.feltDark], center: UnitPoint(x: 0.5, y: 0.35),
                                      startRadius: 0, endRadius: 320))
            RollingDiceView(values: dice, kinds: kinds, progress: progress)
                .opacity(resting ? 0.75 : 1)
        }
        .clipShape(shape)
        .overlay {
            // The felt lies sunk in the box: dark at the top edge, a faint light at the bottom.
            shape.strokeBorder(LinearGradient(colors: [Color.black.opacity(0.75), Color.white.opacity(0.06)],
                                              startPoint: .top, endPoint: .bottom), lineWidth: 3)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: dice.map(String.init).joined(separator: " + ")))
    }

    @ViewBuilder
    private func side(rolling: Bool) -> some View {
        VStack(spacing: 6) {
            // A card shows the problem itself; otherwise the tray does.
            if let problem = session.problem, !BoardView.isCard(panel.kind) {
                Text(model.message(problem))
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.warning)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if session.needsSave && !BoardView.isCard(panel.kind) {
                Button(model.text(.runRetrySave)) { session.retrySave() }
                    .buttonStyle(EmberButtonStyle(prominent: true))
                    .controlSize(.small)
            } else if BoardView.isCard(panel.kind) || panel.kind == .waiting {
                // The choice lies as a card on the board; the tray waits.
                Text(model.text(panel.kind.title))
                    .font(.system(size: 14, weight: .semibold, design: .serif))
                    .foregroundStyle(Theme.ash.opacity(0.55))
                    .multilineTextAlignment(.center)
            } else if !rolling {
                if let preview = panel.preview {
                    Text(model.text(UILine(.panelPreview, ["total": "\(preview.total)"])))
                        .font(.system(size: 16, weight: .bold, design: .serif))
                        .foregroundStyle(Theme.ember)
                    if let landing = panel.subject {
                        Text(model.text(UILine(.panelLanding, ["tile": session.contentName(landing)])))
                            .font(.system(size: 12, design: .serif))
                            .foregroundStyle(Theme.ash)
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                    }
                    if preview.reachesFinalGate || preview.completesFloor {
                        Text(model.text(preview.reachesFinalGate ? .panelFinalGate : .panelPassesGate))
                            .font(.system(size: 11))
                            .foregroundStyle(Theme.ember.opacity(0.9))
                            .multilineTextAlignment(.center)
                            .lineLimit(3)
                    }
                }
                // A move without a choice confirms itself; its button is not shown.
                ForEach(Array((Self.automatic(panel) == nil ? panel.actions : []).enumerated()), id: \.offset) { index, action in
                    let button = Button(session.text(session.line(for: action))) { session.perform(action) }
                        .buttonStyle(EmberButtonStyle(prominent: index == 0))
                        .controlSize(index == 0 ? .regular : .small)
                    if index == 0 {
                        button.keyboardShortcut(.space, modifiers: [])
                    } else {
                        button
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// The box of the tray (F5-119): obsidian with a weathered gold rim and a brass inner line, its shadow on the table.
    private var box: some View {
        ObsidianPanel(cornerRadius: 18)
    }

    // The felt: deep oxblood, darker towards the rim.
    private static let felt = Color(red: 0x3A / 255, green: 0x0E / 255, blue: 0x10 / 255)
    private static let feltLight = Color(red: 0x4C / 255, green: 0x16 / 255, blue: 0x16 / 255)
    private static let feltDark = Color(red: 0x18 / 255, green: 0x05 / 255, blue: 0x06 / 255)
}

/// The Slagrij under the felt (P2-4 §3, F5-119): a leather strap with one sunk slot per active slot, each holding the
/// die of that slot in its own material. Read-only until the Slagrij can be arranged (P2-6a); no face is shown, since
/// the row is not rolled here.
private struct SlagrijStrap: View {
    let model: AppModel
    let session: GameSession
    /// Slot by slot; nil is an empty slot.
    let row: [ContentID?]

    var body: some View {
        let shape = Capsule(style: .continuous)
        HStack(spacing: 8) {
            EngravedTitle(text: model.text(.hudRow), size: 11, color: Theme.gold)
                .padding(.leading, 12)
            HStack(spacing: 6) {
                ForEach(Array(row.enumerated()), id: \.offset) { _, kind in
                    slot(kind)
                }
            }
            Spacer(minLength: 0)
        }
        .frame(maxHeight: .infinity)
        .background {
            shape.fill(LinearGradient(colors: [Theme.leather, Theme.leatherDark], startPoint: .top, endPoint: .bottom))
                .overlay {
                    shape.inset(by: 3)
                        .stroke(Theme.brass.opacity(0.5), style: StrokeStyle(lineWidth: 0.8, dash: [3, 3]))
                }
                .overlay { shape.strokeBorder(Color.black.opacity(0.6), lineWidth: 1) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(model.text(.hudRow)): "
            + row.compactMap { $0.map { session.contentName($0) } }.joined(separator: ", ")))
    }

    private func slot(_ kind: ContentID?) -> some View {
        ZStack {
            Circle().fill(Color.black.opacity(0.55))
                .overlay { Circle().strokeBorder(Theme.goldDeep.opacity(0.7), lineWidth: 0.8) }
            if let kind {
                DieView(kind: kind, value: nil)
                    .padding(2)
                    .help(session.contentName(kind))
            }
        }
        .frame(width: 20, height: 20)
    }
}
