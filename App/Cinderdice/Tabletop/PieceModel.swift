import Foundation
import SwiftUI

nonisolated enum PieceArchetype: String, Codable, CaseIterable, Identifiable {
    case cinderWarden = "Cinder Warden"
    case runeWeaver = "Rune Weaver"
    case obsidianGolem = "Obsidian Golem"
    case shadowScout = "Shadow Scout"
    
    var id: String { rawValue }
    
    var baseMovementRange: Int {
        switch self {
        case .cinderWarden: return 3
        case .runeWeaver: return 2
        case .obsidianGolem: return 2
        case .shadowScout: return 4
        }
    }
    
    var accentColor: Color {
        switch self {
        case .cinderWarden: return AppConfiguration.Palette.warmEmber
        case .runeWeaver: return AppConfiguration.Palette.arcaneBlue
        case .obsidianGolem: return AppConfiguration.Palette.mutedGold
        case .shadowScout: return AppConfiguration.Palette.mysticPurple
        }
    }
}

nonisolated enum PlayerFaction: String, Codable, CaseIterable {
    case ashenOrder = "Ashen Order"
    case violetCoven = "Violet Coven"
}

nonisolated struct PieceModel: Identifiable, Codable, Equatable {
    let id: UUID
    var name: String
    var archetype: PieceArchetype
    var faction: PlayerFaction
    var coordinate: GridCoordinate
    var health: Int
    var maxHealth: Int
    
    init(
        id: UUID = UUID(),
        name: String,
        archetype: PieceArchetype,
        faction: PlayerFaction,
        coordinate: GridCoordinate,
        health: Int = 10
    ) {
        self.id = id
        self.name = name
        self.archetype = archetype
        self.faction = faction
        self.coordinate = coordinate
        self.health = health
        self.maxHealth = health
    }
}