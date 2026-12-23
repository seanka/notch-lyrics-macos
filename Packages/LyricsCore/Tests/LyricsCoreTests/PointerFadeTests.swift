import Testing
@testable import LyricsCore

struct PointerFadeTests {
    /// Moves on with every call, unless told where it is.
    private func update(_ fade: inout PointerFade, near: Bool, at time: Double, x: Double? = nil) {
        fade.update(x: x ?? time * 100, y: 5, isNear: near, at: time)
    }

    @Test func fadesAtOnceAndReturnsAfterAMoment() {
        var fade = PointerFade()
        update(&fade, near: false, at: 0)
        #expect(!fade.isFaded)
        update(&fade, near: true, at: 1)
        #expect(fade.isFaded)
        update(&fade, near: false, at: 2)
        update(&fade, near: false, at: 2.3)
        #expect(fade.isFaded)
        // Coming back starts the wait again.
        update(&fade, near: true, at: 2.35)
        update(&fade, near: false, at: 2.5)
        update(&fade, near: false, at: 2.8)
        #expect(fade.isFaded)
        update(&fade, near: false, at: 2.95)
        #expect(!fade.isFaded)
    }

    @Test func aParkedPointerBringsTheLyricsBackUntilItMoves() {
        var fade = PointerFade()
        var returned: Double?
        for tick in 0...100 {
            let time = Double(tick) / 10
            update(&fade, near: true, at: time, x: 300)
            if !fade.isFaded, returned == nil { returned = time }
            #expect(fade.isFaded == (time < 5))
        }
        #expect(returned == 5)
        // It moves, but stays near.
        update(&fade, near: true, at: 10.1, x: 310)
        #expect(fade.isFaded)
        update(&fade, near: true, at: 15, x: 310)
        #expect(fade.isFaded)
        update(&fade, near: true, at: 15.2, x: 310)
        #expect(!fade.isFaded)
        // It moves away: nothing left to do.
        update(&fade, near: false, at: 15.3, x: 900)
        #expect(!fade.isFaded)
    }

    @Test func movingAboutNearTheLyricsNeverCountsAsParked() {
        var fade = PointerFade()
        for tick in 0...200 {
            update(&fade, near: true, at: Double(tick) / 10, x: 300 + Double(tick % 2) * 5)
            #expect(fade.isFaded)
        }
    }

    @Test func aTremblingHandDoesNotCountButASlowMovementDoes() {
        var fade = PointerFade()
        for tick in 0...60 { update(&fade, near: true, at: Double(tick) / 10, x: 300 + Double(tick % 2)) }
        #expect(!fade.isFaded)
        // Half a point at a time adds up.
        for tick in 61...70 { update(&fade, near: true, at: Double(tick) / 10, x: 300 + Double(tick - 60) / 2) }
        #expect(fade.isFaded)
    }

    @Test func aPointerParkedBeforeABreakIsStillParkedAfterIt() {
        var fade = PointerFade()
        for tick in 0...60 { update(&fade, near: true, at: Double(tick) / 10, x: 300) }
        fade.shelfClosed()
        update(&fade, near: true, at: 30, x: 300)
        #expect(!fade.isFaded)
        fade.shelfClosed()
        update(&fade, near: true, at: 60, x: 340)
        #expect(fade.isFaded)
    }

    @Test func closingTheShelfEndsAFade() {
        var fade = PointerFade()
        update(&fade, near: true, at: 1)
        fade.shelfClosed()
        #expect(!fade.isFaded)
    }
}
