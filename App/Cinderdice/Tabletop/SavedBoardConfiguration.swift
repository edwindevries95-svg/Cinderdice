import Foundation
import SwiftData

@Model
final class SavedBoardConfiguration {
    @Attribute(.unique) var id: UUID
    var name: String
    var createdAt: Date
    var updatedAt: Date
    var serializedTilesJSON: Data
    
    init(id: UUID = UUID(), name: String, serializedTilesJSON: Data) {
        self.id = id
        self.name = name
        self.createdAt = Date()
        self.updatedAt = Date()
        self.serializedTilesJSON = serializedTilesJSON
    }
}