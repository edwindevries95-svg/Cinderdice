import SwiftUI
import CinderCore
import CinderSession

/// Start screen (P2-3; F5-110, F5-111, F5-112): the knight art (`StartKnight`, the user's own image) large behind the
/// title, the gold die in front of it and one button, Enter, to the camp. Always in English; Continue, New run and
/// Settings are in the camp. The look follows the user's lore card: vignette, ember glow, drifting fog, gothic corner
/// ornaments and a slow zoom. Everything stands still with Reduce Motion.
struct StartView: View {
    let model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var zoomed = false

    var body: some View {
        ZStack {
            Theme.coal

            // The same picture, blurred and dark, fills the window around the portrait. In an overlay, so its
            // filled size does not make the screen larger than the window.
            Color.clear
                .overlay {
                    Image("StartKnight")
                        .resizable()
                        .scaledToFill()
                        .blur(radius: 28)
                        .brightness(-0.4)
                }
                .clipped()
                .accessibilityHidden(true)

            // The portrait itself at full height; its sides fade into the blurred copy.
            Image("StartKnight")
                .resizable()
                .scaledToFit()
                .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.18),
                                             .init(color: .black, location: 0.82), .init(color: .clear, location: 1)],
                                     startPoint: .leading, endPoint: .trailing))
                .scaleEffect(zoomed ? 1.03 : 1.0)
                .accessibilityHidden(true)

            StartAtmosphere()
                .allowsHitTesting(false)

            CornerOrnaments()
                .allowsHitTesting(false)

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
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 24).repeatForever(autoreverses: true)) { zoomed = true }
        }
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

/// Gothic corner ornaments, after the lore card: an L of aged bronze in each corner, a smaller L inside it and a small
/// diamond at the bend.
private struct CornerOrnaments: View {
    var body: some View {
        Canvas { context, size in
            let bronze = Color(red: 0x8A / 255, green: 0x72 / 255, blue: 0x54 / 255).opacity(0.5)
            let inset: CGFloat = 22, arm: CGFloat = 46, d: CGFloat = 4
            let corners: [(CGPoint, CGFloat, CGFloat)] = [
                (CGPoint(x: inset, y: inset), 1, 1),
                (CGPoint(x: size.width - inset, y: inset), -1, 1),
                (CGPoint(x: inset, y: size.height - inset), 1, -1),
                (CGPoint(x: size.width - inset, y: size.height - inset), -1, -1),
            ]
            for (corner, dx, dy) in corners {
                let strokes: [(CGFloat, CGFloat, CGFloat)] = [(0, arm, 1.5), (7, arm * 0.55, 1)]
                for (offset, length, width) in strokes {
                    let bend = CGPoint(x: corner.x + dx * offset, y: corner.y + dy * offset)
                    var path = Path()
                    path.move(to: CGPoint(x: bend.x + dx * length, y: bend.y))
                    path.addLine(to: bend)
                    path.addLine(to: CGPoint(x: bend.x, y: bend.y + dy * length))
                    context.stroke(path, with: .color(bronze), lineWidth: width)
                }
                var diamond = Path()
                diamond.addLines([CGPoint(x: corner.x, y: corner.y - d), CGPoint(x: corner.x + d, y: corner.y),
                                  CGPoint(x: corner.x, y: corner.y + d), CGPoint(x: corner.x - d, y: corner.y)])
                diamond.closeSubpath()
                context.fill(diamond, with: .color(bronze))
            }
        }
    }
}
