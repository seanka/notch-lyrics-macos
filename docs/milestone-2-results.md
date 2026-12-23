# Milestone 2: results

23 December 2026. Choosing the right lyrics is built and tested. **It is signed and open on your Mac** since 09:42 on 23 December, in place of the trial copy. A first try at 09:02 showed no lyrics: Lark was using the microphone, and the app hides lyrics then on purpose. You then confirmed that lyrics show at the notch in this version. "Wrong Lyrics" and the timing steps have not been confirmed on your screen yet.

## Where it stands

| Done when (from the plan) | State | How I know |
|---|---|---|
| The app lists which lyrics it chose for 50 of your songs, and why | Open | The list works. It needs your songs. |
| None of the 15 least certain is from another song or version | Open | Needs your ears |
| The share of your songs with lyrics is written down | Open | Needs your songs |
| The regression songs give the listed results | **Done** | Run against the real LRCLIB, table below |
| Your own five songs | Open | Not named yet |
| A song played before works with Wi-Fi off | **Done in tests** | A second start of the app with a network that always fails |
| Skipping ten songs sends no more than two requests | **Done in tests** | Two requests, both for the last song |

## Regression songs

Titles, albums and lengths come from Spotify's public pages. The 236.3 s "Love Story" is your own version, and 294.9 s is a made-up length to test the rule for longer records.

| Song | Record | First line | Result |
|---|---|---|---|
| Satu Bulan | 9264196 | 0.72 s | Word timing, unsure |
| Hati-Hati di Jalan | 2998875 | 13.28 s | Word timing. Its two timings agree. |
| The same, record 34314975 alone | 34314975 | 13.28 s | Word timing, unsure |
| Love Story, 235.3 s and 236.3 s | 8202 | 16.29 s | Word timing, unsure |
| Love Story (Taylor's Version) | 969264 | 16.15 s | Its own version |
| Despacito | 1017357 | 0.44 s | Word timing, unsure |
| Despacito, Remix | 5414907 | 9.44 s | Its own version |
| Die With A Smile | 11565091 | 3.56 s | Studio version |
| Die With A Smile, Acoustic | 14845356 | 3.33 s | Acoustic version |
| Die With A Smile, Instrumental Acoustic | none | | "Instrumental" |
| アイドル, single and album | 2116394, 3818936 | 0.87 s, 0.37 s | Japanese |
| Idol, with an English title | 2290905, then 8247669 | 0.55 s, 0.61 s | Latin letters first, Japanese after one press |
| The Winner Takes It All, 297.9 s | 1809348 | 31.93 s | Film version |
| The Winner Takes It All, 294.9 s | 27332023 | 32.18 s | Accepted, although 2.1 s longer. A record 3.1 s longer is accepted in an automatic test. |
| Rap God | 1022281 | 1.39 s | Complete, last line at 355 s |
| Take Five, 324 s and 328.8 s | 9195009, 9381499 | | "Instrumental" |

Volunteers change LRCLIB, so these can change. To run them again:

```bash
cd Packages/LyricsCore && LRCLIB_LIVE=1 swift test --filter RegressionTests
```

## What was checked

**Tests.** 176 automatic tests pass: the 91 from before and 85 new ones. 12 of them ask the real LRCLIB and run only on request. Every rule in the plan has one. I also broke 28 rules on purpose, one at a time, and the tests noticed all 28.

**A stand-in for Spotify.** The app's own engine and menu ran without a window, with real songs from the real LRCLIB. "Wrong Lyrics", the timing per song, hiding one song, going back, the online switch and clearing all did what they should. The event log held no title and no artist.

**A chart of 47 songs.** I had no list of yours, so I took a public Indonesian chart. All 47 got lyrics from a record with the right title, artist and version. 10 have two timings that disagree, and 11 have no word timing. Nobody listened to them, so this says nothing about whether the timing is right. Charts are also easier than what people really listen to.

**Two faults that real songs showed.** Both are fixed:

- Sung lyrics appeared for an instrumental, because someone had filed them under exactly that title.
- Choosing took up to 3.6 s of computing for "Rap God". It now takes about 0.4 s at worst and 0.1 s typically. The result is the same on 338 real records.

## Different from the plan

- The part that talks to LRCLIB and saves lyrics is in the package, not in the app, so it can be tested without a window or a signature.
- Four rules were added after looking at real records. They are in section 5 of the plan.
- Word timing counts before the exact album. The plan did not say which comes first.
- A version you chose, or whose timing you changed, is never replaced by an update.
- "Clear Saved Lyrics" keeps your corrections, unless you tick a box. They also name songs you played.
- The menu has two more items: "Back to the App's Choice" and "Show Lyrics for This Song".

## Known limits

- A Japanese or Korean song with an English title can start in Latin letters. One press fixes it, and the app remembers it for that artist.
- An artist written in another script does not match. If Spotify says "Kenshi Yonezu" and LRCLIB has only "米津玄師", nothing is shown.
- LRCLIB sends 20 records per search at most. For very common titles, the right one may not be among them.
- Endings such as "Radio Edit" or "Album Version" have to match. That is strict on purpose, and your 50 songs will show whether it is too strict.

## What only you can do

1. **Send 50 songs.** The easiest way: in Spotify, select them in a playlist, press Command-C and paste the links to me. A link to a public playlist also works. The app's log does not help here, because it holds no titles on purpose.
2. **Name about five songs that Dynamic Lyrics gets wrong**, and any that showed nothing or wrong lyrics during your trial.
3. **Try "Wrong Lyrics" and the timing steps** in the menu while a song plays. You have seen lyrics at the notch in this version, but not confirmed these two. The app runs from the build folder of this branch's worktree, so it disappears if that worktree is removed. Never run it together with the trial copy, because both draw at the notch.
4. Listen to the 15 songs the app is least sure of.

The list for step 1 comes from these two commands:

```bash
python3 scripts/songs-from-spotify.py links.txt > songs.tsv
```

```bash
swift run --package-path Packages/LyricsCore LyricsCheck songs.tsv
```
