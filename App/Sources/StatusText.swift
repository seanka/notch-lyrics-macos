import LyricsCore

extension ShelfState.Display {
    /// What the menu says, in one line.
    var statusText: String {
        guard let reason else { return isOpen ? "Showing lyrics" : "Long break in the singing" }
        return switch reason {
        case .spotifyClosed: "Hidden: Spotify is closed"
        case .waitingForSpotify: "Waiting for Spotify"
        case .spotifySilent: "Hidden: Spotify does not answer"
        case .permissionNotAsked: "Hidden: not allowed to read Spotify yet"
        case .permissionDenied: "Hidden: reading Spotify is not allowed"
        case .away: "Hidden: screen locked"
        case .hiddenByUser: "Hidden by you"
        case .microphone: "Hidden: microphone in use"
        case .nothingPlaying: "Nothing is playing"
        case .notASong(.advert): "Hidden: advert"
        case .notASong(.podcast): "Hidden: podcast"
        case .notASong(.localFile): "Hidden: local file"
        case .notASong: "Hidden: not a song"
        case .paused: "Hidden: paused"
        case .positionUnknown: "Finding the place in the song"
        case .lookingUp: "Looking for lyrics"
        case .instrumental: "Instrumental"
        case .notSynced: "Only lyrics without times for this song"
        case .notFound: "No lyrics for this song"
        case .lookupFailed: "Could not reach the lyrics service"
        case .lookupsOff: "Not looked up: online lookup is off"
        case .hiddenForSong: "Hidden for this song by you"
        }
    }
}

/// "0.10 s later", for the settings per sound output and per song.
func delayText(_ seconds: Double, digits: Int = 2) -> String {
    if abs(seconds) < 0.001 { return "no shift" }
    return "\(abs(seconds).formatted(.number.precision(.fractionLength(digits)))) s \(seconds > 0 ? "later" : "earlier")"
}
