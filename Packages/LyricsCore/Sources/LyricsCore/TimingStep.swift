/// Moving the lyrics later or earlier than the song, by one press of a button.
public enum TimingStep {
    /// Large enough to be seen at once.
    public static let normal = 0.25
    /// For fine tuning, with the Option key.
    public static let fine = 0.05
    /// How far the lyrics can be moved on one sound output, and in one song.
    public static let farthestOnOutput = 1.0
    public static let farthestInSong = 30.0

    /// Counted in hundredths, so that the way back ends exactly where it began. Values from before are multiples of
    /// 0.05 or 0.1, so none of them is lost.
    public static func move(_ value: Double, by step: Double, upTo limit: Double) -> Double {
        min(max(((value + step) * 100).rounded() / 100, -limit), limit)
    }
}
