import SwiftUI
import SwiftData

struct InspectorView: View {
    @Environment(GameViewModel.self) private var gameViewModel
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \SavedBoardConfiguration.createdAt, order: .reverse) private var savedBoards: [SavedBoardConfiguration]
    
    @State private var presetNameInput: String = ""
    
    var body: some View {
        @Bindable var vm = gameViewModel
        let boardVM = gameViewModel.boardViewModel
        
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                // Mode Picker
                VStack(alignment: .leading, spacing: 8) {
                    Text("MODUS")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundStyle(AppConfiguration.Palette.mutedGold)
                    
                    Picker("Modus", selection: $vm.interactionMode) {
                        ForEach(InteractionMode.allCases) { mode in
                            Text(mode.rawValue).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                }
                
                Divider().overlay(Color.white.opacity(0.08))
                
                // Selected Tile Details
                if let tile = boardVM.selectedTile {
                    selectedTileSection(tile: tile, boardVM: boardVM)
                } else {
                    emptySelectionCard
                }
                
                // Occupying Piece Details (if any)
                if let piece = boardVM.selectedPiece {
                    Divider().overlay(Color.white.opacity(0.08))
                    pieceSection(piece: piece)
                }
                
                Divider().overlay(Color.white.opacity(0.08))
                
                // Board Generation & Persistence Controls
                boardManagementSection
            }
            .padding(18)
        }
        .background(AppConfiguration.Palette.anthracite)
    }
    
    private var emptySelectionCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Geen Tegel Geselecteerd", systemImage: "square.grid.3x3")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)
            
            Text("Selecteer een tegel op het 10×10 speelbord (A1 t/m J10) om eigenschappen, runen-resonantie en status te bekijken of aan te passen.")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppConfiguration.Palette.obsidian.opacity(0.75), in: RoundedRectangle(cornerRadius: 10))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(Color.white.opacity(0.07), lineWidth: 1)
        )
    }
    
    @ViewBuilder
    private func selectedTileSection(tile: TileData, boardVM: BoardViewModel) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("TEGEL INSPECTIE")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundStyle(AppConfiguration.Palette.mutedGold)
                    Text("Coördinaat \(tile.coordinate.label)")
                        .font(.system(size: 18, weight: .bold, design: .serif))
                        .foregroundStyle(.white)
                }
                Spacer()
                Button {
                    gameViewModel.clearSelection()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("Deselecteer tegel")
            }
            
            // Core Properties Grid
            VStack(spacing: 8) {
                propertyRow(label: "Tegeltype", value: tile.type.rawValue, color: tile.type.accentColor)
                propertyRow(label: "Status", value: tile.status.rawValue, color: tile.status.badgeColor)
                propertyRow(label: "Bewegingskost", value: "\(tile.type.movementCost) AP", color: .white)
                propertyRow(label: "Arcane Resonantie", value: String(repeating: "✦", count: tile.arcaneResonance), color: AppConfiguration.Palette.mysticPurple)
            }
            .padding(12)
            .background(AppConfiguration.Palette.obsidian.opacity(0.75), in: RoundedRectangle(cornerRadius: 10))
            
            // Lore & Gameplay Description
            VStack(alignment: .leading, spacing: 4) {
                Text("ARCANE INFORMATIE")
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundStyle(.secondary)
                Text(tile.loreNote)
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.88))
                    .fixedSize(horizontal: false, vertical: true)
            }
            
            // Tile Editor Controls (active in Editor mode or quick-edit)
            if gameViewModel.interactionMode == .tileEditor {
                VStack(alignment: .leading, spacing: 10) {
                    Text("TEGEL AANPASSEN")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundStyle(AppConfiguration.Palette.warmEmber)
                    
                    Picker("Type", selection: Binding(
                        get: { tile.type },
                        set: { boardVM.changeTileType($0, for: tile.coordinate) }
                    )) {
                        ForEach(TileType.allCases) { type in
                            Text(type.rawValue).tag(type)
                        }
                    }
                    
                    Picker("Status", selection: Binding(
                        get: { tile.status },
                        set: { boardVM.changeTileStatus($0, for: tile.coordinate) }
                    )) {
                        ForEach(TileStatus.allCases) { status in
                            Text(status.rawValue).tag(status)
                        }
                    }
                }
                .padding(12)
                .background(AppConfiguration.Palette.deepViolet.opacity(0.22), in: RoundedRectangle(cornerRadius: 10))
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(AppConfiguration.Palette.mysticPurple.opacity(0.4), lineWidth: 1)
                )
            }
        }
    }
    
    private func pieceSection(piece: PieceModel) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("AANWEZIG SPEELSTUK")
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .foregroundStyle(AppConfiguration.Palette.mutedGold)
            
            VStack(alignment: .leading, spacing: 6) {
                Text(piece.name)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(.white)
                Text("\(piece.archetype.rawValue) • \(piece.faction.rawValue)")
                    .font(.system(size: 11))
                    .foregroundStyle(piece.archetype.accentColor)
                Text("Bereik: \(piece.archetype.baseMovementRange) velden • Klik op een blauw gemarkeerde tegel om te verplaatsen.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(AppConfiguration.Palette.obsidian.opacity(0.75), in: RoundedRectangle(cornerRadius: 10))
        }
    }
    
    private var boardManagementSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("BORD & CONFIGURATIES")
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .foregroundStyle(AppConfiguration.Palette.mutedGold)
            
            HStack(spacing: 8) {
                Button("Nieuw Bord") {
                    gameViewModel.generateNewBoard()
                }
                .buttonStyle(.bordered)
                
                Button("Sanctum Reset") {
                    gameViewModel.resetToDefaultLayout()
                }
                .buttonStyle(.bordered)
            }
            
            // Save current 10x10 board state to SwiftData
            HStack(spacing: 6) {
                TextField("Naam bordconfiguratie...", text: $presetNameInput)
                    .textFieldStyle(.roundedBorder)
                
                Button("Opslaan") {
                    gameViewModel.saveCurrentBoard(name: presetNameInput, context: modelContext)
                    presetNameInput = ""
                }
                .disabled(presetNameInput.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            
            if !savedBoards.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("OPGESLAGEN BORDEN")
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.secondary)
                    
                    ForEach(savedBoards) { config in
                        HStack {
                            Button(config.name) {
                                gameViewModel.loadBoardConfiguration(config)
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(.white)
                            
                            Spacer()
                            
                            Button {
                                try? gameViewModel.persistenceManager.deleteConfiguration(config, context: modelContext)
                            } label: {
                                Image(systemName: "trash")
                                    .font(.system(size: 11))
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.vertical, 4)
                        .padding(.horizontal, 8)
                        .background(AppConfiguration.Palette.obsidian.opacity(0.5), in: RoundedRectangle(cornerRadius: 6))
                    }
                }
            }
        }
    }
    
    private func propertyRow(label: String, value: String, color: Color) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(color)
        }
    }
}