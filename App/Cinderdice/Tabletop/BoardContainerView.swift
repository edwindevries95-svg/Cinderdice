import SwiftUI
import RealityKit

struct BoardContainerView: View {
    @Environment(GameViewModel.self) private var gameViewModel
    
    var body: some View {
        let boardVM = gameViewModel.boardViewModel
        
        ZStack {
            // Deep Obsidian & Mystical Radial Vignette Backdrop
            RadialGradient(
                gradient: Gradient(colors: [
                    Color(red: 0.12, green: 0.08, blue: 0.20),
                    Color(red: 0.04, green: 0.04, blue: 0.06),
                    Color(red: 0.01, green: 0.01, blue: 0.02)
                ]),
                center: .center,
                startRadius: 80,
                endRadius: 850
            )
            .ignoresSafeArea()
            
            // Native 3D RealityKit Viewport (Fixed Isometric Camera, 10x10 Interactive Tiles)
            RealityView { content in
                content.add(boardVM.boardScene.rootEntity)
            }
            .gesture(
                SpatialTapGesture()
                    .targetedToAnyEntity()
                    .onEnded { value in
                        boardVM.onEntityTapped(value.entity)
                    }
            )
            .onContinuousHover { phase in
                switch phase {
                case .active:
                    // Cursor hover feedback is active
                    break
                case .ended:
                    boardVM.onEntityHovered(nil)
                }
            }
            .contextMenu {
                if let targetTile = boardVM.selectedTile {
                    Text("Tegel \(targetTile.coordinate.label) (\(targetTile.type.rawValue))")
                    Divider()
                    Menu("Wijzig Tegeltype") {
                        ForEach(TileType.allCases) { type in
                            Button(type.rawValue) {
                                boardVM.changeTileType(type, for: targetTile.coordinate)
                            }
                        }
                    }
                    Menu("Wijzig Status") {
                        ForEach(TileStatus.allCases) { status in
                            Button(status.rawValue) {
                                boardVM.changeTileStatus(status, for: targetTile.coordinate)
                            }
                        }
                    }
                    Divider()
                    Button("Deselecteer") {
                        gameViewModel.clearSelection()
                    }
                } else {
                    Button("Genereer Nieuw Bord") {
                        gameViewModel.generateNewBoard()
                    }
                    Button("Werp Arcane Dobbelstenen") {
                        gameViewModel.rollDice()
                    }
                }
            }
            
            // Top & Bottom Floating HUD Overlays
            VStack {
                topArcaneBar
                Spacer()
                bottomStatusRibbon
            }
            .padding(20)
        }
    }
    
    private var topArcaneBar: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text("CINDERDICE")
                    .font(.system(size: 16, weight: .bold, design: .serif))
                    .tracking(3.0)
                    .foregroundStyle(AppConfiguration.Palette.mutedGold)
                Text("SANCTUM VAN VALEN-KHAR • 10×10 ARCANE GRID")
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(.secondary)
            }
            
            Spacer()
            
            if let roll = gameViewModel.lastDiceRoll {
                HStack(spacing: 8) {
                    Image(systemName: "die.face.6.fill")
                        .foregroundStyle(AppConfiguration.Palette.warmEmber)
                    Text("\(roll.dieType.rawValue): \(roll.values.map(String.init).joined(separator: " + ")) = \(roll.total)")
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.white)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(.ultraThinMaterial, in: Capsule())
                .overlay(
                    Capsule().stroke(AppConfiguration.Palette.warmEmber.opacity(0.45), lineWidth: 1)
                )
            }
            
            Button {
                gameViewModel.rollDice(count: 2, type: .d6)
            } label: {
                Label("Werp 2d6", systemImage: "dice")
                    .font(.system(size: 12, weight: .semibold))
            }
            .buttonStyle(.borderedProminent)
            .tint(AppConfiguration.Palette.deepViolet)
        }
    }
    
    private var bottomStatusRibbon: some View {
        HStack {
            if let selected = gameViewModel.boardViewModel.selectedTile {
                HStack(spacing: 10) {
                    Text(selected.coordinate.label)
                        .font(.system(size: 13, weight: .bold, design: .monospaced))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(AppConfiguration.Palette.mutedGold.opacity(0.25), in: RoundedRectangle(cornerRadius: 5))
                        .foregroundStyle(AppConfiguration.Palette.mutedGold)
                    
                    Text(selected.type.rawValue)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white)
                    
                    Text("•")
                        .foregroundStyle(.secondary)
                    
                    Text(selected.status.rawValue)
                        .font(.system(size: 12))
                        .foregroundStyle(selected.status.badgeColor)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 10))
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(AppConfiguration.Palette.mutedGold.opacity(0.35), lineWidth: 1)
                )
            } else {
                Text("Klik op een tegel (A1–J10) om te inspecteren • Klik op een speelstuk om bewegingsvelden te tonen")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(.ultraThinMaterial, in: Capsule())
            }
            
            Spacer()
            
            if let banner = gameViewModel.statusBannerMessage {
                Text(banner)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(AppConfiguration.Palette.mutedGold)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(.ultraThinMaterial, in: Capsule())
            }
        }
    }
}