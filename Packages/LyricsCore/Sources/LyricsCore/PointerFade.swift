/// Fades the shelf out of the way of the pointer.
public struct PointerFade: Equatable, Sendable {
    /// Seconds between the pointer leaving and the lyrics coming back.
    public var returnsAfter = 0.4
    public private(set) var isFaded = false
    private var leftAt: Double?

    public init() {}

    public mutating func update(isNear: Bool, at time: Double) {
        if isNear {
            isFaded = true
            leftAt = nil
        } else if isFaded {
            let left = leftAt ?? time
            leftAt = left
            if time - left >= returnsAfter { self = PointerFade() }
        }
    }
}
