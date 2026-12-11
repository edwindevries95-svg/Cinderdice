import Foundation
import SwiftData

@MainActor
final class PersistenceManager {
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()
    
    func saveConfiguration(name: String, tiles: [TileData], context: ModelContext) throws {
        let data = try encoder.encode(tiles)
        let config = SavedBoardConfiguration(name: name, serializedTilesJSON: data)
        context.insert(config)
        try context.save()
    }
    
    func decodeTiles(from config: SavedBoardConfiguration) throws -> [TileData] {
        try decoder.decode([TileData].self, from: config.serializedTilesJSON)
    }
    
    func deleteConfiguration(_ config: SavedBoardConfiguration, context: ModelContext) throws {
        context.delete(config)
        try context.save()
    }
}