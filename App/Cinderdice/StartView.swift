import SwiftUI
import CinderCore
import CinderSession

/// Start screen (P2-3; dark ember look and always English since 2026-12-10, F5-110): the knight scene, Continue, New
/// run (with a confirmation before a run is replaced, S-3) and the problem of the last request. The language is chosen
/// under Settings on the run screen.
struct StartView: View {
    let model: AppModel
    let session: GameSession
    @State private var confirmReplace = false

    /// Every text on this screen is in English (F5-110), whatever language was chosen for the game.
    private func t(_ key: UIKey) -> String { model.text(key, in: AppModel.startLanguage) }
    private func t(_ line: UILine) -> String { model.text(line, in: AppModel.startLanguage) }

    var body: some View {
        VStack(spacing: 0) {
            KnightScene(height: 300)
                .padding(.bottom, 4)

            Text(t(.appTitle))
                .font(.system(size: 64, weight: .bold, design: .serif))
                .tracking(3)
                .foregroundStyle(LinearGradient(colors: [Theme.ember, Theme.emberHot], startPoint: .top,
                                                endPoint: .bottom))
                .shadow(color: Theme.emberHot.opacity(0.6), radius: 24)
                .shadow(color: Theme.emberDeep.opacity(0.5), radius: 4)

            // A thin glowing line under the title.
            Rectangle()
                .fill(LinearGradient(colors: [.clear, Theme.ember.opacity(0.8), .clear], startPoint: .leading,
                                     endPoint: .trailing))
                .frame(width: 360, height: 1.5)
                .shadow(color: Theme.emberHot, radius: 6)
                .padding(.top, 14)
                .padding(.bottom, 28)

            Group {
                if let run = session.run {
                    Text(t(UILine(.startRunInfo, UIMessages.runInfo(run))))
                        .foregroundStyle(Theme.ash)
                } else {
                    Text(t(.startNoRun))
                        .foregroundStyle(Theme.ash.opacity(0.7))
                }
            }
            .font(.system(size: 18, weight: .medium))
            .padding(.bottom, 32)

            HStack(spacing: 18) {
                Button(t(.startContinue)) { model.screen = .run }
                    .buttonStyle(EmberButtonStyle(prominent: session.run != nil))
                    .disabled(session.run == nil)
                    .keyboardShortcut(.defaultAction)
                Button(t(.startNewRun)) {
                    if model.newRun(replacing: false) == .needsConfirmation { confirmReplace = true }
                }
                .buttonStyle(EmberButtonStyle(prominent: session.run == nil))
                .keyboardShortcut("n", modifiers: .command)
            }

            if let problem = session.problem {
                Text(model.message(problem, in: AppModel.startLanguage))
                    .foregroundStyle(Theme.warning)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 600)
                    .padding(.top, 24)
            }
        }
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(EmberBackground())
        .environment(\.colorScheme, .dark)
        .confirmationDialog(t(.replaceTitle), isPresented: $confirmReplace) {
            Button(t(.replaceConfirm), role: .destructive) { _ = model.newRun(replacing: true) }
            Button(t(.cancel), role: .cancel) {}
        } message: {
            Text(t(.replaceMessage))
        }
    }
}
