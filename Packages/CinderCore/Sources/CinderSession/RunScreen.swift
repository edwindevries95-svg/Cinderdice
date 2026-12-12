import Foundation
import CinderCore

// The board screen (P2-4, F5-114): what the app shows for a run, read from the engine's state and its legal actions.
// Pure reading: nothing here changes the run, draws or decides. Every button the screen offers carries one action of
// `legalActions()`, and every legal action has exactly one button (UT-SCR-05). The movement preview uses the engine's own
// `MovementResolver`, so it shows what `confirmMovement` will walk (UT-SCR-02). Prices come from the visit's read-only
// prices (`PendingShop`, F5-114), never from a formula of the app.

/// Where a tile of the square board lies in its grid (GAME_DESIGN §4.1): `side` cells per side, the corners shared.
/// De Poort (index 0) is the bottom-left corner; the hero walks up the left side, along the top to the right, down the
/// right side and back along the bottom.
public enum BoardLayout {
    /// Cells per side of the grid: a quarter of the board plus the corner (7 for 24 tiles).
    public static func side(boardSize: Int) -> Int { boardSize / 4 + 1 }

    /// The cell (row from the top, column from the left) of tile `index`; nil when the board cannot be a square
    /// (a size that is not a positive multiple of 4) or the index lies outside it.
    public static func cell(of index: Int, boardSize: Int) -> (row: Int, column: Int)? {
        guard boardSize > 0, boardSize % 4 == 0, (0..<boardSize).contains(index) else { return nil }
        let edge = boardSize / 4, last = edge
        let offset = index % edge
        switch index / edge {
        case 0: return (last - offset, 0)
        case 1: return (0, offset)
        case 2: return (offset, last)
        default: return (last, last - offset)
        }
    }

    /// True for the four corner tiles.
    public static func isCorner(_ index: Int, boardSize: Int) -> Bool {
        boardSize > 0 && boardSize % 4 == 0 && index % (boardSize / 4) == 0
    }
}

/// Where a tile lies on the round board of the app, the Ember Circle (F5-119, `docs/design/P2_4_VISUAL_DESIGN.md` §2):
/// the tiles lie evenly on a circle, De Poort (index 0) at the bottom, and the hero walks clockwise as seen on screen
/// (up the left side first, as on the square board). Angles are in radians in screen coordinates (y down): π/2 is the
/// bottom, π the left, 3π/2 the top. The four corner tiles lie on the compass points. Geometry only.
public enum BoardRing {
    /// The angle of tile `index` on a board of `count` tiles.
    public static func angle(of index: Int, count: Int) -> Double {
        guard count > 0 else { return .pi / 2 }
        let step = 2 * Double.pi / Double(count)
        return .pi / 2 + Double(((index % count) + count) % count) * step
    }

    /// The angle `progress` (0…1) of the way from tile `from` to tile `to`, along the shorter way round (a step
    /// forward over De Poort runs on clockwise, it does not turn back).
    public static func angle(from: Int, to: Int, progress: Double, count: Int) -> Double {
        let start = angle(of: from, count: count)
        var delta = angle(of: to, count: count) - start
        while delta > .pi { delta -= 2 * .pi }
        while delta <= -.pi { delta += 2 * .pi }
        return start + delta * min(max(progress, 0), 1)
    }

    /// A point on a circle of radius `radius` around `centre` at `angle`.
    public static func point(angle: Double, radius: Double, centre: (x: Double, y: Double)) -> (x: Double, y: Double) {
        (centre.x + radius * cos(angle), centre.y + radius * sin(angle))
    }
}

/// One tile of the board as the screen shows it.
public struct BoardTile: Equatable, Sendable, Identifiable {
    public let index: Int
    public let content: ContentID
    public let row: Int
    public let column: Int
    public let isCorner: Bool
    public let isHero: Bool
    public let hasBeacon: Bool
    public let hasShadow: Bool
    public let isShop: Bool
    /// The tile the previewed roll ends on.
    public let isLanding: Bool
    /// A tile the previewed roll walks over (not the landing tile).
    public let isOnPath: Bool
    /// A tile the hero has already passed on this floor (F5-119 (3)): derived from the hero's position, no history.
    public let isPassed: Bool
    public var id: Int { index }

    /// Whether tile `index` lies behind a hero on tile `hero` on the current floor. The hero only walks forward and
    /// starts every floor at De Poort (index 0), so these are the tiles between De Poort and the hero; De Poort itself
    /// never counts as passed. A new floor (or a redrawn board) starts with nothing passed.
    public static func isPassed(_ index: Int, hero: Int) -> Bool { index > 0 && index < hero }
}

/// The previewed movement roll (phase `movementPreview`, GAME_DESIGN §4.2).
public struct MovementPreview: Equatable, Sendable {
    /// The final values of the dice that count for movement, in roll order.
    public let dice: [Int]
    /// The kind of each of those dice (`die.bone`, …), in the same order: the app draws each in its own material (F5-119).
    public let diceIDs: [ContentID]
    public let total: Int
    /// Every tile the hero enters, in order; the last one is where the move ends.
    public let path: [Int]
    public let landing: Int
    /// De Poort is reached: the floor is completed (the board is refreshed).
    public let completesFloor: Bool
    /// The move ends at the last floor's Poort; the boss transition follows in step 5.9 (no legal action until then).
    public let reachesFinalGate: Bool
}

/// The values of the bar at the top (GAME_DESIGN §15, screen 4; CORE only).
public struct RunHUD: Equatable, Sendable {
    public let hp: Int
    public let maxHP: Int
    public let gold: Int
    public let potions: Int
    public let potionCapacity: Int
    public let engravingTokens: Int
    public let engravingTokensMax: Int
    public let floor: Int
    public let floors: Int
    /// Dice in the Slagrij and the slots it has.
    public let rowDice: Int
    public let combatSlots: Int
}

/// Something the panel offers: a blessing, a die, a gear piece, the potion charge or the reroll.
public struct PanelOffer: Equatable, Sendable, Identifiable {
    public enum Item: Equatable, Sendable {
        case blessing(ContentID)
        case die(ContentID)
        case gear(GearInstance)
        case potion
        case reroll
    }
    /// The position in the panel, stable for one state.
    public let id: Int
    public let item: Item
    /// The price in gold (shop only); nil when free or not offered.
    public let price: Int?
    public let sold: Bool
    /// The legal action that takes it; nil when it cannot be taken now (too expensive, no room …).
    public let action: GameAction?
}

/// A die of the hero with the legal operations on it (Smeltkroes, the engraving service, De Oude Smid).
public struct PanelDie: Equatable, Sendable, Identifiable {
    public let iid: DieIID
    public let content: ContentID
    public let location: DieLocation
    /// The six effective faces (value and special face, combat context).
    public let faces: [EffectiveFace]
    /// The engraving price on this die in the shop; nil elsewhere.
    public let engravingPrice: Int?
    /// The legal actions on this die, in the engine's order.
    public let actions: [GameAction]
    public var id: DieIID { iid }
}

/// One option of the pending event (F5-116): every option of the record, in catalog order; `action` is the legal
/// choice, nil when the option cannot be taken now (the app shows it greyed out with "not possible now").
public struct PanelEventOption: Equatable, Sendable, Identifiable {
    /// The option's position in the record (`EventChoice.option(index)`).
    public let index: Int
    /// The option key of the catalog ("a", "b").
    public let key: String
    public let action: GameAction?
    public var id: Int { index }
}

/// Step 5.9 (GAME_DESIGN §9.2–§9.3): the overview of an ended run, read from the saved end state only, so it is the same
/// after a restart. The settlement already sits in the pending counters; the score is computed from the end state.
public struct RunSummary: Equatable, Sendable {
    public let won: Bool
    public let floor: Int
    public let floorsCleared: Int
    public let combatsWon: Int
    public let goldEarned: Int
    public let highestStrike: Int
    /// The pending Sintels and scherven of the run after the settlement (Fase 7 moves them to the profile).
    public let embers: Int
    public let shards: Int
    public let score: Int
    public let scoreParts: RunScore.Parts

    public init?(run: RunState, database: ContentDatabase, balance: BalanceConfig) {
        guard run.isEnded else { return nil }
        won = run.phase == .victory
        // A defeat and a run given up score the same (no boss); the outcome only names the end.
        let outcome: RunOutcome = won ? .victory : .defeat
        floor = run.floor
        floorsCleared = run.stats.floorsCleared
        combatsWon = run.stats.combatsWon
        goldEarned = run.stats.goldEarned
        highestStrike = run.stats.highestStrike
        embers = run.counters.pendingEmbers
        shards = run.counters.pendingShards
        scoreParts = RunScore.parts(run, outcome: outcome, database: database, balance: balance)
        score = RunScore.score(run, outcome: outcome, database: database, balance: balance)
    }
}

/// The state of a game of Eenentwintig (phase `minigame`).
public struct TwentyOneInfo: Equatable, Sendable {
    public let stage: PendingMinigame.Stage
    public let bet: Int?
    public let draws: [Int]
    public let total: Int
    /// The target of the game (the record's `target`, 21); nil when the record has none.
    public let target: Int?
}

/// What the middle of the board shows for the current phase.
public struct RunPanel: Equatable, Sendable {
    public enum Kind: String, Sendable, CaseIterable {
        case begin, roll, preview, blessing, crucible, reward, shop, event, twentyOne, combat, victory, defeat
        /// No legal action and no other phase: a save that must be retried.
        case waiting
    }
    public let kind: Kind
    /// What the panel is about: the tile, the event or the shop tile; nil when there is nothing to name.
    public let subject: ContentID?
    public let preview: MovementPreview?
    public let offers: [PanelOffer]
    public let dice: [PanelDie]
    public let twentyOne: TwentyOneInfo?
    /// The options of the pending event, possible or not (F5-116); empty outside its options.
    public let eventOptions: [PanelEventOption]
    /// The legal actions that are not on an offer, a die or an event option (roll, confirm, skip, leave, discard, event options, bets …),
    /// in the engine's order.
    public let actions: [GameAction]

    /// The action the app takes by itself (F5-116, user decision 2026-12-10): confirming the move when that is the only
    /// thing the player can do; nil as soon as there is a choice (the preview then waits for the button).
    public var automatic: GameAction? {
        kind == .preview && allActions == [.confirmMovement] ? .confirmMovement : nil
    }

    /// Every action the panel offers, once each.
    public var allActions: [GameAction] {
        offers.compactMap(\.action) + dice.flatMap(\.actions) + eventOptions.compactMap(\.action) + actions
    }
}

/// What lasts in the run (F5-119): the blessings, the curses with the floors they still last, the hero's statuses and
/// the dice of the Slagrij in slot order. Read-only; the side panel and the tray show it.
public struct RunEffectsView: Equatable, Sendable {
    public struct Curse: Equatable, Sendable {
        public let modifier: ContentID
        public let floorsLeft: Int
    }
    public struct Status: Equatable, Sendable {
        /// The status id as the engine stores it ("scorch", "curse_slow" …).
        public let status: String
        public let stacks: Int
    }
    public let blessings: [ContentID]
    public let curses: [Curse]
    public let statuses: [Status]
    /// The kind of the die in each Slagrij slot, by slot index; empty slots are left out.
    public let rowDice: [ContentID]
    /// The Slagrij slot by slot: the kind of the die in it, nil for an empty slot. As many as the hero's active slots
    /// (more only if a die lies beyond them).
    public let rowSlots: [ContentID?]

    public init(run: RunState) {
        blessings = run.hero.blessings
        curses = (run.curses ?? []).map { Curse(modifier: $0.modifier, floorsLeft: $0.floorsLeft) }
        statuses = run.hero.statuses.map { Status(status: $0.status, stacks: $0.stacks) }
        rowDice = run.hero.dice.filter { $0.location.area == .row }.sorted { $0.location.index < $1.location.index }.map(\.defID)
        let row = run.hero.dice.filter { $0.location.area == .row }
        var slots = [ContentID?](repeating: nil, count: max(run.hero.combatSlots, (row.map(\.location.index).max() ?? -1) + 1))
        for die in row where die.location.index >= 0 { slots[die.location.index] = die.defID }
        rowSlots = slots
    }

    public var isEmpty: Bool { blessings.isEmpty && curses.isEmpty && statuses.isEmpty }
}

/// The whole board screen of one state.
public struct RunScreen: Equatable, Sendable {
    /// The tiles of the board; empty before `beginRun` draws the board.
    public let tiles: [BoardTile]
    /// Cells per side of the grid (7 for 24 tiles); from the balance's `structure.boardSize` while the board is not
    /// drawn yet, so the screen has the shape of the board before `beginRun` (UT-SCR-07).
    public let side: Int
    public let hud: RunHUD
    public let panel: RunPanel
    /// The equipment and stats, during a fight and its reward (F5-118); nil otherwise.
    public let equipment: EquipmentView?
    /// The lasting effects of the run and the dice of the Slagrij, for the side panel and the tray (F5-119).
    public let effects: RunEffectsView
    /// Step 5.9: the run overview of an ended run (victory or defeat); nil while the run goes on.
    public let summary: RunSummary?

    /// Reads the screen of `run` with the legal actions `legal` (the session's, so none while a save is missing).
    public init(run: RunState, legal: [GameAction], database: ContentDatabase, balance: BalanceConfig) {
        let size = run.board.tiles.count
        let preview = Self.preview(run, legal: legal, balance: balance)
        let path = Set(preview?.path.dropLast() ?? [])
        tiles = run.board.tiles.enumerated().compactMap { index, content in
            guard let cell = BoardLayout.cell(of: index, boardSize: size) else { return nil }
            return BoardTile(index: index, content: content, row: cell.row, column: cell.column,
                             isCorner: BoardLayout.isCorner(index, boardSize: size), isHero: index == run.board.position,
                             hasBeacon: run.board.beacons.contains(index), hasShadow: run.board.shadows.contains(index),
                             isShop: index == run.board.shopIndex, isLanding: index == preview?.landing,
                             isOnPath: path.contains(index), isPassed: BoardTile.isPassed(index, hero: run.board.position))
        }
        side = BoardLayout.side(boardSize: size > 0 ? size : balance.structure.boardSize)
        hud = Self.hud(run, database: database, balance: balance)
        panel = Self.panel(run, legal: legal, preview: preview, database: database, balance: balance)
        equipment = EquipmentView.isShown(in: run.phase) ? EquipmentView(run: run, database: database, balance: balance) : nil
        effects = RunEffectsView(run: run)
        summary = RunSummary(run: run, database: database, balance: balance)
    }

    // MARK: Preview

    static func preview(_ run: RunState, legal: [GameAction], balance: BalanceConfig) -> MovementPreview? {
        guard run.phase == .movementPreview, let move = run.pendingMove,
              let walk = try? MovementResolver(balance: balance).move(from: run.board.position, steps: move.roll.movementTotal,
                                                                       floor: run.floor) else { return nil }
        var path: [Int] = []
        var completes = false
        for event in walk.events {
            switch event {
            case .passed(let index), .landed(let index): path.append(index)
            case .completedFloor: completes = true
            case .stoppedAtFinalGate: path.append(MovementResolver.gateIndex)
            }
        }
        let moving = move.roll.dice.filter(\.countsForMovement)
        return MovementPreview(dice: moving.map(\.final), diceIDs: moving.map(\.defID), total: move.roll.movementTotal,
                               path: path, landing: walk.position, completesFloor: completes,
                               reachesFinalGate: walk.reachedFinalGate)
    }

    // MARK: HUD

    static func hud(_ run: RunState, database: ContentDatabase, balance: BalanceConfig) -> RunHUD {
        let maxHP = StatModifierStack(database: database, balance: balance).hero(run).combatStats.maxHP
        return RunHUD(hp: run.hero.hp, maxHP: maxHP, gold: run.hero.gold, potions: run.hero.potionCharges,
                      potionCapacity: run.hero.potionCapacity, engravingTokens: run.hero.engravingTokens,
                      engravingTokensMax: balance.caps.engravingTokensMax, floor: run.floor,
                      floors: balance.structure.floorsPerStage,
                      rowDice: run.hero.dice.filter { $0.location.area == .row }.count,
                      combatSlots: run.hero.combatSlots)
    }

    // MARK: Panel

    static func panel(_ run: RunState, legal: [GameAction], preview: MovementPreview?, database: ContentDatabase,
                      balance: BalanceConfig) -> RunPanel {
        var used: [GameAction] = []
        func take(_ action: GameAction) -> GameAction? {
            guard legal.contains(action), !used.contains(action) else { return nil }
            used.append(action)
            return action
        }
        func rest() -> [GameAction] { legal.filter { !used.contains($0) } }
        func dice(_ wanted: (GameAction) -> DieIID?, price: (DieInstance) -> Int? = { _ in nil }) -> [PanelDie] {
            run.hero.dice.sorted { $0.iid < $1.iid }.compactMap { die in
                let actions = legal.filter { wanted($0) == die.iid && !used.contains($0) }
                guard !actions.isEmpty else { return nil }
                used.append(contentsOf: actions)
                let faces = (try? ResolvedDie(die, database: database).faces(caps: balance.caps)) ?? []
                return PanelDie(iid: die.iid, content: die.defID, location: die.location, faces: faces,
                                engravingPrice: price(die), actions: actions)
            }
        }
        func make(_ kind: RunPanel.Kind, subject: ContentID? = nil, offers: [PanelOffer] = [], dice: [PanelDie] = [],
                  twentyOne: TwentyOneInfo? = nil, eventOptions: [PanelEventOption] = []) -> RunPanel {
            RunPanel(kind: kind, subject: subject, preview: kind == .preview ? preview : nil, offers: offers, dice: dice,
                     twentyOne: twentyOne, eventOptions: eventOptions, actions: rest())
        }
        func tile(_ index: Int) -> ContentID? { run.board.tiles.indices.contains(index) ? run.board.tiles[index] : nil }

        switch run.phase {
        case .awaitingRoll:
            if legal.contains(.beginRun) { return make(.begin) }
            return make(legal.contains(.rollMovement) ? .roll : .waiting)
        case .movementPreview:
            return make(preview == nil ? .waiting : .preview, subject: preview.flatMap { tile($0.landing) })
        case .choice:
            guard let choice = run.pendingChoice else { return make(.waiting) }
            switch choice.kind {
            case .blessing:
                let offers = choice.options.enumerated().map { i, id in
                    PanelOffer(id: i, item: .blessing(id), price: nil, sold: false, action: take(.choose(index: i)))
                }
                return make(.blessing, subject: tile(choice.tile), offers: offers)
            case .crucible:
                let operations = dice { action in
                    switch action {
                    case .engrave(let die, _), .rearrange(let die, _, _), .melt(let die): return die
                    default: return nil
                    }
                }
                return make(.crucible, subject: tile(choice.tile), dice: operations)
            }
        case .reward:
            guard let reward = run.pendingReward else { return make(.waiting) }
            var offers: [PanelOffer] = []
            if let gear = reward.gear {
                offers.append(PanelOffer(id: 0, item: .gear(gear), price: nil, sold: false, action: take(.equipGear)))
            } else {
                for (i, id) in (reward.dieOptions ?? []).enumerated() {
                    offers.append(PanelOffer(id: i, item: .die(id), price: nil, sold: false, action: take(.takeDie(index: i))))
                }
            }
            return make(.reward, offers: offers)
        case .shop:
            guard let shop = run.pendingShop else { return make(.waiting) }
            var offers: [PanelOffer] = []
            for (i, slot) in shop.dice.enumerated() {
                guard let id = slot.die else { continue }
                offers.append(PanelOffer(id: offers.count, item: .die(id), price: shop.dieSlotPrice(i), sold: slot.sold,
                                         action: take(.buyDie(index: i))))
            }
            for (i, slot) in shop.gear.enumerated() {
                offers.append(PanelOffer(id: offers.count, item: .gear(slot.gear), price: shop.gearSlotPrice(i), sold: slot.sold,
                                         action: take(.buyGear(index: i))))
            }
            if shop.potion {
                offers.append(PanelOffer(id: offers.count, item: .potion, price: shop.potionChargePrice, sold: shop.potionSold,
                                         action: take(.buyPotion)))
            }
            if let reroll = shop.nextRerollPrice {
                offers.append(PanelOffer(id: offers.count, item: .reroll, price: reroll, sold: false, action: take(.rerollShop)))
            }
            let engraving = dice({ action in
                if case .buyEngraving(let die, _) = action { return die }
                return nil
            }, price: { die in
                shop.engravingPrice(existingEngravings: die.engravings.reduce(0, +))
            })
            return make(.shop, subject: tile(shop.tile), offers: offers, dice: engraving)
        case .event:
            guard let event = run.pendingEvent else { return make(.waiting) }
            let operations = dice { action in
                guard case .resolveEvent(let choice) = action else { return nil }
                switch choice {
                case .reshape(let die, _, _), .engrave(let die, _), .skipEngraving(let die): return die
                case .option, .upgradeGear: return nil
                }
            }
            var options: [PanelEventOption] = []
            if case .options = event.node, let data = database[event.event]?.eventData {
                options = data.options.enumerated().map { index, option in
                    PanelEventOption(index: index, key: option.key, action: take(.resolveEvent(.option(index))))
                }
            }
            return make(.event, subject: event.event, dice: operations, eventOptions: options)
        case .minigame:
            guard let game = run.pendingMinigame else { return make(.waiting) }
            let target = tile(game.tile).flatMap { database[$0]?.balance["target"]?.intValue }
            let info = TwentyOneInfo(stage: game.stage, bet: game.bet, draws: game.draws.map(\.value), total: game.total,
                                     target: target)
            return make(.twentyOne, subject: tile(game.tile), twentyOne: info)
        case .combat:
            return make(.combat)
        case .victory:
            return make(.victory)
        case .defeat:
            return make(.defeat)
        }
    }
}

extension RunPanel.Kind {
    /// The title of a panel of this kind (each kind its own).
    public var title: UIKey {
        switch self {
        case .begin: return .panelBegin
        case .roll: return .panelRoll
        case .preview: return .panelPreview
        case .blessing: return .panelBlessing
        case .crucible: return .panelCrucible
        case .reward: return .panelReward
        case .shop: return .panelShop
        case .event: return .panelEvent
        case .twentyOne: return .panelTwentyOne
        case .combat: return .panelCombat
        case .victory: return .panelVictory
        case .defeat: return .panelDefeat
        case .waiting: return .panelWaiting
        }
    }
}

extension GameSession {
    /// The board screen of the current state; nil without a run.
    public var screen: RunScreen? {
        guard let run else { return nil }
        return RunScreen(run: run, legal: legalActions, database: database, balance: balance)
    }

    /// The name of a content record in the session's language (the content texts, read only); its ID when it has none.
    public func contentName(_ id: ContentID) -> String { name(of: id, language) }

    /// The description of a content record in the session's language; nil when it has none.
    public func contentDescription(_ id: ContentID) -> String? {
        guard let record = database[id], let key = record.description, let text = database.text(key, language) else { return nil }
        return Self.fillValues(text, values: record.balance, language: language)
    }

    /// Fills the `{key}` placeholders of a description with the record's own numbers (its `balance` block), so the
    /// player reads "+8% ATK." instead of "+{atkPct} ATK." (F5-122). Keys ending in `Pct` and the fractions
    /// `lifesteal`, `critRate` and `counter` show as a percentage; other numbers as they are, with the language's decimal
    /// mark. A placeholder without a number stays as it is. Presentation only.
    nonisolated static func fillValues(_ text: String, values: [String: JSONValue], language: Language) -> String {
        guard text.contains("{") else { return text }
        var result = text
        for (key, value) in values {
            guard let number = value.doubleValue, result.contains("{\(key)}") else { continue }
            let percent = key.hasSuffix("Pct") || ["lifesteal", "critRate", "counter"].contains(key)
            result = result.replacingOccurrences(of: "{\(key)}", with: formatted(percent ? number * 100 : number,
                                                                                  language: language) + (percent ? "%" : ""))
        }
        return result
    }

    /// A number without trailing zeros (at most two decimals), with a decimal comma in Dutch.
    nonisolated static func formatted(_ number: Double, language: Language) -> String {
        let rounded = (number * 100).rounded() / 100
        var text = rounded == rounded.rounded() ? String(Int(rounded)) : String(rounded)
        if text.contains("."), text.hasSuffix("0") { text.removeLast() }
        return language == .nl ? text.replacingOccurrences(of: ".", with: ",") : text
    }

    /// The label of each option of an event, from the record's description ("A: … · B: …", F5-92 T2), in catalog
    /// order; nil when the description does not have one part per option (the app then names the option by number).
    public func eventOptionLabels(_ event: ContentID) -> [String]? {
        guard let count = database[event]?.eventData?.options.count, let text = contentDescription(event) else { return nil }
        return Self.optionLabels(text, count: count)
    }

    /// Splits an event description into one label per option at " · " outside parentheses ("B: dig (50%: … · 50%: …)"
    /// stays one option); a closing full stop is dropped.
    nonisolated static func optionLabels(_ description: String, count: Int) -> [String]? {
        var raw: [String] = [], current = "", depth = 0
        var rest = Substring(description)
        while let character = rest.first {
            if depth == 0, rest.hasPrefix(" · ") {
                raw.append(current); current = ""; rest = rest.dropFirst(3); continue
            }
            if character == "(" { depth += 1 } else if character == ")" { depth = max(0, depth - 1) }
            current.append(character); rest = rest.dropFirst()
        }
        raw.append(current)
        let parts = raw.map { part -> String in
            var label = part.trimmingCharacters(in: .whitespaces)
            if label.hasSuffix(".") { label.removeLast() }
            return label
        }
        guard parts.count == count, !parts.contains(where: \.isEmpty) else { return nil }
        return parts
    }
}
