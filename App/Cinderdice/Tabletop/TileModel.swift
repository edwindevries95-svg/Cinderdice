import Foundation
import SwiftUI

nonisolated enum TileType: String, Codable, CaseIterable, Identifiable {
    case rune = "Rune Tile"
    case ruined = "Ruined Tile"
    case ember = "Ember Tile"
    
    var id: String { rawValue }
    
    var subtitle: String {
        switch self {
        case .rune: return "Oude magische inscriptie op de loopbaan."
        case .ruined: return "Verweerde stenen plaat van de vergeten arena."
        case .ember: return "Smeulende tegel verbonden met de kern."
        }
    }
    
    var movementCost: Int {
        switch self {
        case .rune: return 1
        case .ruined: return 2
        case .ember: return 1
        }
    }
    
    var accentColor: Color {
        switch self {
        case .rune: return AppConfiguration.Palette.arcaneBlue
        case .ruined: return AppConfiguration.Palette.mutedGold
        case .ember: return AppConfiguration.Palette.warmEmber
        }
    }
}

nonisolated enum BoardZone: String, Codable {
    case outerTrack = "Buitenste Loopring"
    case cornerLandmark = "Hoekbastion"
    case innerSanctum = "Verzonken Arena"
    case sanctumWall = "Arenamuur"
}

nonisolated enum TileStatus: String, Codable, CaseIterable, Identifiable {
    case normal = "Normaal"
    case selected = "Geselecteerd"
    case availableMovement = "Beschikbare Zet"
    case specialTile = "Speciale Tegel"
    case obstacle = "Obstakel"
    case restrictedArea = "Verboden Zone"
    
    var id: String { rawValue }
    
    var badgeColor: Color {
        switch self {
        case .normal: return .gray
        case .selected: return AppConfiguration.Palette.mutedGold
        case .availableMovement: return AppConfiguration.Palette.arcaneBlue
        case .specialTile: return AppConfiguration.Palette.mysticPurple
        case .obstacle: return Color(red: 0.45, green: 0.42, blue: 0.40)
        case .restrictedArea: return Color(red: 0.85, green: 0.22, blue: 0.24)
        }
    }
}

nonisolated struct GridCoordinate: Hashable, Codable, CustomStringConvertible {
    let column: Int // 0...9 -> A...J
    let row: Int    // 0...9 -> 1...10
    
    static let columnLetters = ["A", "B", "C", "D", "E", "F", "G", "H", "I", "J"]
    
    var label: String {
        let colChar = (0..<Self.columnLetters.count).contains(column) ? Self.columnLetters[column] : "?"
        return "\(colChar)\(row + 1)"
    }
    
    var description: String { label }
    
    var isOuterTrack: Bool {
        column == 0 || column == 9 || row == 0 || row == 9
    }
    
    var isCorner: Bool {
        (column == 0 || column == 9) && (row == 0 || row == 9)
    }
    
    var isInnerSanctum: Bool {
        (2...7).contains(column) && (2...7).contains(row)
    }

    // The same on a board of `size` × `size` (F5-123: the run's board is as large as the engine's square).
    func onOuterTrack(size: Int) -> Bool {
        column == 0 || column == size - 1 || row == 0 || row == size - 1
    }

    func onCorner(size: Int) -> Bool {
        (column == 0 || column == size - 1) && (row == 0 || row == size - 1)
    }

    func inSanctum(size: Int) -> Bool {
        column >= 2 && column <= size - 3 && row >= 2 && row <= size - 3
    }
}

nonisolated struct TileData: Identifiable, Codable, Equatable {
    let id: UUID
    let coordinate: GridCoordinate
    var type: TileType
    var zone: BoardZone
    var status: TileStatus
    var variantIndex: Int
    var heightOffset: Float
    var arcaneResonance: Int
    var loreNote: String
    var occupyingPieceID: UUID?
    
    init(
        id: UUID = UUID(),
        coordinate: GridCoordinate,
        type: TileType,
        zone: BoardZone = .outerTrack,
        status: TileStatus = .normal,
        variantIndex: Int = 0,
        heightOffset: Float = 0.0,
        arcaneResonance: Int = 1,
        loreNote: String = "",
        occupyingPieceID: UUID? = nil
    ) {
        self.id = id
        self.coordinate = coordinate
        self.type = type
        self.zone = zone
        self.status = status
        self.variantIndex = variantIndex
        self.heightOffset = heightOffset
        self.arcaneResonance = arcaneResonance
        self.loreNote = loreNote.isEmpty ? Self.defaultLore(for: type, zone: zone, variant: variantIndex) : loreNote
        self.occupyingPieceID = occupyingPieceID
    }
    
    static func defaultLore(for type: TileType, zone: BoardZone, variant: Int) -> String {
        if zone == .cornerLandmark {
            return "Hoekbastion van de Loopring — herstelt arcane lading of opent een reliek-cache."
        }
        if zone == .innerSanctum {
            return "Verzonken Boss-Arena — verhoogde magische druk rond de geketende wachters."
        }
        switch type {
        case .rune:
            return "Runenveld op de buitenring — versterkt dobbelsteenworpen en spreukresonantie."
        case .ruined:
            return "Verweerde steentegel met oude inscripties en verhoogde bewegingsweerstand."
        case .ember:
            return "Sinteltegel — smeult met ondergrondse hitte die de centrale arena voedt."
        }
    }
}