import SwiftUI
import CinderCore
import CinderSession

/// Start screen (P2-3; F5-110, F5-111): the title, the knight striking the die and one button, Enter, to the camp. Always
/// in English; Continue, New run and Settings are in the camp.
struct StartView: View {
    let model: AppModel

    var body: some View {
        VStack(spacing: 0) {
            KnightScene(height: 330)
                .padding(.bottom, 4)

            Text(model.text(.appTitle, in: AppModel.startLanguage))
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
                .padding(.bottom, 36)

            Button(model.text(.startEnter, in: AppModel.startLanguage)) { model.screen = .camp }
                .buttonStyle(EmberButtonStyle(prominent: true))
                .keyboardShortcut(.defaultAction)
        }
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(EmberBackground())
        .environment(\.colorScheme, .dark)
    }
}
