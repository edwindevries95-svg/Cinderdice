import SwiftUI
import CinderCore
import CinderSession

/// Start screen (P2-3; dark ember look since 2026-12-10): Continue, New run (with a confirmation before a run is
/// replaced, S-3), the problem of the last request and the language choice.
struct StartView: View {
    let model: AppModel
    let session: GameSession
    @State private var confirmReplace = false

    var body: some View {
        @Bindable var model = model
        VStack(spacing: 0) {
            EmberDie(size: 140)
                .padding(.bottom, 2)

            Text(model.text(.appTitle))
                .font(.system(size: 72, weight: .bold, design: .serif))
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
                    Text(model.text(UILine(.startRunInfo, UIMessages.runInfo(run))))
                        .foregroundStyle(Theme.ash)
                } else {
                    Text(model.text(.startNoRun))
                        .foregroundStyle(Theme.ash.opacity(0.7))
                }
            }
            .font(.system(size: 18, weight: .medium))
            .padding(.bottom, 32)

            HStack(spacing: 18) {
                Button(model.text(.startContinue)) { model.screen = .run }
                    .buttonStyle(EmberButtonStyle(prominent: session.run != nil))
                    .disabled(session.run == nil)
                    .keyboardShortcut(.defaultAction)
                Button(model.text(.startNewRun)) {
                    if model.newRun(replacing: false) == .needsConfirmation { confirmReplace = true }
                }
                .buttonStyle(EmberButtonStyle(prominent: session.run == nil))
                .keyboardShortcut("n", modifiers: .command)
            }

            if let problem = session.problem {
                Text(model.message(problem))
                    .foregroundStyle(Theme.warning)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 600)
                    .padding(.top, 24)
            }

            Picker(model.text(.language), selection: $model.languageChoice) {
                Text(model.text(.languageNL)).tag(Language.nl)
                Text(model.text(.languageEN)).tag(Language.en)
            }
            .pickerStyle(.segmented)
            .foregroundStyle(Theme.ash)
            .frame(width: 340)
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.black.opacity(0.35)))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Theme.ember.opacity(0.25), lineWidth: 1))
            .padding(.top, 44)
        }
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(EmberBackground())
        .environment(\.colorScheme, .dark)
        .confirmationDialog(model.text(.replaceTitle), isPresented: $confirmReplace) {
            Button(model.text(.replaceConfirm), role: .destructive) { _ = model.newRun(replacing: true) }
            Button(model.text(.cancel), role: .cancel) {}
        } message: {
            Text(model.text(.replaceMessage))
        }
    }
}
