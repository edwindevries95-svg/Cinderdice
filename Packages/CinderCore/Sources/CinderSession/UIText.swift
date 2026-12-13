import Foundation
import CinderCore

// Screen texts of the app shell (P2-3, F5-109; S-1 B): buttons, titles and messages. They live next to the action and
// event texts, in `Resources/loc/ui/nl.json` and `Resources/loc/ui/en.json`, with their own keys, so the SwiftUI layer
// only looks texts up and never holds Dutch or English strings itself. UT-SES-08 checks both languages.

/// A stable key of a screen text. The raw value is the key in `loc/ui/nl.json` and `loc/ui/en.json`.
public enum UIKey: String, CaseIterable, Sendable {
    case appTitle = "ui.app.title"
    case loading = "ui.loading"
    case loadingFailed = "ui.loadingFailed"
    case cancel = "ui.cancel"
    case language = "ui.language"
    case languageNL = "ui.language.nl"
    case languageEN = "ui.language.en"
    // Start screen
    case startEnter = "ui.start.enter"
    case startContinue = "ui.start.continue"
    case startNewRun = "ui.start.newRun"
    case startNoRun = "ui.start.noRun"
    case startRunInfo = "ui.start.runInfo"
    case replaceTitle = "ui.replace.title"
    case replaceMessage = "ui.replace.message"
    case replaceConfirm = "ui.replace.confirm"
    // Run screen (the log and the combat until P2-5)
    case runStatus = "ui.run.status"
    case runActions = "ui.run.actions"
    case runNoActions = "ui.run.noActions"
    case runLog = "ui.run.log"
    case runSpeed = "ui.run.speed"
    case runSpeedInstant = "ui.run.speed.instant"
    case runSkip = "ui.run.skip"
    case runRetrySave = "ui.run.retrySave"
    case runBackToCamp = "ui.run.backToCamp"
    case runAbandon = "ui.run.abandon"
    case runAbandonConfirm = "ui.run.abandonConfirm"
    case runAbandonCancel = "ui.run.abandonCancel"
    // Step 5.9: the run overview of an ended run
    case summaryFloors = "ui.summary.floors"
    case summaryKills = "ui.summary.kills"
    case summaryGold = "ui.summary.gold"
    case summaryStrike = "ui.summary.strike"
    case summaryEmbers = "ui.summary.embers"
    case summaryScore = "ui.summary.score"
    case settings = "ui.settings"
    case campTitle = "ui.camp.title"
    case campComingSoon = "ui.camp.comingSoon"
    case campTabletop = "ui.camp.tabletop"
    case campTraining = "ui.camp.training"
    case campForge = "ui.camp.forge"
    case campAppraiser = "ui.camp.appraiser"
    case campCompanions = "ui.camp.companions"
    case campCodex = "ui.camp.codex"
    // Board screen (P2-4, F5-114)
    case hudHP = "ui.hud.hp"
    case hudGold = "ui.hud.gold"
    case hudPotions = "ui.hud.potions"
    case hudEngravingTokens = "ui.hud.engravingTokens"
    case hudFloor = "ui.hud.floor"
    case hudRow = "ui.hud.row"
    case hudHPHelp = "ui.hud.hp.help"
    case hudGoldHelp = "ui.hud.gold.help"
    case hudPotionsHelp = "ui.hud.potions.help"
    case hudEngravingTokensHelp = "ui.hud.engravingTokens.help"
    case hudRowHelp = "ui.hud.row.help"
    case hudFloorHelp = "ui.hud.floor.help"
    case combatToBoard = "ui.combat.toBoard"
    // The wings beside the table (F5-122)
    case wingHero = "ui.wing.hero"
    case wingShards = "ui.wing.shards"
    case wingShardsHelp = "ui.wing.shards.help"
    case wingEmbers = "ui.wing.embers"
    case wingEmbersHelp = "ui.wing.embers.help"
    case wingGoals = "ui.wing.goals"
    case wingBoss = "ui.wing.boss"
    case wingToGate = "ui.wing.toGate"
    case wingShadows = "ui.wing.shadows"
    case wingShadowsCount = "ui.wing.shadowsCount"
    case wingShadowsFrom = "ui.wing.shadowsFrom"
    case wingStreak = "ui.wing.streak"
    case wingStreakHelp = "ui.wing.streak.help"
    case panelBegin = "ui.panel.begin"
    case panelRoll = "ui.panel.roll"
    case panelPreview = "ui.panel.preview"
    case panelLanding = "ui.panel.landing"
    case panelPassesGate = "ui.panel.passesGate"
    case panelFinalGate = "ui.panel.finalGate"
    case panelBlessing = "ui.panel.blessing"
    case panelCrucible = "ui.panel.crucible"
    case panelReward = "ui.panel.reward"
    case panelShop = "ui.panel.shop"
    case panelEvent = "ui.panel.event"
    case panelTwentyOne = "ui.panel.twentyOne"
    case panelCombat = "ui.panel.combat"
    case panelVictory = "ui.panel.victory"
    case panelDefeat = "ui.panel.defeat"
    case panelWaiting = "ui.panel.waiting"
    case panelPrice = "ui.panel.price"
    case panelSold = "ui.panel.sold"
    case panelGearBetter = "ui.panel.gearBetter"
    case panelGearWorse = "ui.panel.gearWorse"
    case panelGearEqual = "ui.panel.gearEqual"
    case panelPotion = "ui.panel.potion"
    case panelReroll = "ui.panel.reroll"
    case panelDice = "ui.panel.dice"
    case panelEngraving = "ui.panel.engraving"
    case panelNotPossible = "ui.panel.notPossible"
    case twentyOneTotal = "ui.twentyOne.total"
    case twentyOneBet = "ui.twentyOne.bet"
    // Combat arena (P2-5, F5-115)
    case combatRound = "ui.combat.round"
    case combatPhase = "ui.combat.phase"
    case combatMiss = "ui.combat.miss"
    case combatCrit = "ui.combat.crit"
    case combatWhy = "ui.combat.why"
    case combatRite = "ui.combat.rite"
    case combatVictory = "ui.combat.victory"
    case combatDefeat = "ui.combat.defeat"
    /// Step 5.8 (F5-121): the badge of a duel and the outcome of a lost one.
    case combatDuel = "ui.combat.duel"
    case combatDuelLost = "ui.combat.duelLost"
    case combatFled = "ui.combat.fled"
    case traceTitle = "ui.trace.title"
    case traceHit = "ui.trace.hit"
    case traceHitYes = "ui.trace.hitYes"
    case traceHitNo = "ui.trace.hitNo"
    case traceCrit = "ui.trace.crit"
    case traceCritYes = "ui.trace.critYes"
    case traceCritNo = "ui.trace.critNo"
    case traceValue = "ui.trace.value"
    case traceMult = "ui.trace.mult"
    case traceCritFactor = "ui.trace.critFactor"
    case traceFlat = "ui.trace.flat"
    case traceDefense = "ui.trace.defense"
    case traceShield = "ui.trace.shield"
    case traceDamage = "ui.trace.damage"
    // Equipment and stats (F5-118)
    case statMaxHP = "ui.stat.maxHP"
    case statAtk = "ui.stat.atk"
    case statDef = "ui.stat.def"
    case statSpeed = "ui.stat.speed"
    case statCritRate = "ui.stat.critRate"
    case statCritDmg = "ui.stat.critDmg"
    case statEvasion = "ui.stat.evasion"
    case statAccuracy = "ui.stat.accuracy"
    case statLifesteal = "ui.stat.lifesteal"
    case statRegen = "ui.stat.regen"
    case statCounter = "ui.stat.counter"
    case statKillRecovery = "ui.stat.killRecovery"
    case equipmentTitle = "ui.equipment.title"
    case equipmentEmpty = "ui.equipment.empty"
    case equipmentTotal = "ui.equipment.total"
    case slotWeapon = "ui.slot.weapon"
    case slotShield = "ui.slot.shield"
    case slotGloves = "ui.slot.gloves"
    case slotBoots = "ui.slot.boots"
    // Side panel and effects (F5-119)
    case sideEffects = "ui.side.effects"
    case sideTile = "ui.side.tile"
    case sideLog = "ui.side.log"
    case sideToggle = "ui.side.toggle"
    case sideBlessings = "ui.side.blessings"
    case sideCurses = "ui.side.curses"
    case sideStatuses = "ui.side.statuses"
    case sideNoEffects = "ui.side.noEffects"
    case sideNoTile = "ui.side.noTile"
    case sideFloorsLeft = "ui.side.floorsLeft"
    case sideStacks = "ui.side.stacks"
    case statusScorch = "ui.status.scorch"
    case statusCurseSlow = "ui.status.curse_slow"
    // Problems (SessionProblem)
    case problemNoRun = "ui.problem.noRun"
    case problemIllegalAction = "ui.problem.illegalAction"
    case problemContractViolated = "ui.problem.contractViolated"
    case problemSaveRequired = "ui.problem.saveRequired"
    case problemSaveFailed = "ui.problem.saveFailed"
    case problemLoadDamaged = "ui.problem.loadDamaged"
    case problemLoadIncompatible = "ui.problem.loadIncompatible"
    case problemLoadFailed = "ui.problem.loadFailed"
    case problemInvalidRun = "ui.problem.invalidRun"
    case problemRunExists = "ui.problem.runExists"
    case problemNewerSave = "ui.problem.newerSave"
    case problemNewRunFailed = "ui.problem.newRunFailed"
}

/// A screen text with its arguments, filled in by `UITexts.text`.
public struct UILine: Equatable, Sendable {
    public let key: UIKey
    public let args: [String: String]
    public init(_ key: UIKey, _ args: [String: String] = [:]) { self.key = key; self.args = args }
}

/// The screen texts of both languages.
public struct UITexts: Sendable {
    public let tables: [Language: [String: String]]

    public init(tables: [Language: [String: String]]) { self.tables = tables }

    /// Reads `loc/ui/nl.json` and `loc/ui/en.json` from this target's resources.
    public static func bundled() throws -> UITexts {
        var tables: [Language: [String: String]] = [:]
        for language in Language.allCases {
            guard let url = Bundle.module.url(forResource: language.rawValue, withExtension: "json", subdirectory: "loc/ui") else {
                throw SessionTexts.LoadError.missing(language)
            }
            do {
                tables[language] = try JSONDecoder().decode([String: String].self, from: Data(contentsOf: url))
            } catch {
                throw SessionTexts.LoadError.unreadable(language, "\(error)")
            }
        }
        return UITexts(tables: tables)
    }

    public func template(_ key: UIKey, _ language: Language) -> String? { tables[language]?[key.rawValue] }

    /// The text in `language`; a missing text shows its key.
    public func text(_ line: UILine, _ language: Language) -> String {
        var result = template(line.key, language) ?? line.key.rawValue
        for (name, value) in line.args { result = result.replacingOccurrences(of: "{\(name)}", with: value) }
        return result
    }

    public func text(_ key: UIKey, _ language: Language) -> String { text(UILine(key), language) }
}

public enum UIMessages {
    /// The message for a problem of the session. Exhaustive: a new problem does not compile without a message.
    public static func line(for problem: SessionProblem) -> UILine {
        switch problem {
        case .noRun: return UILine(.problemNoRun)
        case .illegalAction: return UILine(.problemIllegalAction)
        case .contractViolated(let reason): return UILine(.problemContractViolated, ["reason": reason])
        case .saveRequired: return UILine(.problemSaveRequired)
        case .saveFailed(let reason): return UILine(.problemSaveFailed, ["reason": reason])
        case .loadFailed(let error):
            switch error {
            // SV-03: the damaged files were moved to corrupt/; there is no run any more.
            case .unreadable: return UILine(.problemLoadDamaged)
            // P-1: the files stay; this version cannot read them.
            case .incompatible: return UILine(.problemLoadIncompatible)
            case .newerSchema: return UILine(.problemNewerSave)
            case .wrongKind, .preservationFailed: return UILine(.problemLoadFailed, ["reason": "\(error)"])
            }
        case .invalidRun(let reason): return UILine(.problemInvalidRun, ["reason": reason])
        case .runExists: return UILine(.problemRunExists)
        case .newerSave: return UILine(.problemNewerSave)
        case .newRunFailed(let reason): return UILine(.problemNewRunFailed, ["reason": reason])
        }
    }

    /// The short status of a run: floor, hit points and gold.
    public static func runInfo(_ run: RunState) -> [String: String] {
        ["floor": "\(run.floor)", "hp": "\(run.hero.hp)", "gold": "\(run.hero.gold)"]
    }
}
