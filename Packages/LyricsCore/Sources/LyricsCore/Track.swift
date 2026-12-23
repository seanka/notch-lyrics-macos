/// What Spotify says about the item it is playing.
public struct Track: Codable, Equatable, Sendable {
    public enum Kind: String, Sendable {
        case song, advert, podcast, localFile, other

        /// Spotify's IDs look like `spotify:track:…`, `spotify:ad:…` or `spotify:episode:…`.
        public init(trackID: String) {
            let parts = trackID.split(separator: ":")
            self = switch parts.count > 1 ? parts[1] : "" {
            case "track": .song
            case "ad": .advert
            case "episode": .podcast
            case "local": .localFile
            default: .other
            }
        }
    }

    public var id: String
    public var title: String
    public var artist: String
    public var album: String
    public var durationMS: Int

    public init(id: String, title: String, artist: String, album: String, durationMS: Int) {
        self.id = id
        self.title = title
        self.artist = artist
        self.album = album
        self.durationMS = durationMS
    }
}
