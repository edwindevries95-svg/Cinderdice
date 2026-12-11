import SwiftUI
import CinderCore
import CinderSession

/// The camp (F5-111, F5-113): the screen between the start screen and a run. In the middle the user's painting of a
/// knight resting by a fire in the ruins (`CampKnight`), with a flickering fire glow, a warm reflection on the armour,
/// rising embers and a slow breath. On the left five gothic plaques for Training Grounds, Forge, Appraiser, Companions
/// and Codex; they belong to the meta progression of phase 7 and are locked ("Coming soon") until then. On the right
/// the state of the current run, Continue, New run (with a confirmation in the panel before a run with progress is
/// replaced, S-3, F5-122; a fresh run is replaced at once) and Settings.
/// In the chosen language; holds no game rules. Stands still with Reduce Motion.
struct CampView: View {
    let model: AppModel
    let session: GameSession
    @State private var confirmReplace = false
    @State private var showSettings = false

    private struct Place: Identifiable {
        let name: UIKey, symbol: String
        var id: UIKey { name }
    }

    private static let places = [
        Place(name: .campTraining, symbol: "figure.fencing"),
        Place(name: .campForge, symbol: "hammer.fill"),
        Place(name: .campAppraiser, symbol: "scalemass.fill"),
        Place(name: .campCompanions, symbol: "person.3.fill"),
        Place(name: .campCodex, symbol: "book.closed.fill"),
    ]

    private static let sideWidth: CGFloat = 250

    var body: some View {
        ZStack {
            PortraitBackdrop(image: "CampKnight", breath: 0.025, period: 8) { _ in CampFire() }

            CampVignette()

            CornerOrnaments()

            VStack(spacing: 0) {
                title
                    .padding(.top, 30)
                HStack(alignment: .center, spacing: 0) {
                    placeList
                        .frame(width: Self.sideWidth)
                    Spacer(minLength: 24)
                    controls
                        .frame(width: Self.sideWidth)
                }
                .padding(.horizontal, 44)
                .frame(maxHeight: .infinity)
            }
            .padding(.bottom, 40)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
        .environment(\.colorScheme, .dark)
    }

    private var title: some View {
        VStack(spacing: 12) {
            Text(model.text(.campTitle))
                .font(.system(size: 44, weight: .bold, design: .serif))
                .tracking(3)
                .foregroundStyle(LinearGradient(colors: [Theme.ember, Theme.emberHot], startPoint: .top,
                                                endPoint: .bottom))
                .shadow(color: .black.opacity(0.95), radius: 10)
                .shadow(color: Theme.emberHot.opacity(0.5), radius: 20)
            Rectangle()
                .fill(LinearGradient(colors: [.clear, Theme.bronze, .clear], startPoint: .leading,
                                     endPoint: .trailing))
                .frame(width: 300, height: 1)
        }
    }

    private var placeList: some View {
        VStack(spacing: 14) {
            ForEach(Self.places) { place in
                plaque(place)
            }
        }
    }

    private func plaque(_ place: Place) -> some View {
        HStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(RadialGradient(colors: [Theme.glow, .black], center: .center, startRadius: 0, endRadius: 22))
                Circle()
                    .strokeBorder(Theme.bronze.opacity(0.8), lineWidth: 1)
                Image(systemName: place.symbol)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Theme.ember.opacity(0.75))
            }
            .frame(width: 42, height: 42)
            VStack(alignment: .leading, spacing: 3) {
                Text(model.text(place.name))
                    .font(.system(size: 16, weight: .semibold, design: .serif))
                    .foregroundStyle(Theme.ember)
                Label(model.text(.campComingSoon), systemImage: "lock.fill")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Theme.ash.opacity(0.65))
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(GothicPanel())
        .help(model.text(.campComingSoon))
        .accessibilityElement(children: .combine)
    }

    private var controls: some View {
        VStack(spacing: 14) {
            Group {
                if let run = session.run {
                    Text(model.text(UILine(.startRunInfo, UIMessages.runInfo(run))))
                        .foregroundStyle(Theme.ash)
                } else {
                    Text(model.text(.startNoRun))
                        .foregroundStyle(Theme.ash.opacity(0.7))
                }
            }
            .font(.system(size: 15, weight: .medium, design: .serif))
            .multilineTextAlignment(.center)

            // `runExists` is answered by the confirmation below, not shown as a problem (F5-122).
            if let problem = session.problem, problem != .runExists {
                Text(model.message(problem))
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.warning)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Rectangle()
                .fill(LinearGradient(colors: [.clear, Theme.bronze, .clear], startPoint: .leading,
                                     endPoint: .trailing))
                .frame(height: 1)

            Button {
                model.screen = .run
            } label: {
                Text(model.text(.startContinue)).frame(maxWidth: .infinity)
            }
            .buttonStyle(EmberButtonStyle(prominent: session.run != nil))
            .disabled(session.run == nil)
            .keyboardShortcut(.defaultAction)

            if confirmReplace {
                replaceConfirmation
            } else {
                Button {
                    newRun()
                } label: {
                    Text(model.text(.startNewRun)).frame(maxWidth: .infinity)
                }
                .buttonStyle(EmberButtonStyle(prominent: session.run == nil))
                .keyboardShortcut("n", modifiers: .command)
            }

            Button {
                showSettings = true
            } label: {
                Label(model.text(.settings), systemImage: "gearshape.fill").frame(maxWidth: .infinity)
            }
            .buttonStyle(EmberButtonStyle())
            .keyboardShortcut(",", modifiers: .command)
            .popover(isPresented: $showSettings, arrowEdge: .leading) { SettingsPanel(model: model) }

            // The RealityKit tabletop sandbox (F5-123): a free board beside the game.
            Button {
                model.screen = .tabletop
            } label: {
                Label(model.text(.campTabletop), systemImage: "square.grid.3x3.fill").frame(maxWidth: .infinity)
            }
            .buttonStyle(EmberButtonStyle())
        }
        .padding(18)
        .background(GothicPanel())
    }
}

extension CampView {
    /// Whether the current run has nothing to lose: it has ended, or it has no progress yet (floor 1, the hero still on
    /// De Poort, waiting for the first roll).
    /// Such a run is replaced without asking (F5-122, user 2026-12-10: the confirmation was superfluous there).
    private var runIsFresh: Bool {
        guard let run = session.run else { return true }
        // A run that has ended (defeat or victory) has nothing left to lose either.
        if run.phase == .defeat || run.phase == .victory { return true }
        return run.floor == 1 && run.board.position == 0 && run.phase == .awaitingRoll && run.combat == nil
    }

    /// New run: a fresh run is replaced at once; a run with progress first asks, in the panel itself (S-3).
    private func newRun() {
        if model.newRun(replacing: runIsFresh) == .needsConfirmation { confirmReplace = true }
    }

    /// The question before a run with progress is replaced, in the camp's own style instead of a system dialog.
    private var replaceConfirmation: some View {
        VStack(spacing: 10) {
            Text(model.text(.replaceTitle))
                .font(.system(size: 16, weight: .semibold, design: .serif))
                .foregroundStyle(Theme.ember)
            Text(model.text(.replaceMessage))
                .font(.system(size: 13, design: .serif))
                .foregroundStyle(Theme.ash.opacity(0.85))
                .multilineTextAlignment(.center)
            HStack(spacing: 10) {
                Button {
                    confirmReplace = false
                } label: {
                    Text(model.text(.cancel)).frame(maxWidth: .infinity)
                }
                .buttonStyle(EmberButtonStyle())
                .keyboardShortcut(.cancelAction)
                Button {
                    confirmReplace = false
                    _ = model.newRun(replacing: true)
                } label: {
                    Text(model.text(.replaceConfirm)).frame(maxWidth: .infinity)
                }
                .buttonStyle(EmberButtonStyle(prominent: true))
            }
        }
        .padding(12)
        .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.crimson.opacity(0.6), lineWidth: 1) }
        .transition(.opacity)
    }
}

/// A dark panel with cut corners and a thin bronze edge, after the user's lore card.
private struct GothicPanel: View {
    var body: some View {
        let shape = ChamferedRectangle(cut: 9)
        shape
            .fill(LinearGradient(colors: [Color.black.opacity(0.72), Theme.coal.opacity(0.82)], startPoint: .top,
                                 endPoint: .bottom))
            .overlay { shape.stroke(Theme.bronze.opacity(0.55), lineWidth: 1) }
            .overlay { shape.inset(by: 4).stroke(Theme.bronze.opacity(0.18), lineWidth: 1) }
            .shadow(color: .black.opacity(0.8), radius: 14)
    }
}

/// A rectangle with its four corners cut off at 45°.
nonisolated private struct ChamferedRectangle: InsettableShape {
    var cut: CGFloat
    var insetAmount: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: insetAmount, dy: insetAmount)
        let c = max(0, cut - insetAmount * 0.4)
        var path = Path()
        path.addLines([
            CGPoint(x: r.minX + c, y: r.minY), CGPoint(x: r.maxX - c, y: r.minY), CGPoint(x: r.maxX, y: r.minY + c),
            CGPoint(x: r.maxX, y: r.maxY - c), CGPoint(x: r.maxX - c, y: r.maxY), CGPoint(x: r.minX + c, y: r.maxY),
            CGPoint(x: r.minX, y: r.maxY - c), CGPoint(x: r.minX, y: r.minY + c),
        ])
        path.closeSubpath()
        return path
    }

    func inset(by amount: CGFloat) -> ChamferedRectangle {
        var shape = self
        shape.insetAmount += amount
        return shape
    }
}

/// Vignette over the whole camp: clear up to half way, then towards black (lore card).
private struct CampVignette: View {
    var body: some View {
        GeometryReader { proxy in
            RadialGradient(stops: [.init(color: .clear, location: 0.5), .init(color: .black.opacity(0.75), location: 1)],
                           center: .center, startRadius: 0,
                           endRadius: hypot(proxy.size.width, proxy.size.height) / 2)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The living light of the fire in the painting: a flickering glow on the fire, a warm reflection that plays over the
/// armour and embers that rise and fade. Laid on the painting by `PortraitBackdrop`, so positions are fractions of
/// the painting.
private struct CampFire: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: reduceMotion)) { timeline in
            let time = reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate
            Canvas { context, size in
                CampFireRenderer(time: time, animated: !reduceMotion).draw(in: &context, size: size)
            }
        }
        .allowsHitTesting(false)
    }
}

/// Pure drawing code for `CampFire`, independent of the main actor. Sizes follow the width of the painting.
nonisolated struct CampFireRenderer {
    let time: Double
    var animated = true

    /// Where the fire burns in the painting, as fractions of its width and height.
    private static let fire = CGPoint(x: 0.68, y: 0.78)
    private static let emberCount = 55

    func draw(in context: inout GraphicsContext, size: CGSize) {
        let w = size.width, h = size.height
        let flicker = 0.88 + 0.05 * sin(time * 31) + 0.04 * sin(time * 17.3 + 1) + 0.03 * sin(time * 7.1 + 2)

        // Glow on the fire: bright orange in the middle, deep red further out.
        var glow = context
        glow.blendMode = .screen
        glow.addFilter(.blur(radius: 8))
        let center = CGPoint(x: w * Self.fire.x + 2 * CGFloat(sin(time * 13)),
                             y: h * Self.fire.y - 2 * CGFloat(sin(time * 11)))
        let radius = w * 0.34 * CGFloat(0.96 + 0.08 * (flicker - 0.88) / 0.12)
        glow.fill(Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: 2 * radius,
                                         height: 2 * radius)),
                  with: .radialGradient(Gradient(stops: [
                      .init(color: Self.color(255, 140, 30).opacity(0.5 * flicker), location: 0),
                      .init(color: Self.color(255, 60, 0).opacity(0.2 * flicker), location: 0.45),
                      .init(color: .clear, location: 0.7),
                  ]), center: center, startRadius: 0, endRadius: radius))

        // Warm reflection over the armour, slowly swelling and fading.
        var reflection = context
        reflection.blendMode = .screen
        let shimmer = 0.5 + 0.4 * (0.5 + 0.5 * sin(time * 2 * .pi / 4.8))
        reflection.fill(Path(CGRect(origin: .zero, size: size)),
                        with: .radialGradient(Gradient(colors: [Self.color(255, 120, 20).opacity(0.2 * shimmer),
                                                                .clear]),
                                              center: CGPoint(x: w * 0.5, y: h * 0.62), startRadius: 0,
                                              endRadius: w * 0.56))

        guard animated else { return }

        // Embers: each rises from the fire, sways and fades, then starts again.
        let scale = w / 550
        for index in 0..<Self.emberCount {
            let i = Double(index)
            let lifetime = 1.0 + 2.3 * Self.noise(i + 0.1)                  // seconds
            let phase = (time / lifetime + Self.noise(i + 0.2)).truncatingRemainder(dividingBy: 1)
            let life = 1 - phase
            let rise = (30 + 84 * Self.noise(i + 0.3)) * lifetime * phase   // points, for a 550-wide painting
            let drift = (Self.noise(i + 0.4) - 0.5) * 48 * lifetime * phase
            let sway = sin(time * (1.2 + 3 * Self.noise(i + 0.5)) + i) * 10
            let startX = w * (Self.fire.x + CGFloat(Self.noise(i + 0.6) - 0.5) * 0.14)
            let startY = h * (Self.fire.y + 0.02 + CGFloat(Self.noise(i + 0.7) - 0.5) * 0.05)
            let x = startX + CGFloat(drift + sway) * scale
            let y = startY - CGFloat(rise) * scale
            let r = CGFloat(0.4 + 1.4 * Self.noise(i + 0.8)) * scale
            context.fill(Path(ellipseIn: CGRect(x: x - 4 * r, y: y - 4 * r, width: 8 * r, height: 8 * r)),
                         with: .radialGradient(Gradient(colors: [Self.color(255, 85, 0).opacity(0.35 * life), .clear]),
                                               center: CGPoint(x: x, y: y), startRadius: 0, endRadius: 4 * r))
            context.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)),
                         with: .color(Self.color(255, 100 + 140 * life, 20).opacity(life)))
        }
    }

    private static func noise(_ value: Double) -> Double {
        let x = sin(value * 12.9898 + 78.233) * 43758.5453
        return x - x.rounded(.down)
    }

    private static func color(_ red: Double, _ green: Double, _ blue: Double) -> Color {
        Color(red: red / 255, green: green / 255, blue: blue / 255)
    }
}
