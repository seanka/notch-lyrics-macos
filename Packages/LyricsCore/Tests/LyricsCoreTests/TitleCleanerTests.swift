import Testing
@testable import LyricsCore

struct TitleCleanerTests {
    private func sameVersion(_ a: String, _ b: String) -> Bool {
        TitleCleaner.clean(a).key == TitleCleaner.clean(b).key
    }

    @Test(arguments: [
        "Love Story - Remastered", "Love Story - Remastered 2011", "Love Story - 2011 Remaster", "Love Story (2015 Remastered Version)",
        "Love Story (50th Anniversary Remaster)", "Love Story (feat. Paper Boat)", "Love Story [ft. Paper Boat & Lamp]", "Love Story feat. Paper Boat",
        "Love Story - From \"Mamma Mia!\"", "Love Story (From 'Mamma Mia!' Original Motion Picture Soundtrack)",
        "Love Story - Single Version", "love  story", "LOVE STORY!", "Lóve Störy",
    ])
    func harmlessEndingsAndSpellingAreIgnored(title: String) {
        #expect(sameVersion(title, "Love Story"))
    }

    @Test(arguments: [
        "Love Story (Taylor’s Version)", "Love Story - Live", "Love Story - Live / Remastered", "Love Story (Remix)", "Love Story (feat. Lamp) [Remix]",
        "Love Story - Acoustic", "Love Story (English Version)", "Love Story - US Album Version", "Love Story - Radio Edit",
        "Love Story (From The Live Concert)", "Love Story (Karaoke Version)", "Love Story - Pt. 2", "Love Story - 2020",
    ])
    func everythingElseIsAnotherVersion(title: String) {
        #expect(!sameVersion(title, "Love Story"))
        #expect(TitleCleaner.clean(title).songKey == TitleCleaner.clean("Love Story").songKey)
    }

    @Test(arguments: [
        ("Despacito - Remix", "Despacito (Remix)"), ("Despacito - Remix", "despacito [remix]"), ("Despacito - Remix", "Despacito Remix"),
        ("Love Story (Taylor’s Version)", "Love Story (Taylor's Version)"), ("Quiet Lamp - Acoustic", "Quiet Lamp (Acoustic Version)"),
        ("Hati-Hati di Jalan", "Hati‐Hati di Jalan"), ("(Sittin' On) The Dock", "Sittin' On The Dock"), ("Me & You", "Me and You"),
        ("ＡＢＣ", "abc"), ("ｱｲﾄﾞﾙ", "アイドル"), ("Song – Live", "Song (Live)"),
    ])
    func theSameVersionWrittenDifferently(a: String, b: String) {
        #expect(sameVersion(a, b))
    }

    @Test(arguments: [("ガラス", "カラス"), ("Idol", "アイドル"), ("Quiet Lamp", "Quiet Lamps"), ("...", "???")])
    func differentTitlesStayDifferent(a: String, b: String) {
        #expect(!sameVersion(a, b))
    }

    @Test(arguments: [
        ("The Winner Takes It All - From \"Mamma Mia!\"", "The Winner Takes It All"), ("Despacito - Remix", "Despacito Remix"),
        ("Love Story (Taylor’s Version)", "Love Story Taylor’s Version"), ("Die With A Smile - Acoustic", "Die With A Smile Acoustic"),
        ("Hati-Hati di Jalan", "Hati-Hati di Jalan"), ("アイドル", "アイドル"), ("(Remastered 2011)", "Remastered 2011"),
    ])
    func searchTitle(title: String, expected: String) {
        #expect(TitleCleaner.clean(title).searchText == expected)
    }

    // MARK: What is shown

    @Test(arguments: [
        ("Quiet Lamp - Remastered 2011", "Quiet Lamp"), ("Quiet Lamp (2015 Remastered Version)", "Quiet Lamp"), ("Quiet Lamp - Single Version", "Quiet Lamp"),
        ("Quiet Lamp (feat. Paper Boat)", "Quiet Lamp"), ("Quiet Lamp [ft. Paper Boat & Tide]", "Quiet Lamp"), ("Quiet Lamp feat. Paper Boat", "Quiet Lamp"),
        ("Quiet Lamp - From \"The Harbour\"", "Quiet Lamp"), ("Quiet Lamp (From The Harbour Soundtrack)", "Quiet Lamp"),
        ("静かな灯 (feat. 紙の船)", "静かな灯"), ("静かな灯（Remastered 2011）", "静かな灯"),
    ])
    func additionsAreNotShown(title: String, expected: String) {
        #expect(TitleCleaner.shown(title) == expected)
    }

    /// Exactly as Spotify writes it, with its brackets and dashes.
    @Test(arguments: [
        "Quiet Lamp - Live", "Quiet Lamp (Remix)", "Quiet Lamp - Acoustic", "Quiet Lamp (Paper’s Version)", "Quiet Lamp - Radio Edit", "Quiet Lamp - 2020",
        "Quiet Lamp - Live / Remastered 2011", "Quiet Lamp (Live at the Harbour)", "Quiet Lamp - Pt. 2", "(Holding) The Lamp", "Quiet-Lamp di Jalan",
        "Quiet Lamp (From Paris)", "No Small Feat of Mine", "Quiet Lamp (🪁)", "Quiet Lamp (…)", "(Remastered 2011)", "(Remastered) Quiet Lamp", "- Lamp -", "...", "🪁", "Quiet (Lamp", "Lamp) Quiet",
        "静かな灯", "โคมไฟเงียบ", "مصباح هادئ", "מנורה שקטה (Live)", "Quiet Lamp feat. Paper Boat Remix",
    ])
    func everythingElseIsShownAsWritten(title: String) {
        #expect(TitleCleaner.shown(title) == title)
    }

    @Test(arguments: [
        ("Quiet Lamp (feat. Paper Boat) - Live", "Quiet Lamp - Live"), ("Quiet Lamp (feat. Paper Boat) [Remix]", "Quiet Lamp [Remix]"),
        ("Quiet Lamp feat. Paper Boat - Acoustic", "Quiet Lamp - Acoustic"), ("Quiet Lamp - Remix - Remastered 2011", "Quiet Lamp - Remix"),
        ("Quiet Lamp (feat. Paper Boat) Part 2", "Quiet Lamp Part 2"), ("Quiet Lamp - Live (Remastered)", "Quiet Lamp - Live"),
        ("  Quiet\n Lamp ", "Quiet Lamp"),
    ])
    func theVersionStaysWhenAnAdditionGoes(title: String, expected: String) {
        #expect(TitleCleaner.shown(title) == expected)
    }

    @Test(arguments: [
        ("Eminem", "eminem", ArtistMatch.exact), ("The Dave Brubeck Quartet", "Dave Brubeck Quartet", .exact), ("Beyoncé", "Beyonce", .exact),
        ("Lady Gaga", "Lady Gaga & Bruno Mars", .oneOfSeveral), ("Lady Gaga", "Lady Gaga • Bruno Mars", .oneOfSeveral),
        ("Luis Fonsi", "Luis Fonsi feat. Daddy Yankee", .oneOfSeveral), ("Lady Gaga, Bruno Mars", "Lady Gaga", .oneOfSeveral),
        ("Simon & Garfunkel", "Simon and Garfunkel", .exact), ("Simon & Garfunkel", "Paper Boat, Simon & Garfunkel", .oneOfSeveral),
        ("IU", "아이유 (IU)", .oneOfSeveral), ("Lady Gaga", "Lady Gaga Tribute Band", .none), ("ABBA", "Meryl Streep", .none),
        ("The The", "The The", .exact),
    ])
    func artists(a: String, b: String, expected: ArtistMatch) {
        #expect(ArtistMatch(a, b) == expected)
        #expect(ArtistMatch(b, a) == expected)
    }

    @Test func letters() {
        #expect(Letters(of: "Quiet lamps, déjà vu") == .latin)
        #expect(Letters(of: "静かな窓 baby") == .other)
        #expect(Letters(of: "조용한 창문") == .other)
        #expect(Letters(of: "123 !") == .latin)
    }
}
