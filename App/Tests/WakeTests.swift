import AppKit
import Testing

/// What happens around sleep, the lock, a change of screens and a change in System Settings.
struct WakeTests {
    private let stage = Stage()

    private func goToSleep() {
        stage.announce(NSWorkspace.willSleepNotification)
        stage.announce(NSWorkspace.screensDidSleepNotification)
    }

    private func wakeUp() {
        stage.announce(NSWorkspace.didWakeNotification)
        stage.announce(NSWorkspace.screensDidWakeNotification)
    }

    @Test func afterWakingTheLineIsRightWithinTwoSecondsAndNeverWrong() async {
        #expect(await stage.open())
        goToSleep()
        #expect(stage.engine.display.reason == .away)
        // The song went on somewhere else meanwhile.
        stage.spotify.play(from: 111.3)
        let questions = stage.spotify.questions
        #expect(await stage.always(for: 1.2) { stage.isHidden })
        #expect(stage.spotify.questions <= questions + 1)

        wakeUp()
        var showedAnother = false
        let isRight = await stage.until(2) {
            showedAnother = showedAnother || !(stage.isHidden || stage.isRight())
            return stage.isRight()
        }
        #expect(isRight && !showedAnother)
        #expect(await stage.always(for: 2) { stage.isRight() })
    }

    @Test func aSlowSpotifyAfterWakingKeepsTheShelfHidden() async {
        #expect(await stage.open())
        goToSleep()
        stage.spotify.play(from: 111.3)
        stage.spotify.answer(in: 0.12)
        wakeUp()
        #expect(await stage.always(for: 1.5) { stage.isHidden })
        stage.spotify.answer(in: 0)
        #expect(await stage.until(1) { stage.isRight() })
    }

    @Test func pausedWhileAsleepStaysHidden() async {
        #expect(await stage.open())
        goToSleep()
        stage.spotify.pause()
        wakeUp()
        #expect(await stage.until(2) { stage.engine.display.reason == .paused || stage.isRight() })
        #expect(await stage.until(3) { stage.engine.display.reason == .paused })
    }

    @Test func aMacThatWakesLockedWaitsForTheUnlock() async {
        #expect(await stage.open())
        stage.announceEverywhere("com.apple.screenIsLocked")
        #expect(stage.engine.display.reason == .away)
        goToSleep()
        stage.announce(NSWorkspace.didWakeNotification)
        #expect(await stage.always(for: 0.3) { stage.isHidden })
        stage.announceEverywhere("com.apple.screenIsUnlocked")
        #expect(await stage.until(2) { stage.isRight() })
    }

    @Test func anotherUserHidesTheLyrics() async {
        #expect(await stage.open())
        stage.announce(NSWorkspace.sessionDidResignActiveNotification)
        #expect(stage.engine.display.reason == .away)
        stage.announce(NSWorkspace.sessionDidBecomeActiveNotification)
        #expect(await stage.until(2) { stage.isRight() })
    }

    @Test func aLockBeforeTheStartCountsUntilTheUnlock() async {
        let stage = Stage(isLocked: { true })
        stage.engine.start()
        #expect(await stage.always(for: 0.5) { stage.engine.display.reason != nil && stage.spotify.questions == 0 })
        stage.announceEverywhere("com.apple.screenIsUnlocked")
        #expect(await stage.until(4) { stage.isRight() })
    }

    @Test func reduceMotionAndIncreaseContrastWorkFromTheMomentTheyAreTurnedOn() async {
        #expect(await stage.open())
        #expect(stage.engine.view.options == DisplayOptions())
        stage.options = DisplayOptions(reducesMotion: true, increasesContrast: true)
        stage.announce(NSWorkspace.accessibilityDisplayOptionsDidChangeNotification)
        #expect(stage.engine.view.options == stage.options)
        #expect(stage.engine.view.picture.cue == stage.engine.display.cue)
        // Another screen must not turn them off again.
        stage.centers.app.post(name: NSApplication.didChangeScreenParametersNotification, object: nil)
        #expect(stage.engine.view.options == stage.options)
        #expect(await stage.always(for: 0.5) { stage.isRight() })
    }

    // MARK: Screens

    @Test func aNewResolutionMovesTheShelfAndKeepsTheLine() async {
        #expect(await stage.open())
        stage.layout = IslandLayout(notch: CGSize(width: 190, height: 32), centre: 756, screenTop: 982, textSize: 14)
        stage.centers.app.post(name: NSApplication.didChangeScreenParametersNotification, object: nil)
        #expect(stage.engine.view.island.centre == 756)
        #expect(stage.engine.view.frame.size == stage.engine.view.island.windowFrame.size)
        #expect(stage.engine.view.picture.cue == stage.engine.display.cue)
        #expect(await stage.always(for: 1) { stage.isRight() })
    }

    @Test func withoutTheNotchNothingIsLostUntilItIsBack() async {
        #expect(await stage.open())
        stage.layout = nil
        stage.centers.app.post(name: NSApplication.didChangeScreenParametersNotification, object: nil)
        #expect(!stage.engine.hasNotch)
        stage.layout = Stage.layout
        stage.centers.app.post(name: NSApplication.didChangeScreenParametersNotification, object: nil)
        #expect(stage.engine.hasNotch)
        #expect(await stage.until(0.5) { stage.isRight() })
    }

    /// The lid was closed on another desk, and nobody was there to hear of it.
    @Test func aScreenThatChangedDuringSleepIsNoticedAfterwards() async {
        #expect(await stage.open())
        goToSleep()
        stage.layout?.centre = 640
        wakeUp()
        #expect(stage.engine.view.island.centre == 640)
    }
}
