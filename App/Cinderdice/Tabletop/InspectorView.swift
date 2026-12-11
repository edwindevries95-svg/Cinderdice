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
            VStack(alignment: .leading, spacing: 16) {
                // Top RPG Dice & Health Header (matching reference right-sidebar top)
                rpgHeaderCard
                
                // Active Rune / Equipment Slots Row
                equipmentSlotsRow
                
                Divider().overlay(Color.white.opacity(0.08))
                
                // Mode Switcher
                Picker("Modus", selection: $vm.interactionMode) {
                    ForEach(InteractionMode.allCases) { mode in
                        Text(mode.rawValue).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                
                // Selected Tile Inspector
                if let tile = boardVM.selectedTile {
                    selectedTileSection(tile: tile, boardVM: boardVM)
                } else {
                    emptySelectionCard
                }
                
                if let piece = boardVM.selectedPiece {
                    pieceSection(piece: piece)
                }
                
                Divider().overlay(Color.white.opacity(0.08))
                
                // Board Presets & SwiftData Persistence
                boardManagementSection
            }
            .padding(16)
        }
        .background(AppConfiguration.Palette.anthracite)
    }
    
    private var rpgHeaderCard: some View {
        VStack(spacing: 10) {
            HStack(spacing: 12) {
                // Die Result Box
                ZStack {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(AppConfiguration.Palette.obsidian)
                        .frame(width: 46, height: 46)
                        .overlay(
                            RoundedRectangle(cornerRadius: 8)
                                .stroke(AppConfiguration.Palette.mutedGold.opacity(0.6), lineWidth: 1.5)
                        )
                    Text("\(gameViewModel.lastDiceRoll?.total ?? 6)")
                        .font(.system(size: 20, weight: .heavy, design: .monospaced))
                        .foregroundStyle(.white)
                }
                
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("ASHEN WARDEN")
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundStyle(AppConfiguration.Palette.mutedGold)
                        Spacer()
                        Text("1000 / 1000")
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundStyle(.green)
                    }
                    
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            RoundedRectangle(cornerRadius: 4)
                                .fill(Color.black.opacity(0.6))
                            RoundedRectangle(cornerRadius: 4)
                                .fill(
                                    LinearGradient(
                                        colors: [Color(red: 0.18, green: 0.72, blue: 0.34), Color(red: 0.12, green: 0.52, blue: 0.24)],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                                .frame(width: geo.size.width)
                        }
                    }
                    .frame(height: 10)
                }
            }
        }
        .padding(12)
        .background(AppConfiguration.Palette.obsidian.opacity(0.8), in: RoundedRectangle(cornerRadius: 10))
    }
    
    private var equipmentSlotsRow: some View {
        HStack(spacing: 8) {
            slotBox(cost: "4", icon: "flame.fill", color: AppConfiguration.Palette.warmEmber)
            slotBox(cost: "6", icon: "wand.and.stars", color: AppConfiguration.Palette.arcaneBlue)
            slotBox(cost: "5", icon: "shield.fill", color: AppConfiguration.Palette.mysticPurple)
            slotBox(cost: "6", icon: "scroll.fill", color: AppConfiguration.Palette.mutedGold)
        }
    }
    
    private func slotBox(cost: String, icon: String, color: Color) -> some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 8)
                .fill(AppConfiguration.Palette.obsidian)
                .frame(height: 52)
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(color.opacity(0.55), lineWidth: 1.5)
                )
            
            Image(systemName: icon)
                .font(.system(size: 18))
                .foregroundStyle(color)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            
            Text(cost)
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .padding(.horizontal, 5)
                .padding(.vertical, 2)
                .background(Color.black.opacity(0.75), in: RoundedRectangle(cornerRadius: 4))
                .foregroundStyle(.white)
                .padding(4)
        }
    }
    
    private var emptySelectionCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("TEGEL INSPECTIE (A1–J10)")
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .foregroundStyle(AppConfiguration.Palette.mutedGold)
            Text("Klik op een tegel van de buitenste loopbaan of de verzonken arena om de eigenschappen te bekijken.")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppConfiguration.Palette.obsidian.opacity(0.75), in: RoundedRectangle(cornerRadius: 10))
    }
    
    @ViewBuilder
    private func selectedTileSection(tile: TileData, boardVM: BoardViewModel) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("TEGEL \(tile.coordinate.label)")
                        .font(.system(size: 16, weight: .bold, design: .serif))
                        .foregroundStyle(.white)
                    Text(tile.zone.rawValue)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(AppConfiguration.Palette.mutedGold)
                }
                Spacer()
                Button {
                    gameViewModel.clearSelection()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
            
            VStack(spacing: 7) {
                propertyRow(label: "Type", value: tile.type.rawValue, color: tile.type.accentColor)
                propertyRow(label: "Status", value: tile.status.rawValue, color: tile.status.badgeColor)
                propertyRow(label: "Bewegingskost", value: "\(tile.type.movementCost) AP", color: .white)
                propertyRow(label: "Resonantie", value: String(repeating: "✦", count: tile.arcaneResonance), color: AppConfiguration.Palette.mysticPurple)
            }
            .padding(10)
            .background(AppConfiguration.Palette.obsidian.opacity(0.75), in: RoundedRectangle(cornerRadius: 8))
            
            Text(tile.loreNote)
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.85))
                .fixedSize(horizontal: false, vertical: true)
            
            if gameViewModel.interactionMode == .tileEditor {
                VStack(alignment: .leading, spacing: 8) {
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
                .padding(10)
                .background(AppConfiguration.Palette.deepViolet.opacity(0.22), in: RoundedRectangle(cornerRadius: 8))
            }
        }
    }
    
    private func pieceSection(piece: PieceModel) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("EENHEID OP DIT VELD")
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .foregroundStyle(AppConfiguration.Palette.mutedGold)
            Text("\(piece.name) (\(piece.archetype.rawValue))")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(.white)
            Text("Bewegingsbereik: \(piece.archetype.baseMovementRange) tegels")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppConfiguration.Palette.obsidian.opacity(0.75), in: RoundedRectangle(cornerRadius: 8))
    }
    
    private var boardManagementSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("BORD & CONFIGURATIES")
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .foregroundStyle(AppConfiguration.Palette.mutedGold)
            
            HStack(spacing: 8) {
                Button("Nieuwe Ring") { gameViewModel.generateNewBoard() }
                    .buttonStyle(.bordered)
                Button("Sanctum Reset") { gameViewModel.resetToDefaultLayout() }
                    .buttonStyle(.bordered)
            }
            
            HStack(spacing: 6) {
                TextField("Naam bord...", text: $presetNameInput)
                    .textFieldStyle(.roundedBorder)
                Button("Opslaan") {
                    gameViewModel.saveCurrentBoard(name: presetNameInput, context: modelContext)
                    presetNameInput = ""
                }
                .disabled(presetNameInput.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            
            ForEach(savedBoards) { config in
                HStack {
                    Button(config.name) { gameViewModel.loadBoardConfiguration(config) }
                        .buttonStyle(.plain)
                        .foregroundStyle(.white)
                    Spacer()
                    Button {
                        try? gameViewModel.persistenceManager.deleteConfiguration(config, context: modelContext)
                    } label: {
                        Image(systemName: "trash").font(.system(size: 11)).foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
                .padding(6)
                .background(AppConfiguration.Palette.obsidian.opacity(0.5), in: RoundedRectangle(cornerRadius: 6))
            }
        }
    }
    
    private func propertyRow(label: String, value: String, color: Color) -> some View {
        HStack {
            Text(label).font(.system(size: 11)).foregroundStyle(.secondary)
            Spacer()
            Text(value).font(.system(size: 11, weight: .semibold)).foregroundStyle(color)
        }
    }
}