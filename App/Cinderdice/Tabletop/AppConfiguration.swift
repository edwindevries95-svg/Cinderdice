import Foundation
import SwiftUI

nonisolated enum AppConfiguration {
    static let appName = "Cinderdice"
    static let subtitle = "Arcane Tabletop Engine"
    
    // Board Grid Constants
    static let gridColumns = 10
    static let gridRows = 10
    static let totalTiles = gridColumns * gridRows
    
    // 3D Spatial Dimensions (in meters for RealityKit)
    static let tileSize: Float = 0.16
    static let tileGap: Float = 0.012
    static let tileHeight: Float = 0.036
    static let basePlinthThickness: Float = 0.14
    static let boardStep: Float = tileSize + tileGap
    static let totalBoardSpan: Float = Float(gridColumns) * boardStep - tileGap
    /// The span of a board of `size` × `size` tiles: the sandbox is 10 × 10, the run's board as large as the engine's
    /// square (7 × 7 for 24 tiles, F5-123), so the outer track holds exactly the engine's tiles.
    static func boardSpan(size: Int) -> Float { Float(size) * boardStep - tileGap }
    
    // Isometric Camera Rig
    static let cameraDistance: Float = 2.45
    static let cameraPitchDegrees: Float = 44.0
    static let cameraYawDegrees: Float = 45.0
    
    // Theme Colors (Ancient Dark Fantasy Palette)
    nonisolated enum Palette {
        static let obsidian = Color(red: 0.05, green: 0.05, blue: 0.07)
        static let anthracite = Color(red: 0.10, green: 0.10, blue: 0.13)
        static let weatheredStone = Color(red: 0.22, green: 0.21, blue: 0.24)
        static let deepViolet = Color(red: 0.28, green: 0.12, blue: 0.48)
        static let mysticPurple = Color(red: 0.56, green: 0.24, blue: 0.88)
        static let arcaneBlue = Color(red: 0.18, green: 0.55, blue: 0.92)
        static let mutedGold = Color(red: 0.76, green: 0.61, blue: 0.31)
        static let warmEmber = Color(red: 0.95, green: 0.42, blue: 0.12)
    }
}