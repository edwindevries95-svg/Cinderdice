import SwiftUI
import CinderCore
import CinderSession

/// Start screen (P2-3): Continue, New run (with a confirmation before a run is replaced, S-3), the problem of the last
/// request and the language choice.
struct StartView: View {
    let model: AppModel
    let session: GameSession
    @State private var confirmReplace = false

    var body: some View {
        @Bindable var model = model
        VStack(spacing: 28) {
            Text(model.text(.appTitle))
                .font(.system(size: 48, weight: .semibold, design: .serif))

            if let run = session.run {
                Text(model.text(UILine(.startRunInfo, UIMessages.runInfo(run))))
                    .font(.title3)
            } else {
                Text(model.text(.startNoRun))
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 16) {
                Button(model.text(.startContinue)) { model.screen = .run }
                    .disabled(session.run == nil)
                    .keyboardShortcut(.defaultAction)
                Button(model.text(.startNewRun)) {
                    if model.newRun(replacing: false) == .needsConfirmation { confirmReplace = true }
                }
                .keyboardShortcut("n", modifiers: .command)
            }
            .controlSize(.large)

            if let problem = session.problem {
                Text(model.message(problem))
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 600)
            }

            Picker(model.text(.language), selection: $model.languageChoice) {
                Text(model.text(.languageNL)).tag(Language.nl)
                Text(model.text(.languageEN)).tag(Language.en)
            }
            .pickerStyle(.segmented)
            .frame(width: 320)
        }
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .confirmationDialog(model.text(.replaceTitle), isPresented: $confirmReplace) {
            Button(model.text(.replaceConfirm), role: .destructive) { _ = model.newRun(replacing: true) }
            Button(model.text(.cancel), role: .cancel) {}
        } message: {
            Text(model.text(.replaceMessage))
        }
    }
}
