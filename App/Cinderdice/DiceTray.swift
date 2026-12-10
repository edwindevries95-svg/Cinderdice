import SwiftUI
import CinderCore
import CinderSession

/// The table of the run screen (P2-4, F5-114; user decisions 2026-12-10): the board lies on a dark wooden table under
/// a warm lamp, and the dice tray stands in front of it. The two zones never overlap: the dice roll only in the tray.
struct TableView: View {
    let model: AppModel
    let session: GameSession
    let screen: RunScreen

    var body: some View {
        VStack(spacing: 16) {
            BoardView(model: model, session: session, screen: screen)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            DiceTrayView(model: model, session: session, panel: screen.panel, equipment: screen.equipment)
                .frame(maxWidth: 700)
                .frame(height: 150)
        }
        .padding(.horizontal, 24)
        .padding(.top, 14)
        .padding(.bottom, 18)
        .background(TableBackground())
    }
}

/// The wooden table: long grain, a warm pool of lamplight on the board and dark edges.
private struct TableBackground: View {
    var body: some View {
        Canvas { context, size in
            let whole = CGRect(origin: .zero, size: size)
            context.fill(Path(whole), with: .linearGradient(Gradient(colors: [Self.woodTop, Self.woodBottom]),
                                                            startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
            // The grain: thin, slightly wavering lines across the table.
            for index in 0..<120 {
                let i = Double(index)
                let y = CGFloat(Self.noise(i + 0.31)) * size.height
                var line = Path()
                line.move(to: CGPoint(x: 0, y: y))
                let wave = CGFloat(Self.noise(i + 0.77) * 6 - 3)
                line.addCurve(to: CGPoint(x: size.width, y: y + wave),
                              control1: CGPoint(x: size.width * 0.33, y: y - wave * 2),
                              control2: CGPoint(x: size.width * 0.66, y: y + wave * 2))
                let dark = Self.noise(i + 0.13) > 0.35
                context.stroke(line, with: .color((dark ? Color.black : Color(red: 1, green: 0.8, blue: 0.6))
                    .opacity(dark ? 0.22 : 0.03)), lineWidth: dark ? 1.4 : 0.8)
            }
            // The lamp above the board, and the dark edges of the room.
            let lamp = CGPoint(x: size.width / 2, y: size.height * 0.4)
            context.fill(Path(whole), with: .radialGradient(Gradient(colors: [Color(red: 1, green: 0.66, blue: 0.35).opacity(0.16), .clear]),
                                                            center: lamp, startRadius: 0, endRadius: max(size.width, size.height) * 0.55))
            context.fill(Path(whole), with: .radialGradient(Gradient(colors: [.clear, .clear, Color.black.opacity(0.75)]),
                                                            center: lamp, startRadius: 0, endRadius: max(size.width, size.height) * 0.8))
        }
        .accessibilityHidden(true)
    }

    private static let woodTop = Color(red: 0x24 / 255, green: 0x16 / 255, blue: 0x0E / 255)
    private static let woodBottom = Color(red: 0x16 / 255, green: 0x0D / 255, blue: 0x08 / 255)

    private static func noise(_ value: Double) -> Double {
        let x = sin(value * 12.9898 + 78.233) * 43758.5453
        return x - x.rounded(.down)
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
        HStack(spacing: 14) {
            if let equipment {
                EquipmentBar(model: model, session: session, equipment: equipment)
                    .transition(.opacity)
            } else {
                felt(dice: rolled.isEmpty ? lastDice : rolled, kinds: rolled.isEmpty ? lastKinds : panel.preview?.diceIDs,
                     progress: rolling ?? 1, resting: rolled.isEmpty)
            }
            side(rolling: rolling != nil)
                .frame(width: 190)
        }
        .padding(14)
        .background(box)
        .onChange(of: rolled) {
            if !rolled.isEmpty { lastDice = rolled; lastKinds = panel.preview?.diceIDs ?? [] }
        }
        .onAppear {
            if !rolled.isEmpty { lastDice = rolled; lastKinds = panel.preview?.diceIDs ?? [] }
        }
        .task(id: AutoMove(automatic: panel.automatic != nil, idle: session.player.isIdle,
                           enqueued: session.player.enqueuedCount)) {
            // Without a choice the move confirms itself (F5-116): once the roll has played, after a short look at the
            // result and the landing tile.
            guard panel.automatic != nil, session.player.isIdle else { return }
            if model.speed != .instant { try? await Task.sleep(for: .milliseconds(450)) }
            guard !Task.isCancelled, let action = session.screen?.panel.automatic else { return }
            session.perform(action)
        }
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
        VStack(spacing: 8) {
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
                        .font(.system(size: 18, weight: .bold, design: .serif))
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
                ForEach(Array((panel.automatic == nil ? panel.actions : []).enumerated()), id: \.offset) { index, action in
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

    /// The wooden box of the tray, with its shadow on the table.
    private var box: some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        return shape
            .fill(LinearGradient(colors: [Self.boxLight, Self.boxDark], startPoint: .top, endPoint: .bottom))
            .overlay {
                shape.strokeBorder(LinearGradient(colors: [Color.white.opacity(0.16), Color.black.opacity(0.6)],
                                                  startPoint: .top, endPoint: .bottom), lineWidth: 1.5)
            }
            .overlay {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Theme.bronze.opacity(0.55), lineWidth: 1)
                    .padding(5)
            }
            .shadow(color: .black.opacity(0.85), radius: 22, y: 14)
    }

    private static let felt = Color(red: 0x4A / 255, green: 0x10 / 255, blue: 0x12 / 255)
    private static let feltLight = Color(red: 0x5E / 255, green: 0x1A / 255, blue: 0x1A / 255)
    private static let feltDark = Color(red: 0x25 / 255, green: 0x07 / 255, blue: 0x08 / 255)
    private static let boxLight = Color(red: 0x5A / 255, green: 0x3A / 255, blue: 0x22 / 255)
    private static let boxDark = Color(red: 0x2E / 255, green: 0x1D / 255, blue: 0x11 / 255)
}
