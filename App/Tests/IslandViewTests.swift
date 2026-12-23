import AppKit
import LyricsCore
import Testing

struct IslandViewTests {
    /// Three lines, a long break, and three more. So the shelf opens, moves on, closes and opens again.
    private static let pictures: [IslandView.Picture] = {
        let lines = [2, 4, 6, 40, 42, 44].enumerated().map { LyricLine(startMS: $1 * 1000, text: "paper boat \($0)") }
        let schedule = LineSchedule(SyncedLyrics(timing: .lines, lines: lines), splitter: PhraseSplitter(maxWidth: 1000) { Double($0.count) * 8 })
        return schedule.cues.map { IslandView.Picture(trackID: "a", cue: $0, width: 320) }
    }()

    /// The first two lines, one after the other.
    private let first = pictures.first { $0.cue?.index == 0 }!
    private let second = pictures.first { $0.cue?.index == 1 }!
    private let closed = pictures.last { !$0.isOpen }!

    /// What Core Animation has been asked to move, by the names of the properties.
    private func moving(_ layer: CALayer) -> Set<String> {
        (layer.sublayers ?? []).reduce(Set(layer.animationKeys() ?? [])) { $0.union(moving($1)) }
    }

    private func rows(_ view: IslandView) -> [CALayer] {
        let text = view.layer!.sublayers![0].sublayers![1]
        return (text.sublayers ?? []).filter { $0.opacity > 0 }.sorted { $0.position.y < $1.position.y }
    }

    /// Plays all of it and collects everything that moved.
    private func movements(_ view: IslandView) -> Set<String> {
        var all: Set<String> = []
        for picture in Self.pictures {
            view.show(picture, at: CACurrentMediaTime())
            all.formUnion(moving(view.layer!))
        }
        return all
    }

    @Test func withReduceMotionEverythingOnlyFades() {
        #expect(movements(IslandView(layout: Stage.layout, options: DisplayOptions(reducesMotion: true))) == ["opacity"])
    }

    @Test func otherwiseTheShelfAndTheLinesMove() {
        let all = movements(IslandView(layout: Stage.layout))
        #expect(all.isSuperset(of: ["path", "position.y", "transform.scale", "opacity"]))
    }

    /// Without the animations, both ways have to end in the same picture.
    @Test(arguments: [false, true]) func theCurrentLineEndsInTheFirstRow(reducesMotion: Bool) {
        let view = IslandView(layout: Stage.layout, options: DisplayOptions(reducesMotion: reducesMotion))
        for picture in Self.pictures.dropLast(2) { view.show(picture, at: CACurrentMediaTime()) }
        let rows = rows(view)
        #expect(rows.count == 2)
        #expect(rows.map(\.position.y) == [Stage.layout.currentRow, Stage.layout.nextRow])
        #expect(rows.map(\.opacity) == [1, IslandLayout.nextOpacity])
        let shelf = view.layer!.sublayers![0].sublayers![0] as! CAShapeLayer
        #expect(shelf.opacity == 1)
        #expect(shelf.path!.boundingBox.height == Stage.layout.notch.height + Stage.layout.shelfHeight)
    }

    @Test func closedWithReduceMotionNothingIsLeft() {
        let view = IslandView(layout: Stage.layout, options: DisplayOptions(reducesMotion: true))
        view.show(first, at: CACurrentMediaTime())
        view.show(closed, at: CACurrentMediaTime())
        #expect(view.layer!.sublayers![0].sublayers!.map(\.opacity) == [0, 0])
    }

    @Test func increaseContrastMakesTheNextLineBrighter() {
        let view = IslandView(layout: Stage.layout, options: DisplayOptions(increasesContrast: true))
        view.show(first, at: CACurrentMediaTime())
        #expect(rows(view).map(\.opacity) == [1, IslandLayout.nextOpacityInContrast])
        #expect(IslandLayout.nextOpacityInContrast > IslandLayout.nextOpacity)
    }

    /// Turning a setting on in the middle of a song starts from a clean shelf.
    @Test func changingASettingLeavesNothingBehind() {
        let view = IslandView(layout: Stage.layout)
        view.show(first, at: CACurrentMediaTime())
        view.show(second, at: CACurrentMediaTime())
        view.change(layout: Stage.layout, options: DisplayOptions(reducesMotion: true, increasesContrast: true))
        #expect(moving(view.layer!).isEmpty)
        view.show(second, at: CACurrentMediaTime())
        #expect(moving(view.layer!) == ["opacity"])
        #expect(rows(view).map(\.opacity) == [1, IslandLayout.nextOpacityInContrast])
    }
}
