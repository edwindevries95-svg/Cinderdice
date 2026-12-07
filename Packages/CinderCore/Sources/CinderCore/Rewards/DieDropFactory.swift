import Foundation

// DieDropFactory (Fase 5 step 5.4-3; BALANCING §8.1, F5-42, F5-47, F5-50): the options of a die drop of a normal
// fight ("kies 1 uit 2"), as ContentIDs in draw order. Every draw comes from one stream, `rewards` by default (`shop`
// for the shop, step 5.5-2, F5-62). The RewardGenerator (5.4-4) calls `options` only after a die drop (F5-38).
//
// Per option: one rarity draw (`drawRarity`); legendary becomes rare. The pool of that rarity, without the stones
// already offered, is searched first; when it is empty the next lower rarity, and so on; when all lower ones are empty
// the next higher rarity above the drawn one, and so on (F5-50). Searching draws nothing. A stone found is drawn
// uniformly from its rarity in ContentID order, also when it is the only candidate (F5-47). When no rarity has a stone
// left, the option lapses without any further draw.

struct DieDropFactory {
    let database: ContentDatabase
    let balance: BalanceConfig

    /// "Kies 1 uit 2" (GAME_DESIGN §5.6, F5-42 c): at most two different options.
    static let optionCount = 2 // lint: allow the "1 uit 2" of a normal fight (F5-42); no BalanceConfig key (F5-49)

    /// A stone of the pool with its rarity.
    struct Candidate: Equatable, Sendable {
        let id: ContentID
        let rarity: Rarity
    }

    /// Ruleset systems whose effects are not built yet (F5-56, issue #31): a stone that requires one of them never
    /// drops, also when the ruleset has the flag. `elements` (Sintel, Vorst, Storm: burn, frozen, chain) is built in
    /// Fase 8; until then those stones would stop a fight with `notYet`. Empty this set when Fase 8 builds them.
    static let systemsNotBuilt: Set<RulesetFlag> = [.elements]

    /// The drop pool (F5-42 a, d, F5-56): ready hero dice with `unlock: default` that the ruleset allows and that need
    /// no system that is not built yet, in ContentID order. Enemy and system dice are never hero dice; path dice
    /// (Pelgrimsteen, Windloper) are included.
    func pool(_ ruleset: Ruleset) -> [Candidate] {
        database.ready(.die).compactMap { def in
            guard def.isHeroDie, def.unlock?.type == .default, def.requires.isSubset(of: ruleset.flags),
                  def.requires.isDisjoint(with: Self.systemsNotBuilt), let rarity = def.rarity else { return nil }
            return Candidate(id: def.id, rarity: rarity)
        }
    }

    /// The options of a die drop on `floor` (F5-42, F5-50), every draw from `stream` (F5-62).
    func options(floor: Int, _ run: inout RunState, rarity: Rarity? = nil, stream: RNGStream = .rewards) throws -> [ContentID] {
        try options(floor: floor, pool: pool(run.ruleset), &run, rarity: rarity, stream: stream)
    }

    /// The same with a given pool (in ContentID order), so the search over empty rarities can be tested directly.
    /// `count` options (the two of a drop by default; the shop asks 2 or 3, F5-59); a stone in `exclude` is never
    /// offered, like a stone already offered (the shop excludes its sold stones on a reroll, F5-70). The defaults give
    /// the combat reward unchanged (F5-69). A given `rarity` replaces the rarity draw of every option (the rare stone of
    /// Vergeten Graf, F5-80 E9); the search of F5-50 starts from it as usual. Nil, the default, draws as before (F5-89).
    func options(floor: Int, pool: [Candidate], _ run: inout RunState, count: Int = Self.optionCount,
                 exclude: Set<ContentID> = [], rarity fixed: Rarity? = nil, stream: RNGStream = .rewards) throws -> [ContentID] {
        var offered: [ContentID] = []
        for _ in 0..<count {
            var rarity = try fixed ?? RewardRules.drawRarity(floor: floor, &run, balance: balance, stream: stream)
            if rarity == .legendary { rarity = .rare }   // dice have no legendary rarity (F5-42 b)
            for candidate in Self.searchOrder(from: rarity) {
                let stones = pool.filter { $0.rarity == candidate && !offered.contains($0.id) && !exclude.contains($0.id) }
                guard !stones.isEmpty else { continue }
                offered.append(stones[run.rng.with(stream) { $0.nextInt(upperBound: stones.count) }].id)
                break
            }
        }
        return offered
    }

    /// The rarities in search order from `rarity` (F5-50): itself, then lower down to common, then higher upward.
    /// Example: uncommon → uncommon, common, rare, legendary.
    static func searchOrder(from rarity: Rarity) -> [Rarity] {
        let all = RewardRules.rarityOrder
        guard let index = all.firstIndex(of: rarity) else { return [] }
        return Array(all[...index].reversed()) + Array(all[(index + 1)...])
    }
}
