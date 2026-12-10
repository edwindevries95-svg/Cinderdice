import SwiftUI
import CinderCore
import CinderSession

/// Start screen (P2-3; F5-110, F5-111, F5-112): the knight art (`StartKnight`, the user's own image) large behind the
/// title, the gold die in front of it and one button, Enter, to the camp. Always in English; Continue, New run and
/// Settings are in the camp. The look follows the user's lore card: vignette, ember glow, drifting fog, gothic corner
/// ornaments and a slow zoom. Everything stands still with Reduce Motion.
struct StartView: View {
    let model: AppModel

    var body: some View {
        ZStack {
            PortraitBackdrop(image: "StartKnight")

            StartAtmosphere()
                .allowsHitTesting(false)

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

/// The light over the art, after the lore card: a warm ember glow high up, fog drifting low over the ground, a dark
/// fade under the title and a vignette (clear up to 40 %, then towards black).
private struct StartAtmosphere: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20.0, paused: reduceMotion)) { timeline in
            let time = reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate
            Canvas { context, size in
                StartAtmosphereRenderer(time: time).draw(in: &context, size: size)
            }
        }
    }
}

/// Pure drawing code for `StartAtmosphere`, independent of the main actor.
nonisolated struct StartAtmosphereRenderer {
    let time: Double

    private static let ember = Color(red: 200 / 255, green: 80 / 255, blue: 20 / 255)
    private static let mist = Color(red: 0xD1 / 255, green: 0xCB / 255, blue: 0xD4 / 255)

    func draw(in context: inout GraphicsContext, size: CGSize) {
        let w = size.width, h = size.height, whole = Path(CGRect(origin: .zero, size: size))

        // Ember glow at 50 % / 25 %, breathing slowly.
        let breath = 0.10 + 0.04 * sin(time * 2 * .pi / 7)
        context.fill(whole, with: .radialGradient(Gradient(colors: [Self.ember.opacity(breath), .clear]),
                                                  center: CGPoint(x: w * 0.5, y: h * 0.25), startRadius: 0,
                                                  endRadius: max(w, h) * 0.45))

        // Fog: soft, wide blobs that drift sideways near the ground and wrap around.
        var fog = context
        fog.addFilter(.blur(radius: 40))
        let span = w + 600
        for index in 0..<7 {
            let i = Double(index)
            let speed = 6 + 3 * i.truncatingRemainder(dividingBy: 3)
            let x = (i * 0.37 * span + time * speed).truncatingRemainder(dividingBy: span) - 300
            let y = h * (0.62 + 0.05 * i.truncatingRemainder(dividingBy: 4)) + 10 * sin(time / 5 + i)
            fog.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 420, height: 110)),
                     with: .color(Self.mist.opacity(0.07)))
        }

        // Dark fade at the bottom, so the title and the button stand out.
        context.fill(Path(CGRect(x: 0, y: h * 0.5, width: w, height: h * 0.5)),
                     with: .linearGradient(Gradient(colors: [.clear, Color.black.opacity(0.8)]),
                                           startPoint: CGPoint(x: 0, y: h * 0.5), endPoint: CGPoint(x: 0, y: h)))

        // Vignette.
        context.fill(whole, with: .radialGradient(Gradient(stops: [.init(color: .clear, location: 0.4),
                                                                   .init(color: .black.opacity(0.75), location: 1)]),
                                                  center: CGPoint(x: w / 2, y: h / 2), startRadius: 0,
                                                  endRadius: hypot(w, h) / 2))
    }
}
