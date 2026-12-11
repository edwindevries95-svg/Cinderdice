import SwiftUI
import RealityKit

struct BoardContainerView: View {
    @Environment(GameViewModel.self) private var gameViewModel
    
    var body: some View {
        let boardVM = gameViewModel.boardViewModel
        
        ZStack {
            // Deep Dark Fantasy Arena Backdrop
            RadialGradient(
                gradient: Gradient(colors: [
                    Color(red: 0.13, green: 0.10, blue: 0.18),
                    Color(red: 0.05, green: 0.05, blue: 0.07),
                    Color(red: 0.02, green: 0.02, blue: 0.03)
                ]),
                center: .center,
                startRadius: 90,
                endRadius: 880
            )
            .ignoresSafeArea()
            
            // 3D RealityKit Diamond-Isometric Tabletop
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
            .contextMenu {
                if let targetTile = boardVM.selectedTile {
                    Text("Tegel \(targetTile.coordinate.label) • \(targetTile.zone.rawValue)")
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
                    Button("Werp Dobbelstenen") {
                        gameViewModel.rollDice()
                    }
                }
            }
            
            // Tactile Game HUD (Top Relics, Bottom-Left Event Log, Bottom-Center ROLL Button)
            VStack {
                topRelicAndHeaderBar
                Spacer()
                bottomActionAndLogBar
            }
            .padding(22)
        }
    }
    
    private var topRelicAndHeaderBar: some View {
        HStack(alignment: .top) {
            // Top-Left Active Arcane Sigils / Relics Strip
            HStack(spacing: 8) {
                relicBadge(icon: "flame.fill", tint: AppConfiguration.Palette.warmEmber, label: "Sintelzegel")
                relicBadge(icon: "sparkles", tint: AppConfiguration.Palette.arcaneBlue, label: "Runenfocus")
                relicBadge(icon: "shield.lefthalf.filled", tint: AppConfiguration.Palette.mutedGold, label: "Steenwacht")
            }
            
            Spacer()
            
            VStack(alignment: .trailing, spacing: 2) {
                Text("CINDERDICE")
                    .font(.system(size: 15, weight: .bold, design: .serif))
                    .tracking(3)
                    .foregroundStyle(AppConfiguration.Palette.mutedGold)
                Text("10×10 RING & VERZONKEN SANCTUM")
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(.secondary)
            }
        }
    }
    
    private func relicBadge(icon: String, tint: Color, label: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(tint)
            Text(label)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white.opacity(0.9))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(AppConfiguration.Palette.anthracite.opacity(0.9), in: RoundedRectangle(cornerRadius: 8))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(tint.opacity(0.45), lineWidth: 1.2)
        )
    }
    
    private var bottomActionAndLogBar: some View {
        ZStack(alignment: .bottom) {
            HStack(alignment: .bottom) {
                // Bottom-Left Compact Event / Coordinate Feed
                VStack(alignment: .leading, spacing: 5) {
                    if let selected = gameViewModel.boardViewModel.selectedTile {
                        Text("[\(selected.coordinate.label)] \(selected.type.rawValue) — \(selected.zone.rawValue)")
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundStyle(AppConfiguration.Palette.mutedGold)
                        Text(selected.loreNote)
                            .font(.system(size: 11))
                            .foregroundStyle(.white.opacity(0.85))
                            .lineLimit(2)
                    } else {
                        Text("• Selecteer een vak op de buitenring of in de verzonken arena (A1–J10)")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                    
                    if let roll = gameViewModel.lastDiceRoll {
                        Text("• Worp (\(roll.dieType.rawValue)): \(roll.values.map(String.init).joined(separator: " + ")) = \(roll.total)")
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                            .foregroundStyle(AppConfiguration.Palette.warmEmber)
                    }
                }
                .padding(12)
                .frame(maxWidth: 360, alignment: .leading)
                .background(AppConfiguration.Palette.obsidian.opacity(0.78), in: RoundedRectangle(cornerRadius: 10))
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(Color.white.opacity(0.08), lineWidth: 1)
                )
                
                Spacer()
            }
            
            // Bottom-Center Prominent Stone ROLL Button (Spacebar shortcut)
            Button {
                gameViewModel.rollDice(count: 2, type: .d6)
            } label: {
                VStack(spacing: 3) {
                    Text("ROLL")
                        .font(.system(size: 20, weight: .heavy, design: .serif))
                        .tracking(2.5)
                        .foregroundStyle(.white)
                    
                    Text("SPACE")
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 2)
                        .background(Color.black.opacity(0.45), in: RoundedRectangle(cornerRadius: 4))
                        .foregroundStyle(AppConfiguration.Palette.mutedGold)
                }
                .frame(width: 170, height: 58)
                .background(
                    LinearGradient(
                        colors: [
                            Color(red: 0.25, green: 0.24, blue: 0.29),
                            Color(red: 0.14, green: 0.13, blue: 0.17)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    in: RoundedRectangle(cornerRadius: 12)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(AppConfiguration.Palette.mutedGold.opacity(0.65), lineWidth: 2)
                )
                .shadow(color: .black.opacity(0.65), radius: 12, y: 6)
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.space, modifiers: [])
        }
    }
}