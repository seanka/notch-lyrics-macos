import AppKit

/// Where the notch is and how large everything around it is. Read from macOS, never fixed.
nonisolated struct IslandLayout: Equatable {
    static let widestShelf: CGFloat = 440
    /// Very fast lines get smaller text, down to this many points.
    static let smallestText: CGFloat = 10
    static let textPadding: CGFloat = 18
    /// Free space around the shelf, because the spring overshoots a little when it opens.
    static let margin: CGFloat = 8
    static let nextScale: CGFloat = 0.86
    static let nextOpacity: Float = 0.6
    /// With Increase Contrast. Still a little behind the current line.
    static let nextOpacityInContrast: Float = 0.85
    /// White of the words in the current line that are not sung yet, if words light up. Brighter than the next line,
    /// so that the two cannot be mixed up. Chosen by eye in milestone 5.
    static let unsungOpacity: Float = 0.72
    static let unsungOpacityInContrast: Float = 0.75
    /// White of the song title and of the artist beside it. Both are easy to read, and neither is brighter than the
    /// next line, so the current line stays the first thing one sees.
    static let titleWhite: CGFloat = 0.6
    static let artistWhite: CGFloat = 0.5
    static let titleWhiteInContrast: CGFloat = 0.85
    static let artistWhiteInContrast: CGFloat = 0.75
    private static let spaceAbove: CGFloat = 5
    private static let spaceBetween: CGFloat = 1
    private static let spaceBelow: CGFloat = 6

    var notch: CGSize
    /// The middle of the notch, in screen coordinates.
    var centre: CGFloat
    var screenTop: CGFloat
    var textSize: CGFloat
    /// A small row with the title and the artist, between the notch and the current line.
    var showsTitle = false

    /// 18 pt at a text size of 14, and in proportion to that.
    var rowHeight: CGFloat { (textSize * 18 / 14).rounded(.up) }
    /// 48, 54 or 60 pt for text of 14, 16 or 18 pt. With the title 59, 65 or 72.
    var shelfHeight: CGFloat { titleHeight + Self.spaceAbove + 2 * rowHeight + Self.spaceBetween + Self.spaceBelow }

    /// Middle of the current line, measured from the top of the screen.
    var currentRow: CGFloat { notch.height + titleHeight + Self.spaceAbove + rowHeight / 2 }
    var nextRow: CGFloat { currentRow + rowHeight + Self.spaceBetween }

    /// 10 pt, or 11 with the largest text.
    var titleSize: CGFloat { max((textSize * 10 / 16).rounded(), Self.smallestText) }
    /// What the title adds to the shelf. Little more than the letters, because the row below has free space above it.
    private var titleHeight: CGFloat { showsTitle ? titleSize + 1 : 0 }
    var titleRow: CGFloat { notch.height + titleSize }
    /// The shelf while nothing is sung: as wide as the notch, and just high enough for the title. The title stays where
    /// it is while the shelf shrinks around it.
    var restingSize: ShelfSize { ShelfSize(width: notch.width, drop: 2 * titleSize) }

    /// Large enough for every text size, with and without the title, so the window itself never changes.
    var windowFrame: CGRect {
        var largest = self
        largest.textSize = 18
        largest.showsTitle = true
        let size = CGSize(width: Self.widestShelf + 2 * Self.margin, height: notch.height + largest.shelfHeight + Self.margin)
        return CGRect(x: centre - size.width / 2, y: screenTop - size.height, width: size.width, height: size.height)
    }

    func shelfWidth(forLine width: CGFloat) -> CGFloat {
        min(max(width.rounded(.up) + 2 * Self.textPadding, notch.width), Self.widestShelf)
    }

    /// The shelf below the notch, in screen coordinates.
    func shelfFrame(_ size: ShelfSize) -> CGRect {
        CGRect(x: centre - size.width / 2, y: screenTop - notch.height - size.drop, width: size.width, height: size.drop)
    }

    /// Nil if no built-in screen with a notch is in use.
    @MainActor static func current(textSize: CGFloat) -> IslandLayout? {
        for screen in NSScreen.screens {
            guard let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea else { continue }
            return IslandLayout(notch: CGSize(width: right.minX - left.maxX, height: screen.safeAreaInsets.top),
                                centre: (left.maxX + right.minX) / 2, screenTop: screen.frame.maxY, textSize: textSize)
        }
        return nil
    }

    // MARK: Shape

    /// The outline of the notch with a shelf hanging below it, in the Moulded look: the inner corners are curved,
    /// so the shelf seems to grow out of the notch. `middle` is the x position of the notch's centre.
    ///
    /// With no drop it is exactly the notch, where black on black cannot be seen. It always has the same number of
    /// points, because Core Animation can only go from one outline to another if they match.
    func outline(_ size: ShelfSize, middle: CGFloat) -> CGPath {
        let notchHalf = notch.width / 2
        let half = max(size.width / 2, notchHalf)
        let drop = max(size.drop, 0)
        let bottom = notch.height + drop
        let inner = min(12, half - notchHalf)
        // The real notch has rounded corners of about 9.5 pt, and the closed shelf has to stay inside them.
        let corner = half > notchHalf ? min(14, drop) : 9.5 + 4.5 * min(drop / 28, 1)
        // Distance of the control points that makes a curve look like a quarter circle.
        let bend: CGFloat = 0.4477

        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: middle + x, y: y) }
        let path = CGMutablePath()
        path.move(to: point(-notchHalf, 0))
        path.addLine(to: point(notchHalf, 0))
        path.addLine(to: point(notchHalf, notch.height - inner))
        path.addCurve(to: point(notchHalf + inner, notch.height), control1: point(notchHalf, notch.height - inner * bend),
                      control2: point(notchHalf + inner * bend, notch.height))
        path.addLine(to: point(half, notch.height))
        path.addLine(to: point(half, bottom - corner))
        path.addCurve(to: point(half - corner, bottom), control1: point(half, bottom - corner * bend),
                      control2: point(half - corner * bend, bottom))
        path.addLine(to: point(corner - half, bottom))
        path.addCurve(to: point(-half, bottom - corner), control1: point(corner * bend - half, bottom),
                      control2: point(-half, bottom - corner * bend))
        path.addLine(to: point(-half, notch.height))
        path.addLine(to: point(-notchHalf - inner, notch.height))
        path.addCurve(to: point(-notchHalf, notch.height - inner), control1: point(-notchHalf - inner * bend, notch.height),
                      control2: point(-notchHalf, notch.height - inner * bend))
        path.closeSubpath()
        return path
    }
}

/// How far the shelf reaches: to both sides together, and below the notch.
nonisolated struct ShelfSize: Equatable {
    var width: CGFloat
    var drop: CGFloat
}

/// One opening, closing or change of width. Can say where the shelf is at any moment, so the next movement can start there.
nonisolated struct ShelfMotion {
    var from: ShelfSize
    var to: ShelfSize
    var start: Double
    /// Opening springs, closing does not.
    var springs: Bool

    var duration: Double { springs ? 0.7 : 0.28 }

    func size(at time: Double) -> ShelfSize {
        let part = progress(time - start)
        return ShelfSize(width: from.width + (to.width - from.width) * part, drop: from.drop + (to.drop - from.drop) * part)
    }

    private func progress(_ elapsed: Double) -> Double {
        if elapsed <= 0 { return 0 }
        if elapsed >= duration { return 1 }
        if !springs {
            let part = elapsed / duration
            return part * part * (3 - 2 * part)
        }
        // A spring with a period of 0.38 s and a damping of 0.82, as chosen in milestone 0.
        let speed = 2 * Double.pi / 0.38, damping = 0.82
        let swing = speed * (1 - damping * damping).squareRoot()
        return 1 - exp(-damping * speed * elapsed) * (cos(swing * elapsed) + damping * speed / swing * sin(swing * elapsed))
    }
}
