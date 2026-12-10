import SwiftUI
import CinderCore

/// The look of a board tile (F5-119, P2_4_VISUAL_DESIGN §2.3): its colour family and its glyph. Presentation only:
/// which tile lies where, and what it does, comes from the engine. A tile the app does not know yet (a new pack)
/// gets the quiet family and a plain mark.
nonisolated enum TileFamily: String, CaseIterable, Sendable {
    case gate, fortune, chance, combat, doom, trade, forge, rest

    var color: Color {
        switch self {
        case .gate: return Color(red: 0xF3 / 255, green: 0xDC / 255, blue: 0xA0 / 255)
        case .fortune: return Color(red: 0xE6 / 255, green: 0xC1 / 255, blue: 0x5A / 255)
        case .chance: return Color(red: 0x5F / 255, green: 0xB3 / 255, blue: 0xA3 / 255)
        case .combat: return Color(red: 0xD0 / 255, green: 0x45 / 255, blue: 0x3A / 255)
        case .doom: return Color(red: 0x9A / 255, green: 0x6A / 255, blue: 0xE0 / 255)
        case .trade: return Color(red: 0xE3 / 255, green: 0x9A / 255, blue: 0x3B / 255)
        case .forge: return Color(red: 0xE8 / 255, green: 0x6E / 255, blue: 0x30 / 255)
        case .rest: return Color(red: 0x9A / 255, green: 0x94 / 255, blue: 0x88 / 255)
        }
    }
}

nonisolated enum TileArt {
    static func family(_ id: ContentID) -> TileFamily {
        switch id.rawValue {
        case "tile.gate": return .gate
        case "tile.omen", "tile.blessing_shrine", "tile.rite_stone": return .fortune
        case "tile.gamblers_crypt", "tile.fortune_wheel", "tile.gamblers_alcove": return .chance
        case "tile.blood_path", "tile.duel_ring", "tile.elite_camp": return .combat
        case "tile.doom", "tile.boss_shadow", "tile.cursed_shrine": return .doom
        case "tile.shop", "tile.night_market", "tile.wandering_trader": return .trade
        case "tile.crucible", "tile.builder_field": return .forge
        default: return .rest
        }
    }

    static func glyph(_ id: ContentID) -> Glyph {
        switch id.rawValue {
        case "tile.gate": return .gate
        case "tile.builder_field": return .beacon
        case "tile.night_market": return .moonLantern
        case "tile.gamblers_crypt", "tile.gamblers_alcove": return .cards
        case "tile.blood_path": return .blade
        case "tile.duel_ring": return .swords
        case "tile.elite_camp": return .skull
        case "tile.boss_shadow": return .eclipse
        case "tile.doom", "tile.cursed_shrine": return .crackedEye
        case "tile.omen": return .eye
        case "tile.blessing_shrine": return .candle
        case "tile.rite_stone": return .rune
        case "tile.fortune_wheel": return .wheel
        case "tile.shop", "tile.wandering_trader": return .pouch
        case "tile.crucible": return .crucible
        case "tile.quiet_road": return .road
        default: return .blank
        }
    }

    static func color(_ id: ContentID) -> Color { family(id).color }
}
