import SwiftUI
import CinderCore
import CinderSession

/// The panel in the middle of the board (P2-4, F5-114): the title of the phase, what it is about, the offers, the dice
/// with their operations, Eenentwintig, and the remaining actions. Every button performs one action of
/// `legalActions()` (UX-02); an offer that cannot be taken shows no button. Holds no rules.
struct RunPanelView: View {
    let model: AppModel
    let session: GameSession
    let panel: RunPanel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            problem
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if let preview = panel.preview { previewSection(preview) }
                    if let info = panel.twentyOne { twentyOneSection(info) }
                    if !panel.offers.isEmpty { offersSection }
                    if !panel.dice.isEmpty { diceSection }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            actionsSection
        }
        .padding(20)
        .background(PanelBackground())
        .environment(\.colorScheme, .dark)
    }

    // MARK: Parts

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 24, weight: .bold, design: .serif))
                .foregroundStyle(LinearGradient(colors: [Theme.ember, Theme.emberHot], startPoint: .top, endPoint: .bottom))
            if let subject = panel.subject, panel.kind != .preview {
                Text(session.contentName(subject))
                    .font(.system(size: 15, weight: .semibold, design: .serif))
                    .foregroundStyle(Theme.ash)
                if panel.kind == .event, let description = session.contentDescription(subject) {
                    Text(description)
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.ash.opacity(0.8))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Rectangle()
                .fill(LinearGradient(colors: [Theme.bronze, .clear], startPoint: .leading, endPoint: .trailing))
                .frame(height: 1)
                .padding(.top, 4)
        }
    }

    private var title: String {
        if panel.kind == .preview, let preview = panel.preview {
            return model.text(UILine(.panelPreview, ["total": "\(preview.total)"]))
        }
        return model.text(panel.kind.title)
    }

    @ViewBuilder
    private var problem: some View {
        if let problem = session.problem {
            Text(model.message(problem))
                .font(.system(size: 13))
                .foregroundStyle(Theme.warning)
                .fixedSize(horizontal: false, vertical: true)
        }
        if session.needsSave {
            Button(model.text(.runRetrySave)) { session.retrySave() }
                .buttonStyle(EmberButtonStyle(prominent: true))
        }
    }

    private func previewSection(_ preview: MovementPreview) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                ForEach(Array(preview.dice.enumerated()), id: \.offset) { _, value in
                    DieChip(value: value, special: false)
                }
            }
            if let landing = panel.subject {
                Text(model.text(UILine(.panelLanding, ["tile": session.contentName(landing)])))
                    .font(.system(size: 15, weight: .medium, design: .serif))
                    .foregroundStyle(Theme.ash)
            }
            if preview.reachesFinalGate {
                note(model.text(.panelFinalGate))
            } else if preview.completesFloor {
                note(model.text(.panelPassesGate))
            }
        }
    }

    private func twentyOneSection(_ info: TwentyOneInfo) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if let bet = info.bet {
                Text(model.text(UILine(.twentyOneBet, ["gold": "\(bet)"])))
                    .foregroundStyle(Theme.ash)
            }
            if !info.draws.isEmpty {
                HStack(spacing: 6) {
                    ForEach(Array(info.draws.enumerated()), id: \.offset) { _, value in DieChip(value: value, special: false) }
                }
            }
            if let target = info.target {
                Text(model.text(UILine(.twentyOneTotal, ["total": "\(info.total)", "target": "\(target)"])))
                    .font(.system(size: 16, weight: .semibold, design: .serif))
                    .foregroundStyle(Theme.ember)
            }
        }
    }

    private var offersSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(panel.offers) { offer in
                HStack(alignment: .center, spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(name(of: offer.item))
                            .font(.system(size: 14, weight: .semibold, design: .serif))
                            .foregroundStyle(offer.sold ? Theme.ash.opacity(0.4) : Theme.ember)
                        if let detail = detail(of: offer.item) {
                            Text(detail)
                                .font(.system(size: 11))
                                .foregroundStyle(Theme.ash.opacity(0.75))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    Spacer(minLength: 8)
                    if offer.sold {
                        Text(model.text(.panelSold))
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Theme.ash.opacity(0.5))
                    } else if let price = offer.price {
                        Text(model.text(UILine(.panelPrice, ["gold": "\(price)"])))
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(offer.action == nil ? Theme.ash.opacity(0.45) : Theme.ash)
                    }
                    if let action = offer.action {
                        actionButton(action, prominent: true)
                    }
                }
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color.black.opacity(0.35)))
            }
        }
    }

    private var diceSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(model.text(.panelDice))
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.ash.opacity(0.8))
            ForEach(panel.dice) { die in
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(session.contentName(die.content))
                            .font(.system(size: 14, weight: .semibold, design: .serif))
                            .foregroundStyle(Theme.ember)
                        HStack(spacing: 4) {
                            ForEach(die.faces, id: \.index) { face in
                                DieChip(value: face.value, special: face.special != nil, small: true)
                            }
                        }
                        if let price = die.engravingPrice {
                            Text(model.text(UILine(.panelEngraving, ["gold": "\(price)"])))
                                .font(.system(size: 11))
                                .foregroundStyle(Theme.ash.opacity(0.75))
                        }
                    }
                    Spacer(minLength: 8)
                    Menu {
                        ForEach(Array(die.actions.enumerated()), id: \.offset) { _, action in
                            Button(session.text(session.line(for: action))) { session.perform(action) }
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle.fill")
                            .font(.system(size: 18))
                            .foregroundStyle(Theme.ember)
                    }
                    .menuStyle(.button)
                    .buttonStyle(.borderless)
                    .menuIndicator(.hidden)
                    .fixedSize()
                }
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color.black.opacity(0.35)))
            }
        }
    }

    private var actionsSection: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 170), spacing: 10)], alignment: .leading, spacing: 10) {
            ForEach(Array(panel.actions.enumerated()), id: \.offset) { index, action in
                if index == 0 && Self.spaceKinds.contains(panel.kind) {
                    actionButton(action, prominent: true)
                        .keyboardShortcut(.space, modifiers: [])
                } else {
                    actionButton(action, prominent: index == 0)
                }
            }
        }
    }

    /// Panels whose first action is played with the space bar (GAME_DESIGN §15: roll, continue).
    private static let spaceKinds: Set<RunPanel.Kind> = [.begin, .roll, .preview, .combat]

    private func actionButton(_ action: GameAction, prominent: Bool) -> some View {
        Button(session.text(session.line(for: action))) { session.perform(action) }
            .buttonStyle(EmberButtonStyle(prominent: prominent))
            .controlSize(.small)
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 13))
            .foregroundStyle(Theme.ember.opacity(0.9))
            .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: Names

    private func name(of item: PanelOffer.Item) -> String {
        switch item {
        case .blessing(let id), .die(let id): return session.contentName(id)
        case .gear(let gear): return session.contentName(gear.defID)
        case .potion: return model.text(.panelPotion)
        case .reroll: return model.text(.panelReroll)
        }
    }

    private func detail(of item: PanelOffer.Item) -> String? {
        switch item {
        case .blessing(let id): return session.contentDescription(id)
        case .die(let id): return session.contentDescription(id)
        case .gear(let gear):
            let lines = gear.lines.map { line in
                let amount = Double(line.amountMilli) / 1000
                return "\(line.stat) \(amount >= 0 ? "+" : "")\(amount.formatted(.number.precision(.fractionLength(0...2))))"
            }
            return ([gear.rarity.rawValue] + lines).joined(separator: " · ")
        case .potion, .reroll: return nil
        }
    }
}

/// A small die face: its value, ringed in gold when it is a special face.
private struct DieChip: View {
    let value: Int
    let special: Bool
    var small = false

    var body: some View {
        let edge: CGFloat = small ? 22 : 34
        Text(verbatim: "\(value)")
            .font(.system(size: small ? 11 : 16, weight: .bold, design: .serif))
            .foregroundStyle(Theme.coal)
            .frame(width: edge, height: edge)
            .background(RoundedRectangle(cornerRadius: small ? 4 : 7)
                .fill(LinearGradient(colors: [Theme.ash, Theme.ember.opacity(0.8)], startPoint: .top, endPoint: .bottom)))
            .overlay {
                RoundedRectangle(cornerRadius: small ? 4 : 7)
                    .strokeBorder(special ? Theme.emberHot : Theme.bronze, lineWidth: special ? 2 : 1)
            }
    }
}

/// The dark panel in the middle of the board, with a thin bronze edge.
private struct PanelBackground: View {
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        shape
            .fill(LinearGradient(colors: [Color.black.opacity(0.82), Theme.coal.opacity(0.9)], startPoint: .top,
                                 endPoint: .bottom))
            .overlay { shape.strokeBorder(Theme.bronze.opacity(0.55), lineWidth: 1) }
            .shadow(color: .black.opacity(0.8), radius: 16)
    }
}
