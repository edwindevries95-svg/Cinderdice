import SwiftUI
import SpriteKit
import CinderCore
import CinderSession

/// Start screen (P2-3; F5-110, F5-111, F5-112): the knight art (`StartKnight`, the user's own image) large behind the
/// title, the gold die in front of it and one button, Enter, to the camp. Always in English; Continue, New run and
/// Settings are in the camp. The look follows the user's lore card: vignette, ember glow, drifting fog, gothic corner
/// ornaments and a slow zoom, played by SpriteKit (`StartScene`, F5-122) with rising embers, violet motes, a faint
/// flash of far lightning and a little parallax with the pointer. Everything stands still with Reduce Motion.
struct StartView: View {
    let model: AppModel

    var body: some View {
        ZStack {
            StartBackdrop(image: "StartKnight")

            CornerOrnaments()

            VStack(spacing: 0) {
                Spacer(minLength: 0)

                EmberDieView(size: 150)
                    .padding(.bottom, -8)

                Text(model.text(.appTitle, in: AppModel.startLanguage))
                    .font(.system(size: 64, weight: .bold, design: .serif))
                    .tracking(3)
                    .foregroundStyle(LinearGradient(colors: [Theme.ember, Theme.emberHot], startPoint: .top,
                                                    endPoint: .bottom))
                    .shadow(color: .black.opacity(0.9), radius: 10)
                    .shadow(color: Theme.emberHot.opacity(0.6), radius: 24)

                // A thin glowing line under the title.
                Rectangle()
                    .fill(LinearGradient(colors: [.clear, Theme.ember.opacity(0.8), .clear], startPoint: .leading,
                                         endPoint: .trailing))
                    .frame(width: 360, height: 1.5)
                    .shadow(color: Theme.emberHot, radius: 6)
                    .padding(.top, 14)
                    .padding(.bottom, 30)

                Button(model.text(.startEnter, in: AppModel.startLanguage)) { model.screen = .camp }
                    .buttonStyle(EmberButtonStyle(prominent: true))
                    .keyboardShortcut(.defaultAction)
            }
            .padding(.bottom, 56)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
        .environment(\.colorScheme, .dark)
    }
}

/// The start screen's background (F5-122): the SpriteKit `StartScene` with the painting, fog, embers and light; it
/// follows the pointer a little. Stands still with Reduce Motion.
private struct StartBackdrop: View {
    let image: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var scene = StartScene()

    var body: some View {
        GeometryReader { proxy in
            SpriteView(scene: scene)
                .onAppear { scene.apply(size: proxy.size, image: image, still: reduceMotion) }
                .onChange(of: proxy.size) { _, size in scene.apply(size: size, image: image, still: reduceMotion) }
                .onChange(of: reduceMotion) { _, still in scene.apply(size: proxy.size, image: image, still: still) }
                .onContinuousHover { phase in
                    switch phase {
                    case .active(let point):
                        let w = max(proxy.size.width, 1), h = max(proxy.size.height, 1)
                        scene.pointer(CGPoint(x: point.x / w * 2 - 1, y: point.y / h * 2 - 1))
                    case .ended:
                        scene.pointer(nil)
                    }
                }
        }
        .accessibilityHidden(true)
    }
}
