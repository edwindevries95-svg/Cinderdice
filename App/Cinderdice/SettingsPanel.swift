import SwiftUI
import CinderCore
import CinderSession

/// Settings (F5-110, F5-111), shown from the camp and from the run screen; for now only the language of the game. The
/// start screen stays English whatever is chosen here.
struct SettingsPanel: View {
    let model: AppModel

    var body: some View {
        @Bindable var model = model
        VStack(alignment: .leading, spacing: 12) {
            Text(model.text(.settings))
                .font(.headline)
            Picker(model.text(.language), selection: $model.languageChoice) {
                Text(model.text(.languageNL)).tag(Language.nl)
                Text(model.text(.languageEN)).tag(Language.en)
            }
            .pickerStyle(.segmented)
            .frame(width: 300)
        }
        .padding(20)
    }
}
