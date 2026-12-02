// Ruleset: the per-run rule choices (TECH §3.1). Numbers live in BalanceConfig; the Ruleset only says which rules
// apply. It is frozen into RunState at the start of a run, so a save always carries its own rules.

public struct Ruleset: Codable, Equatable, Sendable {
    public var profile: RulesetProfile
    public var flags: Set<RulesetFlag>
    public var lab: Set<LabFeature>
    /// Asniveau 0–10 (EXP, `ascension` flag).
    public var ascension: Int
    /// Zuivere Run: training off (GAME_DESIGN §11).
    public var pureRun: Bool
    /// Daily seed run (D34, `longTerm` flag).
    public var daily: Bool

    public init(profile: RulesetProfile, flags: Set<RulesetFlag>? = nil, lab: Set<LabFeature> = [],
                ascension: Int = 0, pureRun: Bool = false, daily: Bool = false) {
        self.profile = profile
        self.flags = flags ?? profile.defaultFlags
        self.lab = lab
        self.ascension = ascension
        self.pureRun = pureRun
        self.daily = daily
    }

    public static let core = Ruleset(profile: .core)
    public static let expanded = Ruleset(profile: .expanded)
    public static func lab(_ features: Set<LabFeature>) -> Ruleset { Ruleset(profile: .lab, lab: features) }

    public func has(_ flag: RulesetFlag) -> Bool { flags.contains(flag) }

    public enum ValidationError: Error, Equatable, CustomStringConvertible {
        case flagsInCoreProfile([RulesetFlag])
        case missingDependency(RulesetFlag, needs: RulesetFlag)
        case labFeatureOutsideLab([LabFeature])
        case ascensionOutOfRange(Int)
        case ascensionWithoutFlag
        case dailyWithoutFlag
        case dailyMustBePure

        public var description: String {
            switch self {
            case .flagsInCoreProfile(let f): return "the core profile has no EXPANSION flags (got \(f.map(\.rawValue)))"
            case .missingDependency(let f, let d): return "flag \(f.rawValue) needs \(d.rawValue)"
            case .labFeatureOutsideLab(let l): return "lab features \(l.map(\.rawValue)) are only allowed in the lab profile"
            case .ascensionOutOfRange(let n): return "ascension \(n) is outside 0–10"
            case .ascensionWithoutFlag: return "ascension > 0 needs the ascension flag"
            case .dailyWithoutFlag: return "a daily run needs the longTerm flag"
            case .dailyMustBePure: return "a daily run is always a Zuivere Run (D34)"
            }
        }
    }

    /// All rule violations (empty = valid). UT-CFG-03.
    public func validate() -> [ValidationError] {
        var out: [ValidationError] = []
        if profile == .core && !flags.isEmpty { out.append(.flagsInCoreProfile(flags.sorted())) }
        for flag in flags.sorted() {
            for dep in flag.dependencies.sorted() where !flags.contains(dep) { out.append(.missingDependency(flag, needs: dep)) }
        }
        if profile != .lab && !lab.isEmpty { out.append(.labFeatureOutsideLab(lab.sorted())) }
        if !(0...10).contains(ascension) { out.append(.ascensionOutOfRange(ascension)) }
        if ascension > 0 && !flags.contains(.ascension) { out.append(.ascensionWithoutFlag) }
        if daily && !flags.contains(.longTerm) { out.append(.dailyWithoutFlag) }
        if daily && !pureRun { out.append(.dailyMustBePure) }
        return out
    }
}
