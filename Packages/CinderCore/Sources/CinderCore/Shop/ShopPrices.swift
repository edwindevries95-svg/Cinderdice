// Read-only prices of a shop visit for the UI (P2-4, F5-114). They use the same formula and the same inputs as the
// purchases in `RunManager` (`ShopPricing` with the visit's purchases k, rerolls r and factors); they change nothing,
// draw nothing and are not saved. `nil` means: not offered here (an empty or sold slot, no potion, a sold potion, no
// reroll at the Night Market or nothing left to reroll) or unpayable (F5-67). Whether the hero can buy it is still
// decided by `legalActions()` alone (gold, room for a die, a free potion charge, an engravable face).

extension PendingShop {
    /// The price of die slot `index` in this visit.
    public func dieSlotPrice(_ index: Int) -> Int? {
        guard dice.indices.contains(index), dice[index].die != nil, !dice[index].sold else { return nil }
        return ShopPricing.price(base: dice[index].basePrice, purchases: purchases, factors: factors)
    }

    /// The price of gear slot `index` in this visit.
    public func gearSlotPrice(_ index: Int) -> Int? {
        guard gear.indices.contains(index), !gear[index].sold else { return nil }
        return ShopPricing.price(base: gear[index].basePrice, purchases: purchases, factors: factors)
    }

    /// The price of the potion charge in this visit (only at the Peddler, once per visit).
    public var potionChargePrice: Int? {
        guard potion, !potionSold else { return nil }
        return ShopPricing.price(base: factors.potionPrice, purchases: purchases, factors: factors)
    }

    /// The price of one engraving on a die that already has `existing` engravings (the engraving service, F5-60).
    public func engravingPrice(existingEngravings existing: Int) -> Int? {
        ShopPricing.engravingPrice(existing: existing, purchases: purchases, factors: factors)
    }

    /// The price of the next reroll (the Peddler only, while a die or gear slot is unsold; F5-61, F5-76).
    public var nextRerollPrice: Int? {
        guard kind == .peddler, dice.contains(where: { !$0.sold }) || gear.contains(where: { !$0.sold }) else { return nil }
        return ShopPricing.rerollPrice(rerolls: rerolls, factors: factors)
    }
}
