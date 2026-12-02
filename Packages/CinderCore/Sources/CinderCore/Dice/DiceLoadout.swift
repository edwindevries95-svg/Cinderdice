// Where the hero's dice stand (GAME_DESIGN §5.1–§5.2, D19): the Slagrij, the reserve, the Padslots and the
// Voortekenslot. Answers which dice roll in combat (or the Vuist) and on the board (instances or the virtual
// default path dice).
//
// Rules:
// - Slagrij: `hero.combatSlots` slots; the slot costs of the dice in it (Tweeling 2) add up to at most that.
//   Growth: `structure.combatSlotsStart` +1 per floor in `structure.combatSlotGrowthFloors`, up to
//   `caps.combatSlotsMax`; slots never shrink (relics and Tekens can add more).
// - Reserve: `structure.reserveSlots` dice that do nothing. Padslots: `structure.pathSlots`, only with X1
//   (`pathDice`). Voortekenslot: one, only with X4 (`omenDie`); it counts for patterns, not for movement.
// - Context: the row takes combat dice, Pad- and Voortekenslot take path dice; the reserve takes any die.
// - Moving is free and only outside combat; moving onto an occupied place swaps both dice, if both fit.
// - F3-4 / F3-10: without X1, or for an empty Padslot, the movement roll uses `structure.defaultPathDice`.

public enum LoadoutError: Error, Equatable, CustomStringConvertible {
    case dieNotFound(DieIID)
    case unknownDefinition(ContentID)
    case notOnBoard(RunPhase)
    case flagMissing(RulesetFlag)
    case invalidLocation(DieLocation)
    case wrongContext(ContentID, DieLocation.Area)
    case notEnoughSlots(used: Int, available: Int)
    case noRoom(ContentID)
    case notAHeroDie(ContentID)

    public var description: String {
        switch self {
        case .dieNotFound(let iid): return "the hero has no die \(iid)"
        case .unknownDefinition(let id): return "die \(id) is missing from the content"
        case .notOnBoard(let phase): return "dice can only be moved outside combat (phase: \(phase.rawValue))"
        case .flagMissing(let flag): return "this needs the ruleset flag '\(flag.rawValue)'"
        case .invalidLocation(let l): return "\(l.area.rawValue)(\(l.index)) is not a slot"
        case .wrongContext(let id, let area): return "\(id) cannot stand in the \(area.rawValue)"
        case .notEnoughSlots(let used, let available): return "the Slagrij would use \(used) slots, \(available) available"
        case .noRoom(let id): return "no room for \(id) in the Slagrij, Padslots or reserve"
        case .notAHeroDie(let id): return "\(id) is not a ready hero die"
        }
    }
}

/// A die of the movement roll: a real Padsteen or a virtual default die (F3-4).
public enum MovementDie: Equatable, Sendable {
    case instance(DieIID)
    case virtual(ContentID)
}

public struct DiceLoadout: Sendable {
    public let database: ContentDatabase
    public let balance: BalanceConfig

    public init(database: ContentDatabase, balance: BalanceConfig) { self.database = database; self.balance = balance }

    // MARK: Capacity

    /// Slagslots on a floor without bonuses (D19): start + one per growth floor reached, up to the cap.
    public func combatSlots(onFloor floor: Int) -> Int {
        let s = balance.structure
        return min(balance.caps.combatSlotsMax, s.combatSlotsStart + s.combatSlotGrowthFloors.filter { floor >= $0 }.count)
    }

    /// Applies D19 growth for the current floor; never lowers the slots. Returns the number of new slots.
    @discardableResult
    public func applySlotGrowth(in run: inout RunState) -> Int {
        let target = combatSlots(onFloor: run.floor)
        guard target > run.hero.combatSlots else { return 0 }
        defer { run.hero.combatSlots = target }
        return target - run.hero.combatSlots
    }

    func dieData(_ id: ContentID) throws -> DieData {
        guard let d = database[id]?.dieData else { throw LoadoutError.unknownDefinition(id) }
        return d
    }

    /// Slots used in the Slagrij (sum of slot costs).
    public func usedCombatSlots(_ run: RunState) throws -> Int {
        try run.hero.dice.filter { $0.location.area == .row }.reduce(0) { $0 + (try dieData($1.defID)).slotCost }
    }

    // MARK: Places

    /// Number of places in an area for this run (0 if the area is switched off by a flag).
    public func capacity(_ area: DieLocation.Area, _ run: RunState) -> Int {
        switch area {
        case .row: return run.hero.combatSlots
        case .reserve: return balance.structure.reserveSlots
        case .path: return run.ruleset.has(.pathDice) ? balance.structure.pathSlots : 0
        case .omen: return run.ruleset.has(.omenDie) ? 1 : 0
        }
    }

    /// Whether a die with this definition may stand in an area (flags and context; not the free space).
    func check(_ id: ContentID, at location: DieLocation, _ run: RunState) throws {
        let data = try dieData(id)
        switch location.area {
        case .path: if !run.ruleset.has(.pathDice) { throw LoadoutError.flagMissing(.pathDice) }
        case .omen: if !run.ruleset.has(.omenDie) { throw LoadoutError.flagMissing(.omenDie) }
        case .row, .reserve: break
        }
        guard (0..<capacity(location.area, run)).contains(location.index) else { throw LoadoutError.invalidLocation(location) }
        switch location.area {
        case .row: if !data.contexts.allowsCombat { throw LoadoutError.wrongContext(id, .row) }
        case .path, .omen: if !data.contexts.allowsPath { throw LoadoutError.wrongContext(id, location.area) }
        case .reserve: break
        }
    }

    /// Moves a die. Onto an occupied place the two dice swap. Throws, without changes, if either die does not
    /// fit or the Slagrij would need more slots than it has.
    public func move(_ iid: DieIID, to target: DieLocation, in run: inout RunState) throws {
        guard run.phase == .awaitingRoll else { throw LoadoutError.notOnBoard(run.phase) }
        guard let i = run.hero.dice.firstIndex(where: { $0.iid == iid }) else { throw LoadoutError.dieNotFound(iid) }
        let source = run.hero.dice[i].location
        guard source != target else { return }
        try check(run.hero.dice[i].defID, at: target, run)
        var next = run
        next.hero.dice[i].location = target
        if let j = run.hero.dice.firstIndex(where: { $0.location == target }) {
            try check(run.hero.dice[j].defID, at: source, run)
            next.hero.dice[j].location = source
        }
        let used = try usedCombatSlots(next)
        if used > next.hero.combatSlots { throw LoadoutError.notEnoughSlots(used: used, available: next.hero.combatSlots) }
        run = next
    }

    /// Adds a new die to the run (drop, shop, event) at the first place it fits: Slagrij → Padslot → reserve.
    @discardableResult
    public func acquire(_ id: ContentID, origin: DieOrigin = .run, in run: inout RunState) throws -> DieIID {
        guard let def = database[id], def.isReady, def.isHeroDie, let data = def.dieData else { throw LoadoutError.notAHeroDie(id) }
        let taken = Set(run.hero.dice.map(\.location))
        func free(_ area: DieLocation.Area) -> DieLocation? {
            (0..<capacity(area, run)).map { DieLocation(area, $0) }.first { !taken.contains($0) }
        }
        var place: DieLocation?
        if data.contexts.allowsCombat, let row = free(.row), try usedCombatSlots(run) + data.slotCost <= run.hero.combatSlots {
            place = row
        }
        if place == nil, data.contexts.allowsPath { place = free(.path) }
        if place == nil { place = free(.reserve) }
        guard let place else { throw LoadoutError.noRoom(id) }
        let iid = DieIID(run.nextDieIID)
        run.nextDieIID += 1
        run.hero.dice.append(DieInstance(iid: iid, defID: id, origin: origin, location: place))
        return iid
    }

    // MARK: Who rolls

    /// The Slagstenen in row order. Empty means the hero strikes with the Vuist (`combat.fistValue`).
    public func combatDice(_ run: RunState) -> [DieInstance] {
        run.hero.dice.filter { $0.location.area == .row }.sorted { $0.location.index < $1.location.index }
    }

    public func usesFist(_ run: RunState) -> Bool { combatDice(run).isEmpty }

    public var fistValue: Int { balance.combat.fistValue }

    /// The dice of the movement roll, one per Padslot: the Padsteen, or the default die for that slot.
    public func movementDice(_ run: RunState) -> [MovementDie] {
        let defaults = balance.structure.defaultPathDice.map { ContentID($0) }
        let count = run.ruleset.has(.pathDice) ? balance.structure.pathSlots : defaults.count
        return (0..<count).map { i in
            if let die = run.hero.dice.first(where: { $0.location == .path(i) }) { return .instance(die.iid) }
            return .virtual(defaults[i % defaults.count])
        }
    }

    /// The Voortekensteen (patterns only), if X4 is on and the slot is filled.
    public func omenDie(_ run: RunState) -> DieInstance? {
        run.ruleset.has(.omenDie) ? run.hero.dice.first { $0.location == .omen } : nil
    }

    // MARK: Consistency

    /// Loadout problems the content-free `RunState.invariantViolations` cannot see.
    public func violations(_ run: RunState) -> [String] {
        var v: [String] = []
        for die in run.hero.dice {
            do { try check(die.defID, at: die.location, run) } catch { v.append("\(die.iid): \(error)") }
        }
        if let used = try? usedCombatSlots(run), used > run.hero.combatSlots {
            v.append("the Slagrij uses \(used) slots, \(run.hero.combatSlots) available")
        }
        return v
    }
}
