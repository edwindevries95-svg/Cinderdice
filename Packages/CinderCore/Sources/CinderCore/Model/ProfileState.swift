import Foundation

/// Meta progression (TECH §7.4). Only `Settlement` (Fase 7) may change it from a run; Fase 2 defines and persists it.
public struct ProfileState: Codable, Equatable, Sendable {
    public static let currentSchemaVersion = 1

    public var schemaVersion: Int
    public var profileID: UUID
    /// Sintels and Relikwiescherven: the only meta currencies (D37).
    public var embers: Int
    public var relicShards: Int
    /// Training level per stat key (`atk`, `maxHP`, …), 0–20.
    public var training: [String: Int]
    public var heirlooms: [HeirloomSlotState]
    /// Owned relics with their stars (☆1–3). Relics only come from the Taxateur (D39).
    public var relics: [String: Int]
    public var relicLoadout: [ContentID]
    public var pets: [String: Int]
    public var unlocks: SortedSet<ContentID>
    public var startOptions: SortedSet<ContentID>
    /// Highest ascension level won per stage.
    public var ascension: [String: Int]
    public var achievements: [String: AchievementProgress]
    public var codex: SortedSet<ContentID>
    public var daily: DailyRecord
    public var statistics: LifetimeStatistics
    /// Set at the start of a run; a run that disappears counts as abandoned, never twice (SV-11, Fase 5).
    public var activeRunID: UUID?

    public struct HeirloomSlotState: Codable, Equatable, Sendable {
        public var slot: Int
        public var defID: ContentID?
        public var engravings: [Int]
    }

    public struct AchievementProgress: Codable, Equatable, Sendable {
        public var progress: Int
        public var unlocked: Bool
    }

    public struct DailyRecord: Codable, Equatable, Sendable {
        /// YYYY-MM-DD of the last counted daily attempt.
        public var lastCountedDate: String?
        public var bestScoreByDate: [String: Int]
    }

    public struct LifetimeStatistics: Codable, Equatable, Sendable {
        public var runsStarted: Int
        public var runsWon: Int
        public var runsLost: Int
        public var runsAbandoned: Int
        public var bossesDefeated: Int
        public var highestStrike: Int
        public static let zero = LifetimeStatistics(runsStarted: 0, runsWon: 0, runsLost: 0, runsAbandoned: 0, bossesDefeated: 0, highestStrike: 0)
    }

    /// A fresh profile. Unlocks of `default` content are derived from the content database, not hard-coded.
    public static func new(profileID: UUID, database: ContentDatabase) -> ProfileState {
        let defaults = database.definitions.values.filter { $0.isReady && $0.unlock?.type == .default }.map(\.id)
        return ProfileState(schemaVersion: currentSchemaVersion, profileID: profileID, embers: 0, relicShards: 0,
                            training: [:], heirlooms: [], relics: [:], relicLoadout: [], pets: [:],
                            unlocks: SortedSet(defaults), startOptions: [], ascension: [:], achievements: [:],
                            codex: [], daily: DailyRecord(lastCountedDate: nil, bestScoreByDate: [:]),
                            statistics: .zero, activeRunID: nil)
    }
}

/// Player settings (GAME_DESIGN §15, screen 13).
public struct Settings: Codable, Equatable, Sendable {
    public static let currentSchemaVersion = 1

    public enum AnimationSpeed: String, Codable, Sendable { case x1, x2, x4, instant }

    public var schemaVersion: Int
    public var language: Language
    public var masterVolume: Double
    public var musicVolume: Double
    public var effectsVolume: Double
    public var animationSpeed: AnimationSpeed
    public var reduceMotion: Bool
    /// Potion decision point; the default comes from BalanceConfig (combat.decisionHPThreshold).
    public var decisionHPThreshold: Double
    /// EXP: stop after the combat roll to offer Asgloed rerolls (GAME_DESIGN §5.4).
    public var emberRerollPrompt: Bool

    public static func defaults(balance: BalanceConfig) -> Settings {
        Settings(schemaVersion: currentSchemaVersion, language: .nl, masterVolume: 0.8, musicVolume: 0.7, effectsVolume: 0.8,
                 animationSpeed: .x1, reduceMotion: false, decisionHPThreshold: balance.combat.decisionHPThreshold,
                 emberRerollPrompt: false)
    }
}
