import SwiftUI
import CinderCore
import CinderSession

/// The hero's equipment in the dice tray during a fight and its reward (F5-118; user decisions 2026-12-10: in the
/// tray, pieces and total stats). Four slot plates show the piece in each slot (name in its rarity colour, its lines);
/// below them a strip shows the hero's combat stats as the engine computes them. Presentation only.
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
                    ForEach(equipment.slots) { slot in plate(slot).frame(height: 58) }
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
                ForEach(Array(gear.lines.enumerated()), id: \.offset) { _, line in
                    Text(lineText(line))
                        .font(.system(size: 9.5, design: .monospaced))
                        .foregroundStyle(Theme.ash.opacity(0.85))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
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
            ([session.contentName(gear.defID)] + gear.lines.map(lineText)).joined(separator: "\n")
        } ?? model.text(.equipmentEmpty))
    }

    private func lineText(_ line: GearLine) -> String {
        guard let stat = HeroStat(rawValue: line.stat) else { return "\(line.stat) \(line.amountMilli)" }
        return "\(stat.format(line.amountMilli, signed: true)) \(model.text(stat.label))"
    }

    // MARK: Totals

    private var statsStrip: some View {
        HStack(spacing: 10) {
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

    /// The stats in two columns, for the hero wing.
    private var compactStats: some View {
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
