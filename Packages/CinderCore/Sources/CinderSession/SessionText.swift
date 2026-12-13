import Foundation
import CinderCore

// App texts (P2-2, F5-107 S-1 option B). Every action and every event the engine can produce maps to a stable
// `TextKey`; the texts themselves are in `Resources/loc/nl.json` and `Resources/loc/en.json` of this target, in the same
// format as the content texts (named placeholders such as `{gold}`). The content texts (`loc/*.json` of the packs) are
// only read, through `ContentDatabase.text`. The mapping is exhaustive: a new action or event does not compile until it
// has a key, and UT-SES-06 checks that every key has an NL and an EN text with the same placeholders.

/// A stable key of an app text. The raw value is the key in `nl.json` and `en.json`.
public enum TextKey: String, CaseIterable, Sendable {
    // Actions
    case actionBeginRun = "action.beginRun"
    case actionRollMovement = "action.rollMovement"
    case actionConfirmMovement = "action.confirmMovement"
    case actionChoose = "action.choose"
    case actionSkipChoice = "action.skipChoice"
    case actionEngrave = "action.engrave"
    case actionRearrange = "action.rearrange"
    case actionMelt = "action.melt"
    case actionCombatStep = "action.combatStep"
    case actionCombatDecide = "action.combatDecide"
    case actionFinishCombat = "action.finishCombat"
    case actionEquipGear = "action.equipGear"
    case actionDiscardGear = "action.discardGear"
    case actionTakeDie = "action.takeDie"
    case actionSkipDie = "action.skipDie"
    case actionBuyDie = "action.buyDie"
    case actionBuyGear = "action.buyGear"
    case actionBuyPotion = "action.buyPotion"
    case actionBuyEngraving = "action.buyEngraving"
    case actionRerollShop = "action.rerollShop"
    case actionLeaveShop = "action.leaveShop"
    case actionEventOption = "action.event.option"
    case actionEventUpgradeGear = "action.event.upgradeGear"
    case actionEventReshape = "action.event.reshape"
    case actionEventEngrave = "action.event.engrave"
    case actionEventSkipEngraving = "action.event.skipEngraving"
    case actionTwentyOneBet = "action.twentyOne.bet"
    case actionTwentyOneLeave = "action.twentyOne.leave"
    case actionTwentyOneDraw = "action.twentyOne.draw"
    case actionTwentyOneStand = "action.twentyOne.stand"
    case actionTwentyOneTakeGold = "action.twentyOne.takeGold"
    case actionTwentyOneTakeGear = "action.twentyOne.takeGear"
    // Run events
    case eventBoardGenerated = "event.boardGenerated"
    case eventMovementRolled = "event.movementRolled"
    case eventNewFloor = "event.newFloor"
    case eventGatePassed = "event.gatePassed"
    case eventGateGold = "event.gateGold"
    case eventTileReached = "event.tileReached"
    case eventChoiceOffered = "event.choiceOffered"
    case eventBlessingChosen = "event.blessingChosen"
    case eventChoiceSkipped = "event.choiceSkipped"
    case eventDieEngraved = "event.dieEngraved"
    case eventDieRearranged = "event.dieRearranged"
    case eventDieMelted = "event.dieMelted"
    case eventCombatStarted = "event.combatStarted"
    case eventCombatFinished = "event.combatFinished"
    case eventCombatGold = "event.combatGold"
    case eventRewardOffered = "event.rewardOffered"
    case eventGearEquipped = "event.gearEquipped"
    case eventGearDiscarded = "event.gearDiscarded"
    case eventDieTaken = "event.dieTaken"
    case eventDieSkipped = "event.dieSkipped"
    case eventShopOpened = "event.shopOpened"
    case eventDiePurchased = "event.diePurchased"
    case eventGearPurchased = "event.gearPurchased"
    case eventPotionPurchased = "event.potionPurchased"
    case eventEngravingPurchased = "event.engravingPurchased"
    case eventShopRerolled = "event.shopRerolled"
    case eventShopLeft = "event.shopLeft"
    case eventEventStarted = "event.eventStarted"
    case eventEventChosen = "event.eventChosen"
    case eventCurseApplied = "event.curseApplied"
    case eventCursesCountedDown = "event.cursesCountedDown"
    case eventThiefRepaid = "event.thiefRepaid"
    case eventShadowPlaced = "event.shadowPlaced"
    case eventShadowBanished = "event.shadowBanished"
    case eventDuelWon = "event.duelWon"
    case eventDuelLost = "event.duelLost"
    case eventFinalGatePassed = "event.finalGatePassed"
    case eventRunEnded = "event.runEnded"
    case eventBeaconsBuilt = "event.beaconsBuilt"
    case eventBeaconGold = "event.beaconGold"
    case eventRunEffect = "event.runEffect"
    case eventFortuneGold = "event.fortune.gold"
    case eventFortunePotionCharges = "event.fortune.potionCharges"
    case eventFortuneGear = "event.fortune.gear"
    case eventFortuneDie = "event.fortune.die"
    case eventFortuneBlessings = "event.fortune.blessings"
    case eventTwentyOneStarted = "event.twentyOne.started"
    case eventTwentyOneBet = "event.twentyOne.bet"
    case eventTwentyOneLeft = "event.twentyOne.left"
    case eventTwentyOneDrawn = "event.twentyOne.drawn"
    case eventTwentyOneSettled = "event.twentyOne.settled"
    case eventTwentyOneConsolation = "event.twentyOne.consolation"
    // Movement events
    case movementPassed = "movement.passed"
    case movementCompletedFloor = "movement.completedFloor"
    case movementLanded = "movement.landed"
    case movementStoppedAtFinalGate = "movement.stoppedAtFinalGate"
    // Combat events
    case combatRoundStarted = "combat.roundStarted"
    case combatHeal = "combat.heal"
    case combatStatusTick = "combat.statusTick"
    case combatDiceRolled = "combat.diceRolled"
    case combatDiceRolledRite = "combat.diceRolledRite"
    case combatInitiative = "combat.initiative"
    case combatStrikeHit = "combat.strikeHit"
    case combatStrikeCrit = "combat.strikeCrit"
    case combatStrikeMissed = "combat.strikeMissed"
    case combatEffect = "combat.effect"
    case combatSuppressed = "combat.suppressed"
    case combatShieldExpired = "combat.shieldExpired"
    case combatBossPhase = "combat.bossPhase"
    case combatRoundEnded = "combat.roundEnded"
    case combatDecision = "combat.decision"
    case combatDecided = "combat.decided"
    case combatPotion = "combat.potion"
    case combatEnemyAdvanced = "combat.enemyAdvanced"
    case combatEnded = "combat.ended"
    // Values inside a line
    case sideHero = "value.side.hero"
    case sideEnemy = "value.side.enemy"
    case sideSystem = "value.side.system"
    case outcomeVictory = "value.outcome.victory"
    case outcomeDefeat = "value.outcome.defeat"
    case outcomeAbandoned = "value.outcome.abandoned"
    case outcomeFled = "value.outcome.fled"
    case twentyOneBust = "value.twentyOne.bust"
    case twentyOneLost = "value.twentyOne.lost"
    case twentyOneTie = "value.twentyOne.tie"
    case twentyOneWon = "value.twentyOne.won"
    case twentyOneWonExact = "value.twentyOne.wonExact"
    case slotWeapon = "value.slot.weapon"
    case slotShield = "value.slot.shield"
    case slotGloves = "value.slot.gloves"
    case slotBoots = "value.slot.boots"
    case rarityCommon = "value.rarity.common"
    case rarityUncommon = "value.rarity.uncommon"
    case rarityRare = "value.rarity.rare"
    case rarityLegendary = "value.rarity.legendary"
    case rarityMythic = "value.rarity.mythic"
    case decisionPotion = "value.decision.potion"
    case decisionAfterRoll = "value.decision.afterRoll"
    case optionDrink = "value.option.drink"
    case optionSkip = "value.option.skip"
}

/// A value inside a line; rendered by `GameSession.text(_:)` in the session's language.
public enum SessionValue: Equatable, Sendable {
    case int(Int)
    case ints([Int])
    /// A content definition; rendered with its name from the content texts.
    case content(ContentID)
    /// A die of the hero; rendered with the name of its definition.
    case die(DieIID)
    /// Another app text (a side, an outcome, a slot …).
    case key(TextKey)
    /// A string from the engine that has no app text (for example an effect name in the combat log).
    case text(String)
}

/// One line of app text: a key and the values for its placeholders.
public struct SessionLine: Equatable, Sendable {
    public let key: TextKey
    public let args: [String: SessionValue]
    public init(_ key: TextKey, _ args: [String: SessionValue] = [:]) { self.key = key; self.args = args }
}

/// The app texts per language, read from this target's resources.
public struct SessionTexts: Sendable {
    public let tables: [Language: [String: String]]

    public init(tables: [Language: [String: String]]) { self.tables = tables }

    public enum LoadError: Error, CustomStringConvertible {
        case missing(Language)
        case unreadable(Language, String)
        public var description: String {
            switch self {
            case .missing(let l): return "the app texts for \(l.rawValue) are missing"
            case .unreadable(let l, let r): return "the app texts for \(l.rawValue) cannot be read: \(r)"
            }
        }
    }

    /// Loads `loc/nl.json` and `loc/en.json` from the bundle of CinderSession.
    public static func bundled() throws -> SessionTexts {
        var tables: [Language: [String: String]] = [:]
        for language in Language.allCases {
            guard let url = Bundle.module.url(forResource: language.rawValue, withExtension: "json", subdirectory: "loc") else {
                throw LoadError.missing(language)
            }
            do {
                tables[language] = try JSONDecoder().decode([String: String].self, from: Data(contentsOf: url))
            } catch {
                throw LoadError.unreadable(language, "\(error)")
            }
        }
        return SessionTexts(tables: tables)
    }

    public func template(_ key: TextKey, _ language: Language) -> String? { tables[language]?[key.rawValue] }

    /// The names of the placeholders `{name}` in a template.
    public static func placeholders(_ template: String) -> Set<String> {
        var names: Set<String> = []
        var rest = Substring(template)
        while let open = rest.firstIndex(of: "{"), let close = rest[open...].firstIndex(of: "}") {
            names.insert(String(rest[rest.index(after: open)..<close]))
            rest = rest[rest.index(after: close)...]
        }
        return names
    }
}

/// The mapping from actions and events to lines. Pure presentation: it reads what the engine reported and decides
/// nothing about the game.
public enum SessionLines {
    public static func line(for action: GameAction) -> SessionLine {
        switch action {
        case .beginRun: return SessionLine(.actionBeginRun)
        case .rollMovement: return SessionLine(.actionRollMovement)
        case .confirmMovement: return SessionLine(.actionConfirmMovement)
        case .choose(let index): return SessionLine(.actionChoose, ["number": .int(index + 1)])
        case .skipChoice: return SessionLine(.actionSkipChoice)
        case .engrave(let die, let face): return SessionLine(.actionEngrave, ["die": .die(die), "face": .int(face + 1)])
        case .rearrange(let die, let a, let b):
            return SessionLine(.actionRearrange, ["die": .die(die), "faceA": .int(a + 1), "faceB": .int(b + 1)])
        case .melt(let die): return SessionLine(.actionMelt, ["die": .die(die)])
        case .combatStep: return SessionLine(.actionCombatStep)
        case .combatDecide(let option): return SessionLine(.actionCombatDecide, ["option": optionValue(option)])
        case .finishCombat: return SessionLine(.actionFinishCombat)
        case .equipGear: return SessionLine(.actionEquipGear)
        case .discardGear: return SessionLine(.actionDiscardGear)
        case .takeDie(let index): return SessionLine(.actionTakeDie, ["number": .int(index + 1)])
        case .skipDie: return SessionLine(.actionSkipDie)
        case .buyDie(let index): return SessionLine(.actionBuyDie, ["number": .int(index + 1)])
        case .buyGear(let index): return SessionLine(.actionBuyGear, ["number": .int(index + 1)])
        case .buyPotion: return SessionLine(.actionBuyPotion)
        case .buyEngraving(let die, let face): return SessionLine(.actionBuyEngraving, ["die": .die(die), "face": .int(face + 1)])
        case .rerollShop: return SessionLine(.actionRerollShop)
        case .leaveShop: return SessionLine(.actionLeaveShop)
        case .resolveEvent(let choice):
            switch choice {
            case .option(let index): return SessionLine(.actionEventOption, ["number": .int(index + 1)])
            case .upgradeGear(let slot): return SessionLine(.actionEventUpgradeGear, ["slot": slotValue(slot)])
            case .reshape(let die, let a, let b):
                return SessionLine(.actionEventReshape, ["die": .die(die), "faceA": .int(a + 1), "faceB": .int(b + 1)])
            case .engrave(let die, let face): return SessionLine(.actionEventEngrave, ["die": .die(die), "face": .int(face + 1)])
            case .skipEngraving(let die): return SessionLine(.actionEventSkipEngraving, ["die": .die(die)])
            }
        case .twentyOne(let move):
            switch move {
            case .bet(let gold): return SessionLine(.actionTwentyOneBet, ["gold": .int(gold)])
            case .leave: return SessionLine(.actionTwentyOneLeave)
            case .draw: return SessionLine(.actionTwentyOneDraw)
            case .stand: return SessionLine(.actionTwentyOneStand)
            case .takeGold: return SessionLine(.actionTwentyOneTakeGold)
            case .takeGear: return SessionLine(.actionTwentyOneTakeGear)
            }
        }
    }

    public static func line(for event: RunEvent) -> SessionLine {
        switch event {
        case .boardGenerated: return SessionLine(.eventBoardGenerated)
        case .movementRolled(let total): return SessionLine(.eventMovementRolled, ["total": .int(total)])
        case .movement(let m): return line(for: m)
        case .newFloor(let floor, _): return SessionLine(.eventNewFloor, ["floor": .int(floor)])
        case .gatePassed(_, let potions, let healed):
            return SessionLine(.eventGatePassed, ["potions": .int(potions), "healed": .int(healed)])
        case .gateGold(let gold): return SessionLine(.eventGateGold, ["gold": .int(gold)])
        case .tileReached(let index, let tile): return SessionLine(.eventTileReached, ["tile": .int(index), "name": .content(tile)])
        case .choiceOffered(let choice): return SessionLine(.eventChoiceOffered, ["count": .int(choice.options.count)])
        case .blessingChosen(let id): return SessionLine(.eventBlessingChosen, ["name": .content(id)])
        case .choiceSkipped: return SessionLine(.eventChoiceSkipped)
        case .dieEngraved(let die, let face): return SessionLine(.eventDieEngraved, ["die": .die(die), "face": .int(face + 1)])
        case .dieRearranged(let die, let a, let b):
            return SessionLine(.eventDieRearranged, ["die": .die(die), "faceA": .int(a + 1), "faceB": .int(b + 1)])
        case .dieMelted(_, let gold): return SessionLine(.eventDieMelted, ["gold": .int(gold)])
        case .combatStarted(let enemy): return SessionLine(.eventCombatStarted, ["enemy": .content(enemy)])
        case .combat(let e): return line(for: e)
        case .combatFinished(let outcome): return SessionLine(.eventCombatFinished, ["outcome": outcomeValue(outcome)])
        case .combatGold(let gold): return SessionLine(.eventCombatGold, ["gold": .int(gold)])
        case .rewardOffered: return SessionLine(.eventRewardOffered)
        case .gearEquipped(let slot, let gear, _):
            return SessionLine(.eventGearEquipped, ["name": .content(gear.defID), "slot": .key(slotKey(slot))])
        case .gearDiscarded(let id): return SessionLine(.eventGearDiscarded, ["name": .content(id)])
        case .dieTaken(let id, _): return SessionLine(.eventDieTaken, ["name": .content(id)])
        case .dieSkipped: return SessionLine(.eventDieSkipped)
        case .shopOpened: return SessionLine(.eventShopOpened)
        case .diePurchased(let id, _, let price): return SessionLine(.eventDiePurchased, ["name": .content(id), "price": .int(price)])
        case .gearPurchased(_, let gear, _, let price):
            return SessionLine(.eventGearPurchased, ["name": .content(gear.defID), "price": .int(price)])
        case .potionPurchased(let price): return SessionLine(.eventPotionPurchased, ["price": .int(price)])
        case .engravingPurchased(let die, let face, let price):
            return SessionLine(.eventEngravingPurchased, ["die": .die(die), "face": .int(face + 1), "price": .int(price)])
        case .shopRerolled(let price, _): return SessionLine(.eventShopRerolled, ["price": .int(price)])
        case .shopLeft: return SessionLine(.eventShopLeft)
        case .eventStarted(let pending): return SessionLine(.eventEventStarted, ["name": .content(pending.event)])
        case .eventChosen(let id, _): return SessionLine(.eventEventChosen, ["name": .content(id)])
        case .curseApplied(let modifier, let floors):
            return SessionLine(.eventCurseApplied, ["name": .content(modifier), "floors": .int(floors)])
        case .cursesCountedDown(let remaining): return SessionLine(.eventCursesCountedDown, ["count": .int(remaining.count)])
        case .thiefRepaid(let stolen, let bonus): return SessionLine(.eventThiefRepaid, ["gold": .int(stolen), "bonus": .int(bonus)])
        case .shadowPlaced(let tile): return SessionLine(.eventShadowPlaced, ["tile": .int(tile)])
        case .shadowBanished(let tile, let shards): return SessionLine(.eventShadowBanished, ["tile": .int(tile), "shards": .int(shards)])
        case .duelWon(let streak, let embers): return SessionLine(.eventDuelWon, ["streak": .int(streak), "embers": .int(embers)])
        case .duelLost: return SessionLine(.eventDuelLost)
        case .beaconsBuilt(let roll, let placed):
            return SessionLine(.eventBeaconsBuilt, ["roll": .ints(roll), "count": .int(placed.count)])
        case .beaconGold(let tile, let gold): return SessionLine(.eventBeaconGold, ["tile": .int(tile), "gold": .int(gold)])
        case .fortuneWheel(let face, let outcome):
            switch outcome {
            case .gold(let gold): return SessionLine(.eventFortuneGold, ["face": .int(face), "gold": .int(gold)])
            case .potionCharges(let n): return SessionLine(.eventFortunePotionCharges, ["face": .int(face), "count": .int(n)])
            case .gear(let rarity): return SessionLine(.eventFortuneGear, ["face": .int(face), "rarity": .key(rarityKey(rarity))])
            case .die: return SessionLine(.eventFortuneDie, ["face": .int(face)])
            case .blessings(let n): return SessionLine(.eventFortuneBlessings, ["face": .int(face), "count": .int(n)])
            }
        case .twentyOneStarted: return SessionLine(.eventTwentyOneStarted)
        case .twentyOneBet(let gold): return SessionLine(.eventTwentyOneBet, ["gold": .int(gold)])
        case .twentyOneLeft: return SessionLine(.eventTwentyOneLeft)
        case .twentyOneDrawn(let draw, let total):
            return SessionLine(.eventTwentyOneDrawn, ["die": .die(draw.die), "value": .int(draw.value), "total": .int(total)])
        case .twentyOneSettled(let player, let ghost, let outcome, let payout):
            return SessionLine(.eventTwentyOneSettled, ["player": .int(player), "ghost": .int(ghost.reduce(0, +)),
                                                        "outcome": .key(twentyOneKey(outcome)), "payout": .int(payout)])
        case .twentyOneConsolation(let gold): return SessionLine(.eventTwentyOneConsolation, ["gold": .int(gold)])
        case .runEffect(let log):
            return SessionLine(.eventRunEffect, ["effect": .text(log.effect), "name": .content(ContentID(log.source))])
        case .finalGatePassed(let potions, let healed):
            return SessionLine(.eventFinalGatePassed, ["potions": .int(potions), "healed": .int(healed)])
        case .runEnded(let ending):
            return SessionLine(.eventRunEnded, ["outcome": runOutcomeValue(ending.outcome), "embers": .int(ending.settlement.embers),
                                                "shards": .int(ending.settlement.shards), "score": .int(ending.score)])
        }
    }

    public static func line(for movement: MovementEvent) -> SessionLine {
        switch movement {
        case .passed(let index): return SessionLine(.movementPassed, ["tile": .int(index)])
        case .completedFloor(let floor): return SessionLine(.movementCompletedFloor, ["floor": .int(floor)])
        case .landed(let index): return SessionLine(.movementLanded, ["tile": .int(index)])
        case .stoppedAtFinalGate(let dropped): return SessionLine(.movementStoppedAtFinalGate, ["steps": .int(dropped)])
        }
    }

    public static func line(for event: CombatEvent) -> SessionLine {
        switch event {
        case .roundStarted(let round): return SessionLine(.combatRoundStarted, ["round": .int(round)])
        case .heal(let side, _, let amount, _, let hpLeft):
            return SessionLine(.combatHeal, ["side": .key(sideKey(side)), "amount": .int(amount), "hp": .int(hpLeft)])
        case .statusTick(let tick):
            return SessionLine(.combatStatusTick, ["side": .key(sideKey(tick.side)), "status": .text(tick.status),
                                                   "damage": .int(tick.damage), "hp": .int(tick.hpLeft)])
        case .diceRolled(let side, let values, let rite):
            if let rite {
                return SessionLine(.combatDiceRolledRite, ["side": .key(sideKey(side)), "values": .ints(values), "rite": .content(rite)])
            }
            return SessionLine(.combatDiceRolled, ["side": .key(sideKey(side)), "values": .ints(values)])
        case .initiative(let first, _, _): return SessionLine(.combatInitiative, ["side": .key(sideKey(first))])
        case .strike(let trace):
            let side = SessionValue.key(sideKey(trace.attacker))
            guard trace.hit else { return SessionLine(.combatStrikeMissed, ["side": side]) }
            return SessionLine(trace.crit ? .combatStrikeCrit : .combatStrikeHit,
                               ["side": side, "damage": .int(trace.hpDamage), "hp": .int(trace.defenderHPLeft)])
        case .effect(let log): return SessionLine(.combatEffect, ["effect": .text(log.effect), "source": .text(log.source)])
        case .suppressed(let trigger): return SessionLine(.combatSuppressed, ["trigger": .text(trigger)])
        case .shieldExpired(let side, let amount):
            return SessionLine(.combatShieldExpired, ["side": .key(sideKey(side)), "amount": .int(amount)])
        case .bossPhase(_, let to, _, _): return SessionLine(.combatBossPhase, ["phase": .int(to)])
        case .roundEnded(let round): return SessionLine(.combatRoundEnded, ["round": .int(round)])
        case .decision(let point): return SessionLine(.combatDecision, ["kind": .key(decisionKey(point.kind))])
        case .decided(_, let option): return SessionLine(.combatDecided, ["option": optionValue(option)])
        case .potion(let healed, let left): return SessionLine(.combatPotion, ["healed": .int(healed), "charges": .int(left)])
        case .combatEnded(let outcome): return SessionLine(.combatEnded, ["outcome": outcomeValue(outcome)])
        case .enemyAdvanced(let from, _, let to, let hp, _):
            return SessionLine(.combatEnemyAdvanced, ["from": .content(from), "to": .content(to), "hp": .int(hp)])
        }
    }

    // MARK: Values

    static func sideKey(_ side: RollSide) -> TextKey {
        switch side { case .hero: return .sideHero; case .enemy: return .sideEnemy; case .system: return .sideSystem }
    }

    static func outcomeValue(_ outcome: CombatOutcome) -> SessionValue {
        switch outcome {
        case .victory: return .key(.outcomeVictory)
        case .defeat: return .key(.outcomeDefeat)
        case .fled: return .key(.outcomeFled)
        }
    }

    static func runOutcomeValue(_ outcome: RunOutcome) -> SessionValue {
        switch outcome {
        case .victory: return .key(.outcomeVictory)
        case .defeat: return .key(.outcomeDefeat)
        case .abandoned: return .key(.outcomeAbandoned)
        }
    }

    static func twentyOneKey(_ outcome: TwentyOneOutcome) -> TextKey {
        switch outcome {
        case .bust: return .twentyOneBust
        case .lost: return .twentyOneLost
        case .tie: return .twentyOneTie
        case .won: return .twentyOneWon
        case .wonExact: return .twentyOneWonExact
        }
    }

    static func slotKey(_ slot: GearSlot) -> TextKey {
        switch slot {
        case .weapon: return .slotWeapon
        case .shield: return .slotShield
        case .gloves: return .slotGloves
        case .boots: return .slotBoots
        }
    }

    static func slotValue(_ raw: String) -> SessionValue { GearSlot(rawValue: raw).map { .key(slotKey($0)) } ?? .text(raw) }

    static func rarityKey(_ rarity: Rarity) -> TextKey {
        switch rarity {
        case .common: return .rarityCommon
        case .uncommon: return .rarityUncommon
        case .rare: return .rarityRare
        case .legendary: return .rarityLegendary
        case .mythic: return .rarityMythic
        }
    }

    static func decisionKey(_ kind: DecisionKind) -> TextKey {
        switch kind { case .potion: return .decisionPotion; case .afterRoll: return .decisionAfterRoll }
    }

    /// The options of a decision point are strings in the engine; the known ones have an app text.
    static func optionValue(_ option: String) -> SessionValue {
        switch option {
        case "drink": return .key(.optionDrink)
        case "skip": return .key(.optionSkip)
        default: return .text(option)
        }
    }
}
