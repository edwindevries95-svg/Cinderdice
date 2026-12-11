import Foundation

nonisolated enum DieType: String, Codable, CaseIterable, Identifiable {
    case d6 = "D6 Arcane"
    case d8 = "D8 Rune"
    case d12 = "D12 Ember"
    case d20 = "D20 Astral"
    
    var id: String { rawValue }
    
    var sides: Int {
        switch self {
        case .d6: return 6
        case .d8: return 8
        case .d12: return 12
        case .d20: return 20
        }
    }
}

nonisolated struct DiceRollResult: Identifiable, Equatable {
    let id = UUID()
    let timestamp = Date()
    let dieType: DieType
    let values: [Int]
    
    var total: Int {
        values.reduce(0, +)
    }
}