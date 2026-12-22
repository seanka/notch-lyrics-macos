import Testing
@testable import LyricsCore

struct PointerFadeTests {
    @Test func fadesAtOnceAndReturnsAfterAMoment() {
        var fade = PointerFade()
        fade.update(isNear: false, at: 0)
        #expect(!fade.isFaded)
        fade.update(isNear: true, at: 1)
        #expect(fade.isFaded)
        fade.update(isNear: false, at: 2)
        fade.update(isNear: false, at: 2.3)
        #expect(fade.isFaded)
        // Coming back starts the wait again.
        fade.update(isNear: true, at: 2.35)
        fade.update(isNear: false, at: 2.5)
        fade.update(isNear: false, at: 2.8)
        #expect(fade.isFaded)
        fade.update(isNear: false, at: 2.95)
        #expect(!fade.isFaded)
    }
}
