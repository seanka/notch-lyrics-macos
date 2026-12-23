/// Whether anybody can be looking at the screen.
///
/// macOS announces sleep, the screen, the lock and the user separately and in no fixed order. A single missed
/// announcement must not hide the lyrics for good, so each sign of somebody being there also ends what it rules out.
public struct Presence: Equatable, Sendable {
    public enum Event: Equatable, Sendable, CaseIterable {
        case willSleep, didWake
        case screenOff, screenOn
        case otherUser, thisUser
        case locked, unlocked
    }

    private enum Reason: Hashable, Sendable {
        case asleep, screenOff, otherUser, locked
    }

    private var reasons: Set<Reason> = []

    public init() {}

    public var isAway: Bool { !reasons.isEmpty }

    public mutating func handle(_ event: Event) {
        switch event {
        case .willSleep: reasons.insert(.asleep)
        case .screenOff: reasons.insert(.screenOff)
        case .otherUser: reasons.insert(.otherUser)
        case .locked: reasons.insert(.locked)
        case .didWake: reasons.remove(.asleep)
        case .thisUser: reasons.remove(.otherUser)
        // A screen that is on belongs to a Mac that is awake.
        case .screenOn: reasons.subtract([.screenOff, .asleep])
        // Nobody unlocks a Mac that is asleep, or without looking at it.
        case .unlocked: reasons.subtract([.locked, .screenOff, .asleep])
        }
    }

    /// For when macOS says that the screen is not locked. The opposite is only believed as an announcement: an answer
    /// that is a moment out of date would hide the lyrics until the next time the Mac is locked.
    public mutating func isNotLocked() {
        reasons.remove(.locked)
    }
}
