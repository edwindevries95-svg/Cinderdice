import SwiftUI
import CinderCore
import CinderSession
import SwiftData

@main
struct CinderdiceApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            RootView(model: model)
        }
        .defaultSize(width: 1280, height: 800)
        .windowResizability(.contentMinSize)
        // The tabletop sandbox keeps its saved boards in SwiftData (F5-123); the game's own saves are untouched.
        .modelContainer(for: SavedBoardConfiguration.self)
        .commands { TabletopCommands() }
    }
}

/// Shows loading, a loading failure, the start screen or the run screen.
struct RootView: View {
    let model: AppModel

    var body: some View {
        Group {
            switch model.stage {
            case .loading:
                ProgressView(model.text(.loading, in: AppModel.startLanguage))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(EmberBackground())
                    .environment(\.colorScheme, .dark)
            case .failed(let reason):
                Text(model.text(UILine(.loadingFailed, ["reason": reason]), in: AppModel.startLanguage))
                    .foregroundStyle(Theme.warning)
                    .padding(40)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(EmberBackground())
            case .ready(let session):
                switch model.screen {
                case .start: StartView(model: model)
                case .camp: CampView(model: model, session: session)
                case .run: RunView(model: model, session: session)
                case .tabletop: TabletopRoot(model: model)
                }
            }
        }
        .frame(minWidth: 1100, minHeight: 720)
        .task { await model.load() }
    }
}
