import SwiftUI

struct MainMenuView: View {
    @Environment(GameViewModel.self) private var gameViewModel
    let onStartSession: () -> Void
    
    var body: some View {
        ZStack {
            AppConfiguration.Palette.obsidian.ignoresSafeArea()
            
            VStack(spacing: 24) {
                VStack(spacing: 8) {
                    Text("CINDERDICE")
                        .font(.system(size: 42, weight: .bold, design: .serif))
                        .tracking(8)
                        .foregroundStyle(AppConfiguration.Palette.mutedGold)
                    
                    Text("ANCIENT ARCANE TABLETOP")
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .tracking(3)
                        .foregroundStyle(AppConfiguration.Palette.mysticPurple)
                }
                
                Text("Betreed het zwevende 10×10 stenen sanctum van Valen-Khar.")
                    .font(.system(size: 14))
                    .foregroundStyle(.secondary)
                
                HStack(spacing: 16) {
                    Button("Open Speelbord") {
                        onStartSession()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(AppConfiguration.Palette.deepViolet)
                    .controlSize(.large)
                    
                    Button("Genereer Willekeurig Bord") {
                        gameViewModel.generateNewBoard()
                        onStartSession()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                }
            }
            .padding(48)
        }
    }
}