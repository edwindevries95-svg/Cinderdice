import SwiftUI

struct SettingsView: View {
    @Environment(GameViewModel.self) private var gameViewModel
    
    var body: some View {
        @Bindable var vm = gameViewModel
        
        Form {
            Section("3D Atmosfeer & Effecten") {
                Toggle("Zwevende as- en magische stofdeeltjes", isOn: $vm.showParticles)
            }
            
            Section("Tabletop Informatie") {
                LabeledContent("Rasterformaat", value: "10 × 10 (100 Tegels, A1–J10)")
                LabeledContent("Engine", value: "Native RealityKit + Metal (Apple Silicon)")
            }
        }
        .formStyle(.grouped)
        .frame(width: 440, height: 220)
    }
}