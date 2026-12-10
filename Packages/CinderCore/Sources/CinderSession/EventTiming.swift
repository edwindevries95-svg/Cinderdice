import CinderCore

/// One item the EventPlayer plays: a run event, or one moment of a fight (a `RunEvent.combat` is split per moment).
public enum PlayedEvent: Equatable, Sendable {
    case run(RunEvent)
    case combat(CombatEvent)

    /// The items of one engine step, in the engine's order.
    public static func items(_ events: [RunEvent]) -> [PlayedEvent] {
        events.map { event in
            if case .combat(let moment) = event { return .combat(moment) }
            return .run(event)
        }
    }
}

/// How long an item plays at speed 1× (F5-107 S-2). Presentation values only, not balance values: they never change
/// the game. A roll or a strike 600 ms; movement, landing, reward and the other visible moments 400 ms; the start and the
/// end of a round and an effect 250 ms; a log line without a picture (`suppressed`) 0 ms.
public enum EventTiming {
    public static let roll: Duration = .milliseconds(600)
    public static let moment: Duration = .milliseconds(400)
    public static let short: Duration = .milliseconds(250)
    public static let none: Duration = .zero

    public static func duration(of item: PlayedEvent) -> Duration {
        switch item {
        case .combat(let event): return duration(of: event)
        case .run(let event): return duration(of: event)
        }
    }

    static func duration(of event: RunEvent) -> Duration {
        switch event {
        case .movementRolled, .beaconsBuilt, .fortuneWheel, .twentyOneDrawn: return roll
        case .combat(let moment): return duration(of: moment)
        case .boardGenerated, .movement, .newFloor, .gatePassed, .gateGold, .tileReached, .choiceOffered, .blessingChosen,
             .choiceSkipped, .dieEngraved, .dieRearranged, .dieMelted, .combatStarted, .combatFinished, .combatGold,
             .rewardOffered, .gearEquipped, .gearDiscarded, .dieTaken, .dieSkipped, .shopOpened, .diePurchased,
             .gearPurchased, .potionPurchased, .engravingPurchased, .shopRerolled, .shopLeft, .eventStarted, .eventChosen,
             .curseApplied, .cursesCountedDown, .thiefRepaid, .beaconGold, .twentyOneStarted, .twentyOneBet,
             .twentyOneLeft, .twentyOneSettled, .twentyOneConsolation:
            return moment
        }
    }

    static func duration(of event: CombatEvent) -> Duration {
        switch event {
        case .diceRolled, .strike: return roll
        case .roundStarted, .roundEnded, .effect: return short
        case .suppressed: return none
        case .heal, .statusTick, .initiative, .shieldExpired, .bossPhase, .decision, .decided, .potion, .combatEnded:
            return moment
        }
    }
}
