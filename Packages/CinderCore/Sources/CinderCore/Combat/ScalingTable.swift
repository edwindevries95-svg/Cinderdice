import Foundation

// ScalingTable (Fase 4 step 6, BALANCING §7.1/§7.4, R-3, UT-CFG-04). Enemy scaling without libm: whole powers by
// repeated multiplication in a fixed order, a fractional exponent (`stageFactor^0,8`) once per Stage as a rational
// power p/q (the q-th root by bisection), kept in thousandths. Only +, −, ×, ÷ and comparisons on Double, which IEEE 754
// rounds the same on every platform.

public struct ScalingTable: Equatable, Sendable {
    public let scaling: BalanceConfig.Scaling
    public let floorsPerStage: Int
    /// `stageFactor[s]` in thousandths.
    public let stageFactorMilli: [Int]
    /// `stageFactor[s]^enemyATKStageExponent` in thousandths (R-3: the golden table of UT-CFG-04).
    public let stageATKFactorMilli: [Int]

    public enum Error: Swift.Error, Equatable { case unknownStage(Int), invalidFloor(Int) }

    public init(_ balance: BalanceConfig) {
        scaling = balance.scaling
        floorsPerStage = balance.structure.floorsPerStage
        stageFactorMilli = scaling.stageFactor.map(Milli.from)
        let exponent = scaling.enemyATKStageExponent
        stageATKFactorMilli = scaling.stageFactor.map { Milli.from(Numerics.rationalPower($0, exponent)) }
    }

    // MARK: Factors

    func stageIndex(_ stage: Int) throws -> Int {
        guard stage >= 1, stage <= stageFactorMilli.count else { throw Error.unknownStage(stage) }
        return stage - 1
    }

    public func stageFactor(_ stage: Int) throws -> Double { Milli.toDouble(stageFactorMilli[try stageIndex(stage)]) }
    public func stageATKFactor(_ stage: Int) throws -> Double { Milli.toDouble(stageATKFactorMilli[try stageIndex(stage)]) }

    /// 1 + perFloor × (f − 1).
    func floorFactor(_ perFloor: Double, _ floor: Int) throws -> Double {
        guard floor >= 1 else { throw Error.invalidFloor(floor) }
        return 1 + perFloor * Double(floor - 1)
    }

    public func hpFactor(floor: Int, stage: Int) throws -> Double {
        try floorFactor(scaling.enemyHPPerFloor, floor) * stageFactor(stage)
    }

    public func atkFactor(floor: Int, stage: Int) throws -> Double {
        try floorFactor(scaling.enemyATKPerFloor, floor) * stageATKFactor(stage)
    }

    /// Def + ⌊(f − 1)/step⌋ + (s − 1) × perStage.
    public func def(_ base: Int, floor: Int, stage: Int) throws -> Int {
        _ = try stageIndex(stage)
        guard floor >= 1 else { throw Error.invalidFloor(floor) }
        return base + (floor - 1) / scaling.enemyDefFloorStep + (stage - 1) * scaling.enemyDefPerStage
    }

    /// Regen and Schroei of traits: × (1 + traitPerFloor × (f − 1)) (BALANCING §7.1, F4-14).
    public func traitFactor(floor: Int) throws -> Double { try floorFactor(scaling.traitPerFloor, floor) }

    /// The boss floor (D21): the last floor of a Stage, so (1 + perFloor × (floorsPerStage − 1)).
    public func bossFloor() -> Int { floorsPerStage }
}
