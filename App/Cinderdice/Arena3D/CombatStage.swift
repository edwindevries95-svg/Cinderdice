import SwiftUI
import CinderCore
import CinderSession

/// The fight as its own screen (F5-122; since F5-147 in 3D): the arena (`BattleArenaView`) filling the table with the
/// knight of the board and the enemy on its dais, the arena's panels (`ArenaView`) over it and the hero's equipment
/// below, or in the hero wing when that is shown. The board is not shown while a fight lasts. The camera is placed so
/// that the fighters stand in the open band of the panels (`ArenaView.stageZone(in:)`); the numbers of hits and heals
/// rise over them (`ArenaPopups`).
struct CombatStage: View {
    let model: AppModel
    let session: GameSession
    let screen: RunScreen
    let arena: CombatScreen
    /// The equipment tray below the arena; off when the hero wing shows the equipment.
    var showTray = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let top: CGFloat = 14
    private static let bottom: CGFloat = 18
    private static let gap: CGFloat = 12

    var body: some View {
        GeometryReader { proxy in
            let trayHeight: CGFloat = screen.equipment == nil ? 186 : 150
            let panels = Self.panels(in: proxy.size, tray: showTray ? trayHeight : nil)
            let zone = ArenaView.stageZone(in: panels.size).offsetBy(dx: panels.minX, dy: panels.minY)
            let moment = reduceMotion ? nil : ArenaMoment(session: session)
            ZStack(alignment: .topLeading) {
                RadialGradient(colors: [Color(red: 0.1, green: 0.07, blue: 0.06), Color(red: 0.03, green: 0.025, blue: 0.03)],
                               center: .center, startRadius: 60, endRadius: max(proxy.size.width, proxy.size.height) * 0.7)
                BattleArenaView(enemy: arena.enemy, waiting: arena.waiting, phase: arena.phase, frame: BattleArenaFrame.make(moment: moment, screen: arena),
                                camera: BattleArenaCamera(view: proxy.size, zone: zone), reduceMotion: reduceMotion)
                VStack(spacing: Self.gap) {
                    ArenaView(model: model, session: session, screen: arena)
                        .frame(width: panels.width, height: panels.height)
                    if showTray {
                        DiceTrayView(model: model, session: session, panel: screen.panel, equipment: screen.equipment,
                                     row: screen.effects.rowSlots)
                            .frame(maxWidth: 720)
                            .frame(height: trayHeight)
                    }
                }
                .frame(width: proxy.size.width)
                .padding(.top, Self.top)
                if let moment {
                    ArenaPopups(model: model, moment: moment, fit: BattleArenaCamera.fit(view: proxy.size, zone: zone))
                        .allowsHitTesting(false)
                }
            }
        }
    }

    /// Where the arena's panels lie in a screen of `size`, with the equipment tray of height `tray` below them (nil for
    /// none).
    static func panels(in size: CGSize, tray: CGFloat?) -> CGRect {
        let width = min(max(size.width - 48, 0), 1100)
        let height = max(size.height - top - bottom - (tray.map { $0 + gap } ?? 0), 0)
        return CGRect(x: (size.width - width) / 2, y: top, width: width, height: height)
    }
}

/// The numbers of a hit, a miss, a heal or a status rising over the fighter they concern (F5-147), at the places the
/// arena's camera gives the fighters.
struct ArenaPopups: View {
    let model: AppModel
    let moment: ArenaMoment
    let fit: BattleArenaCamera.Fit

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach([RollSide.hero, RollSide.enemy], id: \.self) { side in
                if let pop = moment.popup(on: side, model: model) {
                    let feet = side == .hero ? fit.hero : fit.enemy
                    DamagePopup(pop: pop, progress: moment.popupProgress)
                        .position(x: feet.x, y: feet.y - fit.pointsPerMetre * 0.13)
                }
            }
        }
    }
}
