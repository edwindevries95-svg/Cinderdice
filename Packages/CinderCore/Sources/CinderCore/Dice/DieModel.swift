// The die model of Fase 3 (GAME_DESIGN §5.7, TECH §7.2): a `DieInstance` stores only its deviations from the
// definition; `ResolvedDie` combines both into the faces the RollPipeline rolls.
//
// Rules (PHASE3_PLAN):
// - F3-2: an engraving, a per-face counter and an element inlay belong to the face index and move with it.
// - F3-8: `faceOverrides` replace faces of `die.faces`. A die with `pathFaces` (Bloedsteen) rolls its path faces
//   unchanged by overrides on the board; engravings and counters apply to the index in every context.

/// One face as rolled after the die's permanent modifications (pipeline step 2 input).
public struct EffectiveFace: Equatable, Sendable {
    public var index: Int
    /// Base value of the face (definition or override), before engravings and counters.
    public var base: Int
    public var engraving: Int
    /// Counter bonus on this face (Zielensteen: all faces; Assteen: this face).
    public var counterBonus: Int
    /// `base + engraving + counterBonus`, clamped to `caps.faceValueMin...faceValueMax`.
    public var value: Int
    /// Special face (`face.*`), nil for a plain face. An element inlay replaces it.
    public var special: ContentID?
}

public enum DieModelError: Error, Equatable, CustomStringConvertible {
    case unknownDefinition(ContentID)
    case malformedInstance(DieIID, String)

    public var description: String {
        switch self {
        case .unknownDefinition(let id): return "die \(id) is missing from the content or is not a die"
        case .malformedInstance(let iid, let why): return "die \(iid): \(why)"
        }
    }
}

/// A die instance together with its definition. Read-only; changes go through `Crucible`.
public struct ResolvedDie: Sendable {
    public let instance: DieInstance
    public let definition: ContentDefinition
    public let data: DieData

    public static let faceCount = 6

    public init(_ instance: DieInstance, database: ContentDatabase) throws {
        guard let def = database[instance.defID], let data = def.dieData else { throw DieModelError.unknownDefinition(instance.defID) }
        guard data.faces.count == Self.faceCount, instance.engravings.count == Self.faceCount else {
            throw DieModelError.malformedInstance(instance.iid, "needs six faces and six engraving values")
        }
        for key in instance.faceOverrides.keys where Int(key).map({ !(0..<Self.faceCount).contains($0) }) ?? true {
            throw DieModelError.malformedInstance(instance.iid, "face override '\(key)' is not a face index 0–5")
        }
        self.instance = instance; self.definition = def; self.data = data
    }

    /// The face spec at an index before engravings: override → definition (F3-8 for path faces).
    public func baseFace(_ index: Int, context: DieContexts = .combat) -> FaceSpec {
        if context == .path, let path = data.pathFaces { return path[index] }
        return instance.faceOverrides[String(index)] ?? data.faces[index]
    }

    /// Counter bonus on one face: every `allFaces` counter plus this face's `perFace` counters.
    public func counterBonus(_ index: Int) -> Int {
        var bonus = 0
        for (name, spec) in data.counters ?? [:] {
            switch spec.scope {
            case .allFaces: bonus += instance.counters[name] ?? 0
            case .perFace: bonus += instance.counters[Self.perFaceKey(name, index)] ?? 0
            case .none: break
            }
        }
        return bonus
    }

    /// Unclamped value of a face (for cap checks before a change).
    public func rawValue(_ index: Int, context: DieContexts = .combat) -> Int {
        baseFace(index, context: context).value + instance.engravings[index] + counterBonus(index)
    }

    public func face(_ index: Int, context: DieContexts = .combat, caps: BalanceConfig.Caps) -> EffectiveFace {
        let base = baseFace(index, context: context)
        var special = base.special == "face.plain" ? nil : base.special
        if let inlay = instance.element, inlay.face == index { special = ContentID(inlay.element) }
        let value = min(caps.faceValueMax, max(caps.faceValueMin, rawValue(index, context: context)))
        return EffectiveFace(index: index, base: base.value, engraving: instance.engravings[index],
                             counterBonus: counterBonus(index), value: value, special: special)
    }

    public func faces(context: DieContexts = .combat, caps: BalanceConfig.Caps) -> [EffectiveFace] {
        (0..<Self.faceCount).map { face($0, context: context, caps: caps) }
    }

    /// Natural maximum (GAME_DESIGN §5.3): the highest face after engravings and counters, before modifiers of
    /// pipeline steps 4–5. Rolling it is a natural crit.
    public func naturalMax(context: DieContexts = .combat, caps: BalanceConfig.Caps) -> Int {
        faces(context: context, caps: caps).map(\.value).max() ?? caps.faceValueMin
    }

    public var totalEngravings: Int { instance.engravings.reduce(0, +) }

    /// Faces with a special face (`face.plain` does not count), as rolled in combat.
    public var specialFaceCount: Int {
        (0..<Self.faceCount).filter { i in baseFace(i).special.map { $0 != "face.plain" } ?? false }.count
    }

    /// Special faces of the definition itself (for the chisel limit).
    public var definitionSpecialFaceCount: Int {
        data.faces.filter { f in f.special.map { $0 != "face.plain" } ?? false }.count
    }

    /// The cap of a counter, resolved against the record's balance block and BalanceConfig.
    public func counterMax(_ name: String, balance: BalanceConfig) -> Int? {
        guard let spec = data.counters?[name], let max = spec.max.resolve(record: definition.balance, balance: balance) else { return nil }
        return Int(max)
    }

    /// Sum of a `perFace` counter over all faces.
    public func perFaceTotal(_ name: String) -> Int {
        (0..<Self.faceCount).reduce(0) { $0 + (instance.counters[Self.perFaceKey(name, $1)] ?? 0) }
    }

    public static func perFaceKey(_ name: String, _ index: Int) -> String { "\(name).\(index)" }
}
