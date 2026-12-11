import SwiftUI
import CinderSession

/// The tabletop sandbox (F5-123, the user's own RealityKit design; was its `ContentView`): the floating 10 × 10 stone
/// board with its inspector, tile editor and saved boards. A free board to look at and try things on, beside the game:
/// nothing here touches a run. Reached from the camp; a slim bar on top leads back and opens the settings.
struct TabletopView: View {
    let model: AppModel
    @Environment(GameViewModel.self) private var gameViewModel
    @State private var showTitleOverlay: Bool = false
    @State private var showSettings = false

    var body: some View {
        ZStack {
            HSplitView {
                BoardContainerView()
                    .frame(minWidth: 740, maxWidth: .infinity, maxHeight: .infinity)

                if gameViewModel.isInspectorVisible {
                    InspectorView()
                        .frame(minWidth: 300, idealWidth: 340, maxWidth: 400, maxHeight: .infinity)
                }
            }

            if showTitleOverlay {
                MainMenuView {
                    withAnimation(.easeOut(duration: 0.35)) {
                        showTitleOverlay = false
                    }
                }
                .transition(.opacity)
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) { bar }
        .background(AppConfiguration.Palette.obsidian)
        .environment(\.colorScheme, .dark)
        // Esc deselects, as the sandbox's own menu did; only while the sandbox is on screen.
        .background {
            Button("") { gameViewModel.clearSelection() }
                .keyboardShortcut(.cancelAction)
                .hidden()
        }
    }

    /// Back to the camp, the settings and the inspector switch.
    private var bar: some View {
        HStack(spacing: 10) {
            Button {
                model.screen = .camp
            } label: {
                Label(model.text(.runBackToCamp), systemImage: "chevron.left")
            }
            .buttonStyle(.bordered)

            Spacer()

            Button {
                showSettings = true
            } label: {
                Image(systemName: "gearshape.fill")
            }
            .buttonStyle(.bordered)
            .popover(isPresented: $showSettings, arrowEdge: .bottom) { SettingsView() }

            Button {
                withAnimation(.easeInOut(duration: 0.2)) { gameViewModel.isInspectorVisible.toggle() }
            } label: {
                Image(systemName: "sidebar.right")
            }
            .buttonStyle(.bordered)
        }
        .controlSize(.small)
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .background(AppConfiguration.Palette.anthracite)
    }
}

/// Builds the sandbox's model once, when the sandbox is first shown (not on every redraw of the root: it builds a
/// whole RealityKit scene), and offers it to the Tabletop menu.
struct TabletopRoot: View {
    let model: AppModel
    @State private var game: GameViewModel?

    var body: some View {
        Group {
            if let game {
                TabletopView(model: model)
                    .environment(game)
                    .focusedSceneValue(\.tabletop, game)
            } else {
                AppConfiguration.Palette.obsidian
            }
        }
        .task { if game == nil { game = GameViewModel() } }
    }
}

extension FocusedValues {
    /// The sandbox's model while the sandbox is on screen; the Tabletop menu works on it.
    @Entry var tabletop: GameViewModel?
}

/// The sandbox's menu (the user's own commands), enabled only while the sandbox is on screen. Shortcuts that the game
/// already uses (⌘N for a new run, Esc) are moved or left to the sandbox itself.
struct TabletopCommands: Commands {
    @FocusedValue(\.tabletop) private var game

    var body: some Commands {
        CommandMenu("Tabletop") {
            Button("Nieuw Arcane Bord Genereren") { game?.generateNewBoard() }
                .keyboardShortcut("n", modifiers: [.command, .option])
                .disabled(game == nil)

            Button("Standaard Bord Herstellen") { game?.resetToDefaultLayout() }
                .keyboardShortcut("r", modifiers: [.command, .shift])
                .disabled(game == nil)

            Divider()

            Button("Werp Arcane Dobbelstenen (2d6)") { game?.rollDice(count: 2) }
                .keyboardShortcut("d", modifiers: [.command])
                .disabled(game == nil)

            Button("Toon/Verberg Zijpaneel") {
                withAnimation(.easeInOut(duration: 0.2)) { game?.isInspectorVisible.toggle() }
            }
            .keyboardShortcut("i", modifiers: [.command, .option])
            .disabled(game == nil)
        }
    }
}
