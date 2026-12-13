import SwiftUI
import CinderCore
import CinderSession

/// The hero's equipment in the dice tray during a fight and its reward (F5-118; user decisions 2026-12-10: in the
/// tray, pieces and total stats). Four slot plates show the piece in each slot (name in its rarity colour) with all it
/// adds itself (F5-148: lines, base effects, archetype); below them a strip "Hero total" shows the hero's combat stats as
/// the engine computes them. Presentation only.
struct EquipmentBar: View {
    let model: AppModel
    let session: GameSession
    let equipment: EquipmentView
    /// The narrow form for the hero wing (F5-122): the slots two by two and the stats in two columns.
    var compact = false

    var body: some View {
        VStack(spacing: 6) {
            if compact {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)], spacing: 6) {
                    ForEach(equipment.slots) { slot in plate(slot).frame(minHeight: 58) }
                }
                compactStats
            } else {
                HStack(spacing: 6) {
                    ForEach(equipment.slots) { slot in plate(slot) }
                }
                statsStrip
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(model.text(.equipmentTitle)))
    }

    // MARK: Slot plates

    private func plate(_ slot: EquipmentView.Slot) -> some View {
        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        let tint = slot.gear.map { Self.color(of: $0.rarity) } ?? Theme.brass.opacity(0.45)
        return VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                GlyphView(glyph: Self.glyph(of: slot.slot), color: tint, weight: 2)
                    .frame(width: 11, height: 11)
                Text(model.text(Self.label(of: slot.slot)).uppercased())
                    .font(.system(size: 8, weight: .semibold))
                    .tracking(0.8)
                    .foregroundStyle(Theme.ash.opacity(0.55))
            }
            if let gear = slot.gear {
                Text(session.contentName(gear.defID))
                    .font(.system(size: 11, weight: .semibold, design: .serif))
                    .foregroundStyle(tint)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                // Everything the piece adds itself (F5-148): its lines, its base's effects and its archetype.
                FlowLine(spacing: 5) {
                    ForEach(slot.stats) { stat in
                        Text(pieceText(stat))
                            .font(.system(size: 9.5, design: .monospaced))
                            .foregroundStyle(stat.kind == .factor ? Theme.ash.opacity(0.6) : Theme.ash.opacity(0.9))
                            .lineLimit(1)
                            .fixedSize()
                    }
                }
            } else {
                Text(model.text(.equipmentEmpty))
                    .font(.system(size: 11, design: .serif).italic())
                    .foregroundStyle(Theme.ash.opacity(0.35))
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 5)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background {
            shape.fill(LinearGradient(colors: [Self.plateLight, Self.plateDark], startPoint: .top, endPoint: .bottom))
        }
        .overlay {
            shape.strokeBorder(tint.opacity(slot.gear == nil ? 0.35 : 0.7), lineWidth: 1)
        }
        .overlay(alignment: .top) {
            // A thin line of the rarity colour along the top edge.
            if slot.gear != nil {
                Capsule().fill(tint).frame(height: 2).padding(.horizontal, 10).offset(y: 1)
            }
        }
        .help(slot.gear.map { gear in
            ([session.contentName(gear.defID)] + slot.stats.map(pieceText)).joined(separator: "\n")
        } ?? model.text(.equipmentEmpty))
    }

    /// "+3 ATK", "+2% Evasion", "+10% ATK", "×1.2 ATK".
    private func pieceText(_ stat: EquipmentView.PieceStat) -> String {
        "\(stat.valueText) \(model.text(stat.stat.label))"
    }

    // MARK: Totals

    private var statsStrip: some View {
        HStack(spacing: 10) {
            Text(model.text(.equipmentTotal).uppercased())
                .font(.system(size: 8, weight: .semibold))
                .tracking(0.8)
                .foregroundStyle(Theme.gold.opacity(0.8))
                .fixedSize()
            ForEach(equipment.stats) { stat in
                HStack(spacing: 3) {
                    Text(model.text(stat.stat.label))
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(Theme.ash.opacity(0.6))
                    Text(stat.stat.format(stat.milli, signed: false))
                        .font(.system(size: 11, weight: .bold, design: .serif))
                        .foregroundStyle(stat.stat.isMain ? Theme.goldHighlight : Theme.ash)
                }
                .fixedSize()
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity, minHeight: 22)
        .background(Capsule().fill(Color.black.opacity(0.35)))
        .overlay(Capsule().strokeBorder(Theme.gold.opacity(0.45), lineWidth: 1))
    }

    /// The stats in two columns under their label, for the hero wing.
    private var compactStats: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(model.text(.equipmentTotal).uppercased())
                .font(.system(size: 8, weight: .semibold))
                .tracking(0.8)
                .foregroundStyle(Theme.gold.opacity(0.8))
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], alignment: .leading,
                      spacing: 3) {
                ForEach(equipment.stats) { stat in
                    HStack(spacing: 3) {
                        Text(model.text(stat.stat.label))
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(Theme.ash.opacity(0.6))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        Spacer(minLength: 2)
                        Text(stat.stat.format(stat.milli, signed: false))
                            .font(.system(size: 11, weight: .bold, design: .serif))
                            .foregroundStyle(stat.stat.isMain ? Theme.goldHighlight : Theme.ash)
                    }
                }
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.black.opacity(0.35)))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.gold.opacity(0.45), lineWidth: 1))
    }

    // MARK: Style

    static func color(of rarity: Rarity) -> Color {
        switch rarity {
        case .common: return Color(red: 0xC9 / 255, green: 0xBB / 255, blue: 0xA8 / 255)
        case .uncommon: return Color(red: 0x8C / 255, green: 0xC0 / 255, blue: 0x6E / 255)
        case .rare: return Color(red: 0x6E / 255, green: 0xA8 / 255, blue: 0xE0 / 255)
        case .legendary: return Color(red: 0xF2 / 255, green: 0xB8 / 255, blue: 0x4A / 255)
        case .mythic: return Color(red: 0xE0 / 255, green: 0x6E / 255, blue: 0xD0 / 255)
        }
    }

    private static func glyph(of slot: GearSlot) -> Glyph {
        switch slot {
        case .weapon: return .weapon
        case .shield: return .shield
        case .gloves: return .glove
        case .boots: return .boot
        }
    }

    private static func label(of slot: GearSlot) -> UIKey {
        switch slot {
        case .weapon: return .slotWeapon
        case .shield: return .slotShield
        case .gloves: return .slotGloves
        case .boots: return .slotBoots
        }
    }

    private static let plateLight = Theme.stone
    private static let plateDark = Theme.obsidian
}

/// How an offered gear piece compares with the piece the hero wears in the same slot (F5-122, user 2026-12-10): the
/// hero's stats are computed by the engine's own `EquipmentView` twice, as they are and with the offered piece in its
/// slot, on a copy of the run that is only read. Every hero stat is better when higher; the verdict weighs each change
/// relative to the stat's current value. View only, no rules: nothing is bought or swapped here.
struct GearComparison: Equatable {
    struct Change: Equatable, Identifiable {
        let stat: HeroStat
        let deltaMilli: Int
        var id: HeroStat { stat }
    }

    enum Verdict { case better, worse, equal }

    /// The stats that change, in the order of `HeroStat`.
    let changes: [Change]
    let verdict: Verdict

    init?(offer gear: GearInstance, run: RunState?, database: ContentDatabase, balance: BalanceConfig) {
        guard let run, let slot = database[gear.defID]?.gearBaseData?.slot else { return nil }
        var trial = run
        trial.hero.gear[slot.rawValue] = gear
        func values(_ run: RunState) -> [HeroStat: Int] {
            let combat = StatModifierStack(database: database, balance: balance).hero(run).combatStats
            return Dictionary(uniqueKeysWithValues: HeroStat.allCases.map { ($0, $0.milli(in: combat)) })
        }
        let now = values(run), then = values(trial)
        let found: [Change] = HeroStat.allCases.compactMap { stat in
            let delta = (then[stat] ?? 0) - (now[stat] ?? 0)
            return delta == 0 ? nil : Change(stat: stat, deltaMilli: delta)
        }
        changes = found
        let score = found.reduce(0.0) { sum, change in
            let current = Double(abs(now[change.stat] ?? 0))
            // A stat at zero counts against one whole unit of its kind (1 point, 1 %, ×1).
            let unit: Double = change.stat.unit == .percent ? 10 : 1000
            return sum + Double(change.deltaMilli) / max(current, unit)
        }
        verdict = abs(score) < 0.0005 ? .equal : (score > 0 ? .better : .worse)
    }
}

/// The comparison as a badge: a green arrow up for better, a red arrow down for worse, and each stat that changes with
/// its own small arrow.
struct GearComparisonBadge: View {
    let model: AppModel
    let comparison: GearComparison

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 4) {
                Image(systemName: symbol(comparison.verdict))
                    .font(.system(size: 12, weight: .heavy))
                Text(model.text(label(comparison.verdict)))
                    .font(.system(size: 12, weight: .semibold))
            }
            .foregroundStyle(color(comparison.verdict))
            if !comparison.changes.isEmpty {
                FlowLine(spacing: 8) {
                    ForEach(comparison.changes) { change in
                        HStack(spacing: 2) {
                            Image(systemName: change.deltaMilli > 0 ? "arrowtriangle.up.fill" : "arrowtriangle.down.fill")
                                .font(.system(size: 7))
                            Text("\(model.text(change.stat.label)) \(change.stat.format(change.deltaMilli, signed: true))")
                                .font(.system(size: 11).monospacedDigit())
                                .lineLimit(1)
                                .fixedSize()
                        }
                        .foregroundStyle(change.deltaMilli > 0 ? Theme.heal : Theme.warning)
                    }
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func symbol(_ verdict: GearComparison.Verdict) -> String {
        switch verdict {
        case .better: return "arrow.up.circle.fill"
        case .worse: return "arrow.down.circle.fill"
        case .equal: return "equal.circle.fill"
        }
    }

    private func label(_ verdict: GearComparison.Verdict) -> UIKey {
        switch verdict {
        case .better: return .panelGearBetter
        case .worse: return .panelGearWorse
        case .equal: return .panelGearEqual
        }
    }

    private func color(_ verdict: GearComparison.Verdict) -> Color {
        switch verdict {
        case .better: return Theme.heal
        case .worse: return Theme.warning
        case .equal: return Theme.ashDim
        }
    }
}

/// A line of small views that wraps onto the next line when it runs out of width.
struct FlowLine: Layout {
    var spacing: CGFloat = 6
    var lineSpacing: CGFloat = 2

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(width: proposal.width ?? .infinity, subviews: subviews)
        let width = rows.map(\.width).max() ?? 0
        let height = rows.map(\.height).reduce(0, +) + lineSpacing * CGFloat(max(rows.count - 1, 0))
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(width: bounds.width, subviews: subviews) {
            var x = bounds.minX
            for index in row.items {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: y + (row.height - size.height) / 2), proposal: .unspecified)
                x += size.width + spacing
            }
            y += row.height + lineSpacing
        }
    }

    private struct Row { var items: [Int] = []; var width: CGFloat = 0; var height: CGFloat = 0 }

    private func arrange(width: CGFloat, subviews: Subviews) -> [Row] {
        var rows: [Row] = [Row()]
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            let extra = rows[rows.count - 1].items.isEmpty ? size.width : size.width + spacing
            if !rows[rows.count - 1].items.isEmpty && rows[rows.count - 1].width + extra > width {
                rows.append(Row())
            }
            let added = rows[rows.count - 1].items.isEmpty ? size.width : size.width + spacing
            rows[rows.count - 1].items.append(index)
            rows[rows.count - 1].width += added
            rows[rows.count - 1].height = max(rows[rows.count - 1].height, size.height)
        }
        return rows.filter { !$0.items.isEmpty }
    }
}
