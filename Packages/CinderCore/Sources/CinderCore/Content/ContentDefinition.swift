// Declarative content schema (CONTENT_CATALOG §0.1, TECH §4.2).
//
// Every record shares the common fields below. Kind-specific data lives under a key named after the kind
// (`"die": {...}`, `"enemy": {...}`). Kinds whose systems are built in later phases keep their data untyped until
// that phase (`KindData.untyped`), so adding content never requires changing these foundations.

/// A localisation key written as `"loc:<key>"` in content.
public struct LocKey: Hashable, Sendable, CustomStringConvertible {
    public let key: String
    public init(_ key: String) { self.key = key }
    public init?(reference: String) {
        guard reference.hasPrefix("loc:"), reference.count > 4 else { return nil }
        key = String(reference.dropFirst(4))
    }
    public var description: String { "loc:" + key }
}

/// One effect line: trigger × condition × effect (TECH §6).
public struct EffectSpec: Sendable, Equatable {
    public var trigger: String
    public var triggerParam: JSONValue?
    public var condition: JSONValue?
    public var effect: JSONValue
    public var budget: Budget?
    public var stacking: String?
    public var fallback: JSONValue?
    public var requires: Set<RulesetFlag>
    /// Whose trigger the line listens to (F4-21); `self` by default.
    public var subject: EffectSubject = .owner

    public struct Budget: Sendable, Equatable {
        public var scope: String
        public var max: Int
    }

    /// The single key of the effect object, e.g. `comboMultAdd`.
    public var effectName: String? { effect.objectValue.flatMap { $0.count == 1 ? $0.keys.first : nil } }
}

public enum UnlockType: String, Codable, Sendable, CaseIterable {
    /// Available from the start.
    case `default`
    /// Win the referenced stage.
    case winStage
    /// Earn the referenced achievement (`ach.*`; "milestone" in older documents, D27).
    case achievement
    /// Reach an ascension level (`value`).
    case ascension
    /// Bought or forged in the archive (meta progression).
    case meta
}

public struct UnlockRule: Sendable, Equatable {
    public var type: UnlockType
    public var ref: ContentID?
    public var value: Int?
}

// MARK: Kind payloads

public enum DieContexts: String, Codable, Sendable, CaseIterable {
    case path, combat, both
    public var allowsCombat: Bool { self != .path }
    public var allowsPath: Bool { self != .combat }
}

public struct FaceSpec: Codable, Sendable, Equatable {
    public var value: Int
    /// A special face (`face.*`); nil or `face.plain` means value only.
    public var special: ContentID?
}

/// Role, advantage and drawback of a die (D22), as loc keys.
public struct DieIdentity: Codable, Sendable, Equatable {
    public var role: String
    public var advantage: String
    public var drawback: String
}

public struct DieData: Codable, Sendable, Equatable {
    public var faces: [FaceSpec]
    public var contexts: DieContexts
    public var rerollable: Bool
    public var slotCost: Int
    /// Required for hero dice; enemy and system dice (`die.enemy.*`, `die.system.*`) have none.
    public var identity: DieIdentity?
    /// Named per-instance counters (Zielensteen, Assteen), stored in `DieInstance.counters`.
    public var counters: [String: CounterSpec]?
    /// Faces used in the path context instead of `faces` (Bloedsteen: 1–6 on the board, 3–8 in combat).
    public var pathFaces: [FaceSpec]?
    /// `false` blocks engraving (Assteen). Default true.
    public var engravable: Bool?
    /// Special pipeline behaviour (closed set, `DieRule`).
    public var rule: DieRule?

    public var isEngravable: Bool { engravable ?? true }

    /// The faces rolled in a context: `pathFaces` on the board when present, `faces` otherwise.
    public func faces(for context: DieContexts) -> [FaceSpec] {
        context == .path ? (pathFaces ?? faces) : faces
    }

    static let keys: Set<String> = ["faces", "contexts", "rerollable", "slotCost", "identity", "counters", "pathFaces",
                                    "engravable", "rule"]
}

public struct EnemyStats: Codable, Sendable, Equatable {
    public var hp: Int
    public var atk: Int
    public var def: Int
    public var evasion: Double
    public var speed: Double
}

public struct EnemyData: Codable, Sendable, Equatable {
    /// Base values at floor 1 (scaling: BALANCING §7.1, in BalanceConfig).
    public var stats: EnemyStats
    public var dice: [ContentID]
    public var traits: [ContentID]
    /// Stages whose pool this enemy joins. Lets an expansion enemy join a core stage without the core stage
    /// referencing expansion content (pack reference direction, TECH §4.1).
    public var stages: [ContentID]

    static let keys: Set<String> = ["stats", "dice", "traits", "stages"]
}

public struct StageData: Codable, Sendable, Equatable {
    public var order: Int
    public var boss: ContentID
    public var floors: Int?

    static let keys: Set<String> = ["order", "boss", "floors"]
}

public struct FaceData: Codable, Sendable, Equatable {
    public var symbol: String
    /// Whether the special face does something in the path (movement) context.
    public var pathEffect: Bool
    /// What the face is (CATALOG §5.1); the pipeline acts on the role, e.g. `wild` in step 6.
    public var role: FaceRole

    static let keys: Set<String> = ["symbol", "pathEffect", "role"]
}

public enum KindData: Sendable, Equatable {
    case die(DieData)
    case enemy(EnemyData)
    case stage(StageData)
    case face(FaceData)
    /// `combo.*` and `rite.*` share one schema (D11: one detector, two contexts).
    case combo(ComboData)
    /// Fase 4 (F4-43..F4-45).
    case boss(BossData)
    case gearBase(GearBaseData)
    case gear(GearData)
    case pet(PetData)
    /// Fase 5 step 5.6-4 (F5-78 E1, F5-92).
    case event(EventData)
    /// Kind data whose schema is defined in a later phase (or absent for stubs).
    case untyped(JSONValue?)

    /// Kinds with a typed schema in this version.
    public static let typedKinds: Set<ContentKind> = [.die, .enemy, .stage, .face, .combo, .rite, .boss, .gearBase, .gear, .pet,
                                                           .event]
}

// MARK: Definition

public struct ContentDefinition: Sendable, Equatable {
    public var id: ContentID
    public var kind: ContentKind
    public var pack: PackID
    public var status: ContentStatus
    public var origin: Origin?
    public var name: LocKey?
    public var description: LocKey?
    public var flavor: LocKey?
    public var rarity: Rarity?
    public var tags: [String]
    public var resonance: [String]
    public var requires: Set<RulesetFlag>
    public var effects: [EffectSpec]
    public var balance: [String: JSONValue]
    public var unlock: UnlockRule?
    public var data: KindData
    /// Raw catalog columns of a stub, kept for the conversion in later phases. Never read by the engine.
    public var design: JSONValue?
    /// The record exactly as loaded (canonical form is used for the content hash).
    public var raw: JSONValue
    /// Pack-relative file the record came from, for diagnostics.
    public var file: String

    public var isReady: Bool { status == .ready }

    public var dieData: DieData? { if case .die(let d) = data { return d }; return nil }
    public var enemyData: EnemyData? { if case .enemy(let d) = data { return d }; return nil }
    public var stageData: StageData? { if case .stage(let d) = data { return d }; return nil }
    public var faceData: FaceData? { if case .face(let d) = data { return d }; return nil }
    public var comboData: ComboData? { if case .combo(let d) = data { return d }; return nil }
    public var bossData: BossData? { if case .boss(let d) = data { return d }; return nil }
    public var gearBaseData: GearBaseData? { if case .gearBase(let d) = data { return d }; return nil }
    public var gearData: GearData? { if case .gear(let d) = data { return d }; return nil }
    public var petData: PetData? { if case .pet(let d) = data { return d }; return nil }
    public var eventData: EventData? { if case .event(let d) = data { return d }; return nil }

    /// Every effect line of the record with its location: `effects`, boss phase effects and a pet ability.
    public var allEffects: [(path: String, spec: EffectSpec)] {
        var out = effects.enumerated().map { ("effects[\($0)]", $1) }
        if let boss = bossData {
            for (p, phase) in boss.phases.enumerated() {
                out += phase.effects.enumerated().map { ("boss.phases[\(p)].effects[\($0)]", $1) }
            }
        }
        if let pet = petData { out.append(("pet.ability", pet.ability)) }
        return out
    }

    /// Hero dice need an identity and a price; enemy and system dice do not (D25).
    public var isHeroDie: Bool {
        kind == .die && !id.rawValue.hasPrefix("die.enemy.") && !id.rawValue.hasPrefix("die.system.")
    }

    /// Top-level keys a record may have; anything else is a schema error (catches typos).
    static let commonKeys: Set<String> = ["id", "pack", "status", "origin", "name", "description", "flavor", "rarity",
                                          "tags", "resonance", "requires", "effects", "balance", "unlock", "design"]
}
