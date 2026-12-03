// How much a combination is worth, for choosing the best Slagrite and the value of a ★ (F3-6).
//
// Fase 3 has no StrikeResolver yet. The default evaluator is the formula of Tools/combo_odds.py and
// BALANCING §2.2: Σ value × mult over the scoring dice + Σ value over the other dice. Fase 4 supplies an
// evaluator that runs the real strike calculation; the ComboDetector only depends on this protocol.

public protocol RollEvaluator: Sendable {
    /// Expected round damage of the roll if this candidate is the rite. `values` are the combination values
    /// (a Tweeling twice), `scoring` indexes into them.
    func damage(values: [Int], candidate: ComboCandidate) -> Double
}

public struct SumEvaluator: RollEvaluator {
    public init() {}

    public func damage(values: [Int], candidate: ComboCandidate) -> Double {
        let scoring = candidate.scoring.reduce(0) { $0 + values[$1] }
        return Double(values.reduce(0, +)) + Double(scoring) * (candidate.mult - 1)
    }
}
