// Permanent die modifications (GAME_DESIGN §5.7, CONTENT_CATALOG §11 Tekens): engraving, rearranging,
// melting, cursing, Graveertekens and die counters; EXP: face chisel, element inlay and pruning.
//
// Every operation checks its preconditions first and throws without changing the run; it never clamps a
// request silently. Caps come from BalanceConfig (`caps.*`, `economy.meltGold`) or the die's content.
// Which tile, event or shop offers an operation (and at what price) is Fase 5; this is only the die logic.

public enum CrucibleError: Error, Equatable, CustomStringConvertible {
    case dieNotFound(DieIID)
    case unknownDefinition(ContentID)
    /// Die edits happen on the board, never during a combat or after the run ended.
    case notOnBoard(RunPhase)
    /// The paid engraving service is only open in phase `shop` (step 5.5-6, F5-76).
    case notInShop(RunPhase)
    /// The free engraving of an event only happens in phase `event` (step 5.6-5, F5-80 E10).
    case notInEvent(RunPhase)
    case invalidFace(Int)
    case sameFace(Int)
    case notEngravable(ContentID)
    case engravingLimit(DieIID, max: Int)
    case faceValueLimit(DieIID, face: Int, max: Int)
    case noEngravingTokens
    case flagMissing(RulesetFlag)
    case notAllowedFace(ContentID)
    case specialFaceLimit(DieIID)
    case faceHasSpecial(DieIID, face: Int)
    case elementLimit(DieIID)
    case unknownCounter(ContentID, String)
    case counterNeedsFace(String)
    case invalidAmount(Int)

    public var description: String {
        switch self {
        case .dieNotFound(let iid): return "the hero has no die \(iid)"
        case .unknownDefinition(let id): return "die \(id) is missing from the content"
        case .notOnBoard(let phase): return "dice can only be changed on the board (phase: \(phase.rawValue))"
        case .notInShop(let phase): return "the engraving service is only open in a shop (phase: \(phase.rawValue))"
        case .notInEvent(let phase): return "the free engraving of an event only happens in an event (phase: \(phase.rawValue))"
        case .invalidFace(let i): return "face \(i) is not a face index 0–5"
        case .sameFace(let i): return "rearranging needs two different faces (got \(i) twice)"
        case .notEngravable(let id): return "\(id) cannot be engraved"
        case .engravingLimit(let iid, let max): return "die \(iid) already has \(max) engravings"
        case .faceValueLimit(let iid, let face, let max): return "face \(face) of die \(iid) is already at the maximum of \(max)"
        case .noEngravingTokens: return "no Graveertekens left"
        case .flagMissing(let flag): return "this needs the ruleset flag '\(flag.rawValue)'"
        case .notAllowedFace(let id): return "\(id) cannot be put on a die this way"
        case .specialFaceLimit(let iid): return "die \(iid) already has its one extra special face"
        case .faceHasSpecial(let iid, let face): return "face \(face) of die \(iid) already has a special face"
        case .elementLimit(let iid): return "die \(iid) already has an element inlay"
        case .unknownCounter(let id, let name): return "\(id) has no counter '\(name)'"
        case .counterNeedsFace(let name): return "counter '\(name)' is per face: a face index is required"
        case .invalidAmount(let a): return "amount must be ≥ 1 (got \(a))"
        }
    }
}

public struct Crucible: Sendable {
    public let database: ContentDatabase
    public let balance: BalanceConfig

    public init(database: ContentDatabase, balance: BalanceConfig) { self.database = database; self.balance = balance }

    /// Where an engraving comes from: free (Smeltkroes), paid with a Graveerteken, the engraving service of a shop
    /// (step 5.5-6, F5-60, F5-76), or the free engraving of an event (step 5.6-5, F5-80 E10). The shop's price and
    /// gold are the RunManager's; `shop` works only in phase `shop` and `event` only in phase `event`, both only for
    /// `engrave`. `free` and `token` stay on the board.
    public enum EngravingSource: String, Sendable { case free, token, shop, event }

    /// Face roles a face chisel may add (CATALOG §11 upgrade.face_chisel: 🛡/👑, not ★).
    public static let chiselRoles: Set<FaceRole> = [.shield, .crown]

    // MARK: Helpers

    func resolve(_ run: RunState, _ iid: DieIID) throws -> (index: Int, die: ResolvedDie) {
        guard let i = run.hero.dice.firstIndex(where: { $0.iid == iid }) else { throw CrucibleError.dieNotFound(iid) }
        do { return (i, try ResolvedDie(run.hero.dice[i], database: database)) } catch {
            throw CrucibleError.unknownDefinition(run.hero.dice[i].defID)
        }
    }

    func requireBoard(_ run: RunState) throws {
        // On the board: between moves, or at a tile choice (the Smeltkroes, step 5.3).
        guard run.phase == .awaitingRoll || run.phase == .choice else { throw CrucibleError.notOnBoard(run.phase) }
    }

    /// The narrow event source (step 5.6-5, F5-80 E10, like F5-76 for the shop): `rearrange` (De Oude Smid B) and
    /// `curse` (De Scheve Teerling A) also work in phase `event`. Melting, chiselling, inlaying and pruning stay on the
    /// board. The player never reaches the Crucible in phase `event`: the RunManager's only actions there are the
    /// event choices.
    func requireBoardOrEvent(_ run: RunState) throws {
        guard run.phase == .event else { return try requireBoard(run) }
    }

    func requireFace(_ face: Int) throws {
        guard (0..<ResolvedDie.faceCount).contains(face) else { throw CrucibleError.invalidFace(face) }
    }

    func require(_ flags: RulesetFlag..., in run: RunState) throws {
        for flag in flags where !run.ruleset.has(flag) { throw CrucibleError.flagMissing(flag) }
    }

    // MARK: Core

    /// +1 on one face. At most `caps.engravingsPerDie` per die and a face value of at most `caps.faceValueMax`.
    public func engrave(_ iid: DieIID, face: Int, source: EngravingSource, in run: inout RunState) throws {
        switch source {
        case .shop: guard run.phase == .shop else { throw CrucibleError.notInShop(run.phase) }
        case .event: guard run.phase == .event else { throw CrucibleError.notInEvent(run.phase) }
        case .free, .token: try requireBoard(run)
        }
        try requireFace(face)
        let (i, die) = try resolve(run, iid)
        guard die.data.isEngravable else { throw CrucibleError.notEngravable(die.instance.defID) }
        guard die.totalEngravings < balance.caps.engravingsPerDie else {
            throw CrucibleError.engravingLimit(iid, max: balance.caps.engravingsPerDie)
        }
        guard die.rawValue(face) < balance.caps.faceValueMax else {
            throw CrucibleError.faceValueLimit(iid, face: face, max: balance.caps.faceValueMax)
        }
        if source == .token {
            guard run.hero.engravingTokens > 0 else { throw CrucibleError.noEngravingTokens }
            run.hero.engravingTokens -= 1
        }
        run.hero.dice[i].engravings[face] += 1
    }

    /// Swaps two faces of one die, including special faces; engravings, per-face counters and an element
    /// inlay move with their face (F3-2).
    public func rearrange(_ iid: DieIID, _ a: Int, _ b: Int, in run: inout RunState) throws {
        try requireBoardOrEvent(run)
        try requireFace(a); try requireFace(b)
        guard a != b else { throw CrucibleError.sameFace(a) }
        let (i, die) = try resolve(run, iid)
        var inst = run.hero.dice[i]
        let fa = die.baseFace(a), fb = die.baseFace(b)
        inst.faceOverrides[String(a)] = fb
        inst.faceOverrides[String(b)] = fa
        for key in [String(a), String(b)] where inst.faceOverrides[key] == die.data.faces[Int(key)!] {
            inst.faceOverrides[key] = nil   // back to the definition: store only deviations (TECH §7.2)
        }
        inst.engravings.swapAt(a, b)
        for (name, spec) in die.data.counters ?? [:] where spec.scope == .perFace {
            let ka = ResolvedDie.perFaceKey(name, a), kb = ResolvedDie.perFaceKey(name, b)
            (inst.counters[ka], inst.counters[kb]) = (inst.counters[kb], inst.counters[ka])
        }
        if let inlay = inst.element, inlay.face == a || inlay.face == b {
            inst.element?.face = inlay.face == a ? b : a
        }
        run.hero.dice[i] = inst
    }

    /// Destroys a die for `economy.meltGold` gold. Returns the gold gained.
    @discardableResult
    public func melt(_ iid: DieIID, in run: inout RunState) throws -> Int {
        try requireBoard(run)
        let (i, _) = try resolve(run, iid)
        run.hero.dice.remove(at: i)
        run.hero.gold += balance.economy.meltGold
        return balance.economy.meltGold
    }

    /// −1 on one face (Onheil, e.g. De Scheve Teerling): first the base value, then an engraving; never below
    /// `caps.faceValueMin`. Returns false when the face is already at the minimum (nothing changes).
    @discardableResult
    public func curse(_ iid: DieIID, face: Int, in run: inout RunState) throws -> Bool {
        try requireBoardOrEvent(run)
        try requireFace(face)
        let (i, die) = try resolve(run, iid)
        let base = die.baseFace(face)
        if base.value > balance.caps.faceValueMin {
            run.hero.dice[i].faceOverrides[String(face)] = FaceSpec(value: base.value - 1, special: base.special)
            return true
        }
        if run.hero.dice[i].engravings[face] > 0 {
            run.hero.dice[i].engravings[face] -= 1
            return true
        }
        return false
    }

    /// Adds Graveertekens up to `caps.engravingTokensMax`. Returns how many were lost to the cap.
    @discardableResult
    public func gainEngravingTokens(_ amount: Int, in run: inout RunState) throws -> Int {
        guard amount >= 1 else { throw CrucibleError.invalidAmount(amount) }
        let room = max(0, balance.caps.engravingTokensMax - run.hero.engravingTokens)
        run.hero.engravingTokens += min(room, amount)
        return amount - min(room, amount)
    }

    /// Raises a die counter declared in the die's content (`dieCounterAdd`), up to its cap. A `perFace`
    /// counter needs a face; its cap is the total over all faces. Returns the amount actually added.
    /// Not limited to the board: Ziel and As grow at a kill or at the end of a combat.
    @discardableResult
    public func addCounter(_ iid: DieIID, _ name: String, amount: Int, face: Int? = nil, in run: inout RunState) throws -> Int {
        guard amount >= 1 else { throw CrucibleError.invalidAmount(amount) }
        let (i, die) = try resolve(run, iid)
        guard let spec = die.data.counters?[name], let cap = die.counterMax(name, balance: balance) else {
            throw CrucibleError.unknownCounter(die.instance.defID, name)
        }
        switch spec.scope {
        case .allFaces, .none:
            let current = run.hero.dice[i].counters[name] ?? 0
            let added = max(0, min(amount, cap - current))
            if added > 0 { run.hero.dice[i].counters[name] = current + added }
            return added
        case .perFace:
            guard let face else { throw CrucibleError.counterNeedsFace(name) }
            try requireFace(face)
            let added = max(0, min(amount, cap - die.perFaceTotal(name)))
            if added > 0 { run.hero.dice[i].counters[ResolvedDie.perFaceKey(name, face), default: 0] += added }
            return added
        }
    }

    // MARK: EXP (Tekens, flag `upgrades`)

    /// Vlakbeitel: a face becomes a shield or crown face (value kept). At most one special face more than the
    /// definition has.
    public func chisel(_ iid: DieIID, face: Int, to special: ContentID, in run: inout RunState) throws {
        try require(.upgrades, in: run)
        try requireBoard(run)
        try requireFace(face)
        let (i, die) = try resolve(run, iid)
        guard let def = database[special], def.isReady, let role = def.faceData?.role, Self.chiselRoles.contains(role) else {
            throw CrucibleError.notAllowedFace(special)
        }
        let base = die.baseFace(face)
        guard base.special == nil || base.special == "face.plain" else { throw CrucibleError.faceHasSpecial(iid, face: face) }
        guard die.specialFaceCount < die.definitionSpecialFaceCount + 1 else { throw CrucibleError.specialFaceLimit(iid) }
        run.hero.dice[i].faceOverrides[String(face)] = FaceSpec(value: base.value, special: special)
    }

    /// Elementinleg: an element face on one plain face; one per die. Needs `upgrades` and `elements`.
    public func inlay(_ iid: DieIID, face: Int, element: ContentID, in run: inout RunState) throws {
        try require(.upgrades, .elements, in: run)
        try requireBoard(run)
        try requireFace(face)
        let (i, die) = try resolve(run, iid)
        guard let def = database[element], def.isReady, def.faceData?.role == .element else { throw CrucibleError.notAllowedFace(element) }
        guard run.hero.dice[i].element == nil else { throw CrucibleError.elementLimit(iid) }
        let base = die.baseFace(face)
        guard base.special == nil || base.special == "face.plain" else { throw CrucibleError.faceHasSpecial(iid, face: face) }
        run.hero.dice[i].element = DieInstance.ElementInlay(face: face, element: element.rawValue)
    }

    /// Snoeien: destroys a die for one Graveerteken (lost if at the cap). Returns the tokens gained.
    @discardableResult
    public func prune(_ iid: DieIID, in run: inout RunState) throws -> Int {
        try require(.upgrades, in: run)
        try requireBoard(run)
        let (i, _) = try resolve(run, iid)
        run.hero.dice.remove(at: i)
        return 1 - (try gainEngravingTokens(1, in: &run))
    }
}
