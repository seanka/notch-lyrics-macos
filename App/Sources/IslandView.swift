import AppKit
import LyricsCore

/// Draws the shelf, its two lines and the title above them.
///
/// Core Animation gets every change shortly before it is due, with an exact start time. So a line appears on time
/// even if the app is busy at that moment, and nothing is redrawn in between.
final class IslandView: NSView {
    struct Picture: Equatable {
        var trackID: String?
        var cue: LineSchedule.Cue?
        /// Where the song is in the lyrics. Nil unless words are to light up as they are sung.
        var time: LyricsTime?
        /// How far the settings have moved the lyrics. `time` includes it. Only told together with `time`.
        var later = 0.0
        var width: CGFloat
        /// Of the song that the cue belongs to. Nil without a cue, or if the user does not want to see it.
        var title: SongTitle?
        var isOpen: Bool { cue?.isOpen ?? false }

        var extent: Extent {
            if isOpen { return .open(width: width) }
            return title == nil ? .closed : .resting
        }
    }

    /// How much of the shelf there is.
    enum Extent: Equatable {
        case closed
        /// Nothing is sung, and only the title is left.
        case resting
        case open(width: CGFloat)
    }

    /// The title is drawn once per song, or twice if the whole of it does not fit under the notch.
    struct TitleRow {
        var title: SongTitle
        var width: CGFloat
        var open: CALayer
        /// The same layer, if it fits.
        var resting: CALayer
        var all: [CALayer] { open === resting ? [open] : [open, resting] }

        func isShown(_ layer: CALayer, _ extent: Extent) -> Bool {
            switch extent {
            case .closed: false
            case .resting: layer === resting
            case .open: layer === open
            }
        }
    }

    /// One phrase on screen. It keeps its layer while it moves from the second row to the first.
    private struct Row {
        var layer: CALayer
        var isCurrent: Bool
        /// Only in the current line, and only if its words light up.
        var light: WordLight?
    }

    private(set) var island: IslandLayout
    private(set) var options: DisplayOptions
    private(set) var picture = Picture(width: 0)
    private(set) var isFaded = false

    /// Has its origin at the top, like the notch. AppKit decides that for the view's own layer, so this is a separate one.
    private let content = CALayer()
    private let shelf = CAShapeLayer()
    private let text = CALayer()
    private var rows: [Int: Row] = [:]
    /// What belongs to the title is only there while a title is shown.
    private(set) var titleRow: TitleRow?
    /// The resting shelf, behind the open one. Only if motion is reduced: then the open one fades away in front of it.
    private var backdrop: CAShapeLayer?
    private var motion: ShelfMotion

    init(layout: IslandLayout, options: DisplayOptions = DisplayOptions()) {
        island = layout
        self.options = options
        motion = Self.closed(layout)
        super.init(frame: CGRect(origin: .zero, size: layout.windowFrame.size))
        layer = CALayer()
        wantsLayer = true
        content.isGeometryFlipped = true
        layer?.addSublayer(content)
        content.addSublayer(shelf)
        content.addSublayer(text)
        shelf.fillColor = .black
        text.opacity = 0
        place()
    }

    required init?(coder: NSCoder) { fatalError() }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    /// For a new screen, text size or accessibility setting. Everything is drawn again with the next picture.
    func change(layout: IslandLayout, options: DisplayOptions) {
        guard layout != island || options != self.options else { return }
        island = layout
        self.options = options
        setFrameSize(layout.windowFrame.size)
        withoutAnimation {
            clearRows()
            clearTitle()
            text.opacity = 0
            picture = Picture(width: 0)
            place()
        }
    }

    private func place() {
        withoutAnimation {
            for layer in [content, shelf, text] {
                layer.removeAllAnimations()
                layer.frame = bounds
            }
            motion = Self.closed(island)
            shelf.path = island.outline(motion.to, middle: bounds.midX)
            // Closed, the shelf lies over the notch, or is transparent if it is going to fade in.
            shelf.opacity = options.reducesMotion ? 0 : 1
        }
    }

    private static func closed(_ island: IslandLayout) -> ShelfMotion {
        let size = ShelfSize(width: island.notch.width, drop: 0)
        return ShelfMotion(from: size, to: size, start: 0, springs: false)
    }

    // MARK: Changes

    /// Shows `new` from `start` on, which may lie slightly in the future.
    func show(_ new: Picture, at start: Double) {
        let old = picture
        guard new != old else { return }
        picture = new

        withoutAnimation {
            if new.trackID != old.trackID {
                // Not one frame of the old song, not even while the shelf closes.
                clearRows()
                clearTitle()
            }
            if let title = new.title { drawTitle(title, width: new.width, in: old.extent) }
            // Closing in a break leaves the lines as they are, and they fade with the shelf.
            if let cue = new.cue, rows.isEmpty || cue.current != old.cue?.current || cue.next != old.cue?.next {
                let isNextLine = old.isOpen && new.isOpen && new.trackID == old.trackID && cue.index == (old.cue?.index ?? -1) + 1
                showRows(cue, slides: isNextLine, at: start)
            }
            lightWords(new, exactly: new.later != old.later, at: start)
            if new.extent != old.extent { moveShelf(from: old.extent, to: new.extent, at: start) }
        }
    }

    func setFaded(_ faded: Bool) {
        guard faded != isFaded else { return }
        isFaded = faded
        withoutAnimation {
            animate(content, "opacity", to: Float(faded ? 0 : 1), eased(faded ? 0.12 : 0.2, .easeOut), at: Self.now)
        }
    }

    /// The shelf as it is once nothing moves any more.
    var size: ShelfSize { size(picture.extent) }

    private func size(_ extent: Extent) -> ShelfSize {
        switch extent {
        case .closed: ShelfSize(width: island.notch.width, drop: 0)
        case .resting: island.restingSize
        case .open(let width): ShelfSize(width: width, drop: island.shelfHeight)
        }
    }

    private func moveShelf(from old: Extent, to new: Extent, at start: Double) {
        let goal = size(new)
        let isOpen = if case .open = new { true } else { false }, wasOpen = if case .open = old { true } else { false }
        guard !options.reducesMotion else {
            // It keeps its shape while it fades out.
            if isOpen { shelf.path = island.outline(goal, middle: bounds.midX) }
            for layer in [shelf, text] { animate(layer, "opacity", to: Float(isOpen ? 1 : 0), eased(0.2, .easeOut), at: start) }
            // One version of the title after the other, because two of them on top of each other cannot be read.
            let swaps = old != .closed && new != .closed
            for layer in titleRow?.all ?? [] {
                let isShown = titleRow!.isShown(layer, new)
                fade(layer, isShown, eased(swaps ? 0.1 : 0.2, .easeOut), at: swaps && isShown ? start + 0.1 : start)
            }
            if let backdrop { fade(backdrop, new != .closed, eased(0.2, .easeOut), at: start) }
            return
        }
        motion = ShelfMotion(from: motion.size(at: start), to: goal, start: start, springs: isOpen || old == .closed)

        // One outline for every frame of a 120 Hz screen, because an outline halfway between two others is not a shelf.
        let frames = Int(motion.duration * 120)
        let animation = CAKeyframeAnimation()
        animation.values = (0...frames).map { frame in
            island.outline(motion.size(at: start + motion.duration * Double(frame) / Double(frames)), middle: bounds.midX)
        }
        animation.duration = motion.duration
        shelf.path = island.outline(goal, middle: bounds.midX)
        add(animation, to: shelf, "path", at: start)

        if isOpen {
            animate(text, "opacity", to: Float(1), eased(0.18, .easeOut), at: start + 0.12)
        } else if wasOpen {
            animate(text, "opacity", to: Float(0), eased(0.10, .easeOut), at: start)
        }
        for layer in titleRow?.all ?? [] {
            let isShown = titleRow!.isShown(layer, new)
            fade(layer, isShown, eased(isShown ? 0.18 : 0.10, .easeOut), at: isShown ? start + 0.12 : start)
        }
    }

    // MARK: Title

    /// Draws the title of a song, unless it is there already. `extent` is what the shelf looks like so far.
    private func drawTitle(_ title: SongTitle, width: CGFloat, in extent: Extent) {
        guard title != titleRow?.title || width != titleRow?.width else { return }
        clearTitle()
        let (size, contrast) = (island.titleSize, options.increasesContrast)
        func layer(in width: CGFloat) -> CALayer {
            let layer = CALayer()
            let pixels = window?.backingScaleFactor ?? 2
            if let image = LineText.image(title.fitted(to: width - 2 * IslandLayout.textPadding, size: size, increasesContrast: contrast), scale: pixels) {
                layer.contents = image
                layer.contentsScale = pixels
                layer.bounds.size = CGSize(width: CGFloat(image.width) / pixels, height: CGFloat(image.height) / pixels)
            }
            layer.position = CGPoint(x: bounds.midX, y: island.titleRow)
            content.addSublayer(layer)
            return layer
        }
        let fits = title.width(size: size) <= island.restingSize.width - 2 * IslandLayout.textPadding
        let open = layer(in: width)
        let row = TitleRow(title: title, width: width, open: open, resting: fits ? open : layer(in: island.restingSize.width))
        titleRow = row
        for layer in row.all { layer.opacity = row.isShown(layer, extent) ? 1 : 0 }

        guard options.reducesMotion else { return }
        let backdrop = CAShapeLayer()
        backdrop.fillColor = .black
        backdrop.frame = bounds
        backdrop.path = island.outline(island.restingSize, middle: bounds.midX)
        backdrop.opacity = extent == .closed ? 0 : 1
        backdrop.zPosition = -1
        content.addSublayer(backdrop)
        self.backdrop = backdrop
    }

    private func clearTitle() {
        titleRow?.all.forEach { $0.removeFromSuperlayer() }
        titleRow = nil
        backdrop?.removeFromSuperlayer()
        backdrop = nil
    }

    private func fade(_ layer: CALayer, _ isShown: Bool, _ animation: CABasicAnimation, at start: Double) {
        guard layer.opacity != (isShown ? 1 : 0) else { return }
        animate(layer, "opacity", to: Float(isShown ? 1 : 0), animation, at: start)
    }

    private func showRows(_ cue: LineSchedule.Cue, slides: Bool, at start: Double) {
        var wanted: [Int: (phrase: Phrase, isCurrent: Bool)] = [:]
        if let current = cue.current { wanted[cue.index] = (current, true) }
        if let next = cue.next { wanted[cue.index + 1] = (next, false) }

        if !slides { clearRows() }
        if slides, options.reducesMotion {
            // The old lines fade out where they are, and the new ones fade in where they belong.
            for row in rows.values { leave(row, at: start) }
            rows = [:]
        }
        for (index, row) in rows where wanted[index] == nil {
            rows[index] = nil
            leave(row, at: start)
        }
        for (index, line) in wanted {
            if let row = rows[index] {
                guard row.isCurrent != line.isCurrent else { continue }
                rows[index]?.isCurrent = line.isCurrent
                let ease = { self.eased(0.24, .easeInEaseOut) }
                animate(row.layer, "position.y", to: y(line.isCurrent), ease(), at: start)
                animate(row.layer, "transform.scale", to: scale(line.isCurrent), ease(), at: start)
                animate(row.layer, "opacity", to: opacity(line.isCurrent), ease(), at: start)
            } else {
                let layer = makeLayer(line.phrase, isCurrent: line.isCurrent)
                text.addSublayer(layer)
                rows[index] = Row(layer: layer, isCurrent: line.isCurrent)
                guard slides else { continue }
                let appear = eased(0.24, .easeInEaseOut)
                appear.fromValue = 0
                appear.toValue = layer.opacity
                add(appear, to: layer, "opacity", at: start)
            }
        }
    }

    /// Lights the words of the current line from `start` on, or changes a light that is on its way.
    ///
    /// A small correction by a reading changes it gently. If the user moves the lyrics, it has to be seen, so then the
    /// light is `exactly` right at once.
    private func lightWords(_ new: Picture, exactly: Bool, at start: Double) {
        guard let cue = new.cue, let phrase = cue.current, let row = rows[cue.index] else { return }
        guard let time = new.time, !phrase.words.isEmpty else {
            row.layer.mask = nil
            rows[cue.index]?.light = nil
            return
        }
        if let light = row.light {
            if light.highlight?.time != time { light.follow(time, from: start, exactly: exactly) }
            return
        }
        let light = WordLight(phrase, textSize: island.textSize * phrase.scale, size: row.layer.bounds.size,
                              unsung: options.increasesContrast ? IslandLayout.unsungOpacityInContrast : IslandLayout.unsungOpacity)
        light.follow(time, from: start)
        if row.layer.animation(forKey: "position.y") != nil { light.dims(from: start, for: 0.24, .easeInEaseOut) }
        row.layer.mask = light.layer
        rows[cue.index]?.light = light
    }

    /// The old line moves up a little, unless motion is reduced. It fades, then its layer is removed.
    private func leave(_ row: Row, at start: Double) {
        let layer = row.layer
        if !options.reducesMotion { animate(layer, "position.y", to: layer.position.y - 8, eased(0.24, .easeInEaseOut), at: start) }
        animate(layer, "opacity", to: Float(0), eased(0.24, .easeInEaseOut), at: start)
        Task {
            try? await Task.sleep(for: .seconds(start - Self.now + 0.3))
            layer.removeFromSuperlayer()
        }
    }

    private func clearRows() {
        text.sublayers?.forEach { $0.removeFromSuperlayer() }
        rows = [:]
    }

    // MARK: Rows

    private func makeLayer(_ phrase: Phrase, isCurrent: Bool) -> CALayer {
        let layer = CALayer()
        let height = island.rowHeight * 1.5
        let pixels = window?.backingScaleFactor ?? 2
        if let image = LineText.image(phrase.text, size: island.textSize * phrase.scale, height: height, scale: pixels) {
            layer.contents = image
            layer.contentsScale = pixels
            layer.bounds.size = CGSize(width: CGFloat(image.width) / pixels, height: CGFloat(image.height) / pixels)
        }
        layer.position = CGPoint(x: bounds.midX, y: y(isCurrent))
        // In all three directions: "transform.scale", which is animated, is their average.
        layer.transform = CATransform3DMakeScale(scale(isCurrent), scale(isCurrent), scale(isCurrent))
        layer.opacity = opacity(isCurrent)
        return layer
    }

    private func y(_ isCurrent: Bool) -> CGFloat { isCurrent ? island.currentRow : island.nextRow }
    private func scale(_ isCurrent: Bool) -> CGFloat { isCurrent ? 1 : IslandLayout.nextScale }
    private func opacity(_ isCurrent: Bool) -> Float {
        if isCurrent { return 1 }
        return options.increasesContrast ? IslandLayout.nextOpacityInContrast : IslandLayout.nextOpacity
    }

    // MARK: Animation

    /// The clock that Core Animation uses. The same as the system uptime.
    private static var now: Double { CACurrentMediaTime() }

    private func eased(_ duration: Double, _ curve: CAMediaTimingFunctionName) -> CABasicAnimation {
        let animation = CABasicAnimation()
        animation.duration = duration
        animation.timingFunction = CAMediaTimingFunction(name: curve)
        return animation
    }

    private func animate(_ layer: CALayer, _ property: String, to value: Any, _ animation: CABasicAnimation, at start: Double) {
        // If it will still be moving by then, carry on from where it is now.
        let running = layer.animation(forKey: property)
        let isMoving = running.map { $0.beginTime + $0.duration > layer.convertTime(start, from: nil) } ?? false
        animation.fromValue = (isMoving ? layer.presentation() ?? layer : layer).value(forKeyPath: property)
        animation.toValue = value
        layer.setValue(value, forKeyPath: property)
        add(animation, to: layer, property, at: start)
    }

    private func add(_ animation: CAPropertyAnimation, to layer: CALayer, _ property: String, at start: Double) {
        animation.keyPath = property
        animation.beginTime = layer.convertTime(start, from: nil)
        animation.fillMode = .backwards
        layer.add(animation, forKey: property)
    }

    /// Core Animation animates every change by itself unless told not to.
    private func withoutAnimation(_ changes: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        changes()
        CATransaction.commit()
    }
}
