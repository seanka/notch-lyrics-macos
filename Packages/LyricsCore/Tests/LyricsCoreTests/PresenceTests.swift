import Testing
@testable import LyricsCore

struct PresenceTests {
    private func isAway(after events: [Presence.Event]) -> Bool {
        var presence = Presence()
        for event in events { presence.handle(event) }
        return presence.isAway
    }

    @Test(arguments: [Presence.Event.willSleep, .screenOff, .otherUser, .locked])
    func everyReasonHidesTheLyrics(event: Presence.Event) {
        #expect(isAway(after: [event]))
    }

    @Test func aLockedMacThatWakesIsStillAway() {
        #expect(isAway(after: [.locked, .screenOff, .willSleep, .didWake, .screenOn]))
        #expect(!isAway(after: [.locked, .screenOff, .willSleep, .didWake, .screenOn, .unlocked]))
    }

    /// Whatever order the good news arrives in, and whichever one of them is missing.
    @Test func nothingStaysHiddenAfterUnlocking() {
        let news: [Presence.Event] = [.didWake, .screenOn, .unlocked]
        for first in news {
            for second in news where second != first {
                for third in news where third != first && third != second {
                    #expect(!isAway(after: [.willSleep, .screenOff, .locked, first, second, third]))
                }
            }
        }
        #expect(!isAway(after: [.willSleep, .screenOff, .locked, .unlocked]))
        #expect(!isAway(after: [.willSleep, .screenOff, .screenOn]))
    }

    @Test func anotherUserStaysAReason() {
        #expect(isAway(after: [.otherUser, .screenOff, .locked, .screenOn, .unlocked]))
        #expect(!isAway(after: [.otherUser, .thisUser]))
    }

    @Test func aMissedUnlockIsNoticedLater() {
        var presence = Presence()
        presence.handle(.locked)
        presence.isNotLocked()
        #expect(!presence.isAway)
        presence.handle(.willSleep)
        presence.isNotLocked()
        #expect(presence.isAway)
    }
}
