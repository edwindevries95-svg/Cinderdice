import Foundation
import SwiftUI

nonisolated enum TileType: String, Codable, CaseIterable, Identifiable {
    case rune = "Rune Tile"
    case ruined = "Ruined Tile"
    case ember = "Ember Tile"
    
    var id: String { rawValue }
    
    var subtitle: String {
        switch self {
        case .rune:
            return "Oude magische inscriptie met resonerende kracht."
        case .ruined:
            return "Verweerd natuursteen van een vergeten beschaving."
        case .ember:
            return "Gespannen steen met gloeiende ondergrondse aderen."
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
    
    func manhattanDistance(to other: GridCoordinate) -> Int {
        abs(column - other.column) + abs(row - other.row)
    }
}

nonisolated struct TileData: Identifiable, Codable, Equatable {
    let id: UUID
    let coordinate: GridCoordinate
    var type: TileType
    var status: TileStatus
    var variantIndex: Int // 0...3 voor unieke visuele variaties per tegeltype
    var heightOffset: Float
    var arcaneResonance: Int // 1...5
    var loreNote: String
    var occupyingPieceID: UUID?
    
    init(
        id: UUID = UUID(),
        coordinate: GridCoordinate,
        type: TileType,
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
        self.status = status
        self.variantIndex = variantIndex
        self.heightOffset = heightOffset
        self.arcaneResonance = arcaneResonance
        self.loreNote = loreNote.isEmpty ? Self.defaultLore(for: type, variant: variantIndex) : loreNote
        self.occupyingPieceID = occupyingPieceID
    }
    
    static func defaultLore(for type: TileType, variant: Int) -> String {
        switch type {
        case .rune:
            let runes = [
                "Zegel van de Eerste Wachter — versterkt aangrenzende spreuken.",
                "Glyf van Astrale Binding — geleidt magische energie zonder verlies.",
                "Inscriptie der Ouden — resoneert bij dobbelsteenworpen van 6.",
                "Kring van Stilte — dempt duistere interferentie op dit veld."
            ]
            return runes[variant % runes.count]
        case .ruined:
            let ruins = [
                "Gebarsten basaltplaat uit de Val van Valen-Khar.",
                "Verzonken hoeksteen met half uitgewiste cartografie.",
                "Verweerde monolietscherf — vereist extra bewegingskracht.",
                "Oude tempelvloer aangetast door eeuwenlange asstormen."
            ]
            return ruins[variant % ruins.count]
        case .ember:
            let embers = [
                "Smeulende kloof — straalt diepe ondergrondse hitte uit.",
                "Vuurader van de Sintelkern — ontwaakt bij nabije eenheden.",
                "Gekristalliseerde magmaspleet met violet-oranje gloed.",
                "Sintelhoeksteen — bron van rauwe arcana-energie."
            ]
            return embers[variant % embers.count]
        }
    }
}