import AppKit
import LyricsCore

/// Dims the words of the current line until they are sung.
///
/// It lies over the line as a mask, so the line is still drawn once and as a whole. Core Animation gets the light for
/// the whole line in one animation, and only works while a word is lighting up.
final class WordLight {
    /// Times a second that the light changes while a word is fading in. More would not be seen, but macOS would have
    /// to put the whole screen together more often, which costs far more than everything this app does itself.
    private static let frames: Float = 30

    let layer = CAGradientLayer()
    private(set) var highlight: Highlight?
    private let words: [SungWord]
    private let stretches: [LineText.Stretch]

    /// `size` is that of the picture of the line, `textSize` the size it was drawn with, and `unsung` how bright a word is before it is sung.
    init(_ phrase: Phrase, textSize: CGFloat, size: CGSize, unsung: Float) {
        words = phrase.words
        stretches = LineText.stretches(of: phrase.words, in: phrase.text, size: textSize)
        layer.frame = CGRect(origin: .zero, size: size)
        layer.startPoint = CGPoint(x: 0, y: 0.5)
        layer.endPoint = CGPoint(x: 1, y: 0.5)
        layer.locations = stretches.flatMap { [NSNumber(value: $0.left / size.width), NSNumber(value: $0.right / size.width)] }
        // Shines through wherever the light has not come yet.
        layer.backgroundColor = Self.white(unsung)
    }

    private static func white(_ alpha: Float) -> CGColor { CGColor(gray: 1, alpha: CGFloat(alpha)) }

    /// For a line that comes from the second row, where all words are equally bright. The unsung ones become darker on the way.
    func dims(from start: Double, for duration: Double, _ curve: CAMediaTimingFunctionName) {
        let animation = CABasicAnimation(keyPath: "backgroundColor")
        animation.fromValue = Self.white(1)
        animation.duration = duration
        animation.timingFunction = CAMediaTimingFunction(name: curve)
        animation.beginTime = layer.convertTime(start, from: nil)
        animation.fillMode = .backwards
        layer.add(animation, forKey: "backgroundColor")
    }

    /// Lights the words by this clock from `start` on, and carries on from the light so far, unless it has to be right at once.
    func follow(_ time: LyricsTime, from start: Double, exactly: Bool = false) {
        let new = Highlight(words, time: time, from: start, after: exactly ? nil : highlight)
        highlight = new
        let first = new.moments[0], last = new.moments[new.moments.count - 1]
        layer.colors = colors(last.lit)
        guard last.time > first.time else {
            layer.removeAnimation(forKey: "colors")
            return
        }
        let animation = CAKeyframeAnimation(keyPath: "colors")
        animation.values = new.moments.map { colors($0.lit) }
        animation.keyTimes = new.moments.map { NSNumber(value: ($0.time - first.time) / (last.time - first.time)) }
        animation.duration = last.time - first.time
        animation.beginTime = layer.convertTime(first.time, from: nil)
        animation.fillMode = .backwards
        animation.preferredFrameRateRange = CAFrameRateRange(minimum: 24, maximum: Self.frames, preferred: Self.frames)
        layer.add(animation, forKey: "colors")
    }

    /// The light on every stretch, from 0 to 1, as the two ends of it.
    private func colors(_ lit: Double) -> [CGColor] {
        stretches.flatMap { stretch in
            let color = Self.white(Float(min(max(lit - Double(stretch.word), 0), 1)))
            return [color, color]
        }
    }
}
