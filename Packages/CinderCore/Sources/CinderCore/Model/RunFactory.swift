import Foundation

/// Creates the initial state of a run from content, balance and the frozen meta loadout. No gameplay values are
/// hard-coded: hero stats, slots and starting dice come from BalanceConfig, definitions from the ContentDatabase.
public enum RunFactory {
    public enum Error: Swift.Error, Equatable, CustomStringConvertible {
        case invalidRuleset([Ruleset.ValidationError])
        case profileMismatch(content: RulesetProfile, ruleset: RulesetProfile)
        case stageNotPlayable(ContentID)
        case dieNotPlayable(ContentID)

        public var description: String {
            switch self {
            case .invalidRuleset(let e): return "invalid ruleset: \(e.map(\.description).joined(separator: "; "))"
            case .profileMismatch(let c, let r): return "content profile \(c.rawValue) does not match ruleset profile \(r.rawValue)"
            case .stageNotPlayable(let id): return "stage \(id) is missing or not ready"
            case .dieNotPlayable(let id): return "die \(id) is missing, not ready or not usable in combat"
            }
        }
    }

    public static func newRun(runID: UUID, seed: RunSeed, ruleset: Ruleset, stage: ContentID, meta: MetaLoadout,
                              database: ContentDatabase, balance: BalanceConfig) throws -> RunState {
        let problems = ruleset.validate()
        guard problems.isEmpty else { throw Error.invalidRuleset(problems) }
        guard database.profile == ruleset.profile else {
            throw Error.profileMismatch(content: database.profile, ruleset: ruleset.profile)
        }
        guard let stageDef = database[stage], stageDef.kind == .stage, stageDef.isReady else { throw Error.stageNotPlayable(stage) }

        var nextIID = 1
        var dice: [DieInstance] = []
        let slots = balance.structure.combatSlotsStart
        var usedSlots = 0
        /// Slot cost of a playable combat die (Tweeling 2).
        func slotCost(_ id: ContentID) throws -> Int {
            guard let def = database[id], def.isReady, let die = def.dieData, die.contexts.allowsCombat else { throw Error.dieNotPlayable(id) }
            return die.slotCost
        }
        // Erfstenen first (GAME_DESIGN §5.6), then the starting dice until the starting slots are filled; a die
        // whose slot cost no longer fits is skipped.
        for heirloom in meta.heirlooms.sorted(by: { $0.slot < $1.slot }) {
            let cost = try slotCost(heirloom.defID)
            guard usedSlots + cost <= slots else { continue }
            var engravings = heirloom.engravings + Array(repeating: 0, count: max(0, 6 - heirloom.engravings.count))
            engravings = Array(engravings.prefix(6))
            dice.append(DieInstance(iid: DieIID(nextIID), defID: heirloom.defID, origin: .heirloom,
                                    location: .row(dice.count), engravings: engravings))
            nextIID += 1; usedSlots += cost
        }
        for id in balance.structure.startingDice.map({ ContentID($0) }) {
            let cost = try slotCost(id)
            guard usedSlots + cost <= slots else { continue }
            dice.append(DieInstance(iid: DieIID(nextIID), defID: id, origin: .start, location: .row(dice.count)))
            nextIID += 1; usedSlots += cost
        }

        let h = balance.hero
        let hero = HeroState(archetype: nil, hp: h.maxHP, gold: 0, potionCharges: h.potionCharges, potionCapacity: h.potionCapacity,
                             engravingTokens: h.engravingTokens, gear: [:], blessings: [], upgrades: [], dice: dice,
                             combatSlots: slots, statuses: [], statGainsMilli: [:])
        var run = RunState(schemaVersion: RunState.currentSchemaVersion, runID: runID, seed: seed, ruleset: ruleset,
                        contentHash: database.contentHash, balanceHash: balance.hash, rng: RNGStreams(seed: seed.value),
                        stageID: stage, floor: 1, turn: 0, phase: .awaitingRoll,
                        board: BoardState(tiles: [], position: 0, beacons: [], shadows: []), hero: hero, metaSnapshot: meta,
                        counters: .zero, budget: TriggerBudget(), stats: .zero, combat: nil, nextDieIID: nextIID, extensions: [:])
        applyItemRules(&run, database: database, balance: balance)
        return run
    }

    /// Fase 6 (F6-2): the relic rules that change the start (ItemRules). Kettingschakel: the first Slagrij growth is
    /// there from the start (D19; the growth on its floor then adds nothing). Diepe Kelk: more potion capacity, within
    /// the caps. Without such a relic the run is unchanged.
    static func applyItemRules(_ run: inout RunState, database: ContentDatabase, balance: BalanceConfig) {
        let rules = ItemRules(database: database, balance: balance)
        if rules.hasEarlySlot(run), let first = balance.structure.combatSlotGrowthFloors.min() {
            run.hero.combatSlots = max(run.hero.combatSlots,
                                       DiceLoadout(database: database, balance: balance).combatSlots(onFloor: first))
        }
        let extra = rules.potionCapacityBonus(run)
        if extra != 0 {
            run.hero.potionCapacity = CapPolicy(balance).clampPotionCapacity(run.hero.potionCapacity + extra)
        }
    }
}
