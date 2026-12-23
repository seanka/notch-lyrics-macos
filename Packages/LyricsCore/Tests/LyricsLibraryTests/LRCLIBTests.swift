import Foundation
import LyricsCore
import Testing
@testable import LyricsLibrary

struct LRCLIBTests {
    @Test func tellsOnlyTheSongAndTheNameOfTheApp() async throws {
        let fake = FakeWeb()
        let track = Track(id: "spotify:track:secret", title: "Me + You & Us", artist: "Lamp", album: "Boats", durationMS: 200_476)
        _ = try await fake.web().record(for: track)
        #expect(fake.asked == [.init(path: "get", query: ["track_name": "Me + You & Us", "artist_name": "Lamp", "album_name": "Boats", "duration": "200"])])
        #expect(fake.headers == [["User-Agent": "NotchLyrics/0.2"]])
        // A bare plus sign would arrive as a space.
        #expect(LRCLIB.request("get", ["track_name": "Me + You"]).url!.absoluteString.hasSuffix("track_name=Me%20%2B%20You"))
    }

    @Test func oneRequestAtATimeWithAPause() async throws {
        let fake = FakeWeb()
        fake.takes = .milliseconds(10)
        let web = fake.web(pause: .milliseconds(30))
        try await withThrowingTaskGroup { group in
            for number in 1...5 { group.addTask { _ = try await web.record(for: Song.track(number)) } }
            try await group.waitForAll()
        }
        #expect(fake.mostAtOnce == 1)
        #expect(fake.times.count == 5)
        for (earlier, later) in zip(fake.times, fake.times.dropFirst()) { #expect(later - earlier >= .milliseconds(40)) }
    }

    @Test(arguments: [429, 503])
    func waitsAsLongAsItIsTold(status: Int) async throws {
        let fake = FakeWeb()
        fake.busyAnswers = [(status, "1")]
        let web = fake.web()
        await #expect(throws: LRCLIB.Failure.self) { _ = try await web.record(for: Song.track()) }
        _ = try await web.record(for: Song.track())
        #expect(fake.times[1] - fake.times[0] >= .seconds(1))
    }

    @Test func sendsNothingDuringALongWait() async throws {
        let fake = FakeWeb()
        fake.busyAnswers = [(429, "600")]
        let web = fake.web()
        for _ in 0..<3 {
            await #expect { _ = try await web.record(for: Song.track()) } throws: { error in
                guard case LRCLIB.Failure.busy(let seconds) = error else { return false }
                return (590...780).contains(seconds)
            }
        }
        #expect(fake.asked.count == 1)
    }

    @Test func aMissingWaitCountsAsFiveSeconds() {
        let response = HTTPURLResponse(url: URL(string: "https://lrclib.net")!, statusCode: 429, httpVersion: nil, headerFields: nil)!
        #expect(LRCLIB.wait(in: response) == 5)
    }

    @Test func oneDamagedRecordDoesNotCostTheOthers() async throws {
        let web = LRCLIB(pause: .zero) { request in
            let body = #"[{"id": "nonsense"}, {"id": 7, "trackName": "Quiet Lamp", "albumName": null, "duration": null, "news": 1}]"#
            return (Data(body.utf8), HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }
        #expect(try await web.search(title: "Quiet Lamp", artist: "Lamp").map(\.id) == [7])
    }

    @Test func aQuestionLRCLIBCannotAnswerCountsAsNotFound() async throws {
        let fake = FakeWeb()
        fake.busyAnswers = [(400, nil)]
        #expect(try await fake.web().record(for: Song.track()) == nil)
    }

    @Test func sendsNothingWhileItIsNotAllowed() async {
        let fake = FakeWeb()
        let web = fake.web()
        await web.allow(false)
        await #expect(throws: LRCLIB.Failure.notAllowed) { _ = try await web.record(for: Song.track()) }
        #expect(fake.asked.isEmpty)
    }
}
