/// Fades the shelf out of the way of the pointer. If the pointer is left there, the lyrics come back until it moves.
public struct PointerFade: Equatable, Sendable {
    private struct Rest: Equatable, Sendable {
        var x: Double
        var y: Double
        var since: Double
    }

    /// Seconds between the pointer leaving and the lyrics coming back.
    public var returnsAfter = 0.4
    /// A pointer that stays in one place for this long was left there.
    public var parkedAfter = 5.0
    /// A hand resting on the mouse moves the pointer a little. That much does not count, in points.
    public var trembles = 2.0
    public private(set) var isFaded = false
    private var leftAt: Double?
    private var rest: Rest?

    public init() {}

    public mutating func update(x: Double, y: Double, isNear: Bool, at time: Double) {
        let since = restingSince(x: x, y: y, at: time)
        if isNear {
            isFaded = time - since < parkedAfter
            leftAt = nil
        } else if isFaded {
            let left = leftAt ?? time
            leftAt = left
            if time - left >= returnsAfter { (isFaded, leftAt) = (false, nil) }
        }
    }

    /// Nobody looks at the pointer while the shelf is closed. If it is still in the same place when the shelf opens
    /// again, it was there all along.
    public mutating func shelfClosed() {
        (isFaded, leftAt) = (false, nil)
    }

    private mutating func restingSince(x: Double, y: Double, at time: Double) -> Double {
        if let rest {
            let (dx, dy) = (x - rest.x, y - rest.y)
            if dx * dx + dy * dy <= trembles * trembles { return rest.since }
        }
        rest = Rest(x: x, y: y, since: time)
        return time
    }
}
