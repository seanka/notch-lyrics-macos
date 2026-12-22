# Milestone 1: results

23 December 2026. The app is written and passes every check that needs no window at the notch. **It has not been opened yet**, so nothing here says how it looks or feels on your real screen. That is your trial.

## Where it stands

| Done when (from the plan) | State | How I know |
|---|---|---|
| Playback cases pass, and 10,000 random event orders never break the rule | **Done** | Automatic tests |
| A single failed reading never hides or resets the lyrics | **Done in tests** | Automatic tests, and a scripted player that looked closed for 1 s. Not yet seen with the real Spotify. |
| Ten songs follow along, line changes within 20 ms | Open | 19 of 19 changes were on time in the scripted run. No real song has been followed yet, because Spotify was paused. |
| Clicking tabs under the shelf | Open | Needs you |
| Staying out of full-screen apps | Open | The setting is made before the window first appears. Needs you. |
| Bluetooth setting | Open | Saving per output works. The value needs your ears. |
| Typing is never interrupted | Open | The window refuses keyboard focus. Not tried with the packaged app. |
| Quitting Spotify never relaunches it | Open | The app talks to the running process, not to the name. Not tried, because I don't control Spotify. |
| Hidden during real calls | Open | Needs you |

**The signed build is missing.** An earlier version built and was signed without a warning. The final version compiles, but signing it failed twice (`errSecInternalComponent`) while your screen was locked. macOS probably keeps the signing key locked then. The build has to be repeated once your Mac is unlocked, and the copy in `build/` must not be opened before that.

## What was checked

**Tests.** 89 tests pass. The random test runs 10,000 event orders and checks 128,699 displayed lines. I also broke the code on purpose in four places: keeping the old song's lyrics, accepting a late lookup, believing a single refusal, and not asking for a fresh position after sleep. The tests caught three at first. I added one for sleep, and now they catch all four.

**A scripted player.** The app's own code ran for 46 seconds against a stand-in for Spotify that seeks, pauses, resumes, looks closed for a second and changes song. The lyrics came from the real LRCLIB. I compared the line on the shelf with the right line about every 5 ms.

| Event | What the shelf did |
|---|---|
| Normal playback | The right line in 6,297 comparisons over 23 phrases, apart from the two moments below |
| Spotify looks closed for 1 s | Nothing changed |
| Seek | Wrong line for 0.55 s |
| Pause | Closed after about 3 s: up to 1 s to notice, then the planned 2 s |
| Resume | Back after 0.91 s |
| Next song | Noticed after 0.5 s, new lyrics 1.8 s later |

The stand-in announces nothing, so these are the slow cases. The real Spotify nearly always announces pauses, resumes and song changes, and the app then reads at once. It never announces seeks, so expect up to about 1 s there.

**Real Spotify.** One windowless run read the paused song, found its lyrics in 1.7 s and gave the right status, "Hidden: paused". Nothing was playing, so it says nothing about following a song.

**Drawing.** I rendered 19 moments of the shelf into image files: opening, first line, next line, change of song, closing. That showed three faults, all fixed:

- The whole shelf would have been upside down on your screen.
- The corners were ragged for a moment while opening.
- The dimmed line changed its size slightly after moving.

**Settings, menu and shortcut.** Checked without showing them: changing the text size in the middle of a song, saving the sound setting per output, registering the shortcut and pressing it, and the settings window in light and dark. One fault fixed: closing the window while recording a shortcut left the old one switched off.

**Lookup.** Blinding Lights, Hati-Hati di Jalan, Rap God and Die With A Smile were found. Take Five was recognised as instrumental. An invented song was not found, as it should be.

## Measured

| What | Result |
|---|---|
| Shelf height at 14, 16 and 18 pt | 48, 54 and 60 pt |
| Window | 416 by 106 pt. The plan said 400 by 86. The rest is room for the spring and for 18 pt text. |
| Working out the lines of one song | 1 to 21 ms |
| Checking the sound output and microphone | about 2 to 6 ms, 51 ms the first time |
| Rap God, the worst case | 83 extra phrases, 15 of them in smaller text. The smallest is about 7 pt, too small to read comfortably. Nothing is cut off. |

## Different from the plan

- Changes are handed to Core Animation 0.05 s early, not 0.5 s. A seek or skip then has less to undo.
- After a jump the app reads Spotify every 0.25 s for a second, then once a second again.
- "Show lyrics at the notch" is off at first, so the app cannot draw over Dynamic Lyrics by accident. While it is off, the settings window opens at launch.
- The permission window is part of the settings window.
- The test app from milestone 0 is removed. It is still in the Git history, last in commit `15fd9aa`.

## Not covered

- Playing on another device, where the position might jump around.
- Reduce Motion, Increase Contrast and a parked pointer, which belong to milestone 3.
- The microphone check has never seen a real recording. When I looked, no app was using the microphone, and it said so.

## What only you can do

In this order:

1. Turn off Dynamic Lyrics' island.
2. Open Notch Lyrics and allow the Spotify permission. macOS asks once more, because this is a new app to it.
3. Turn on "Show lyrics at the notch", then choose a text size and a shortcut.
4. **On day one, connect your Bluetooth headphones and adjust Earlier or Later under Sound until the lines fit. Do this before judging anything else.** Write down the value. Disconnect and reconnect once to see that it is still there, and check that the speakers kept their own.
5. Click a browser tab under the shelf 20 times, and drag one there.
6. Visit full-screen Safari and one other full-screen app, ten times in a row.
7. Make one real call in each call app you use, muted and unmuted.

Then use it for 2 to 3 working days. If something looks wrong, choose "Save Event Log" in the menu soon after. The log holds no song titles and no lyrics, and is saved in `~/Library/Application Support/NotchLyrics/logs/`.

**Stop or go.** The main question is whether the two-line shelf covers too much of your browser. Some songs will show nothing or the wrong lyrics, because search and strict matching come in milestone 2. Judge the strip, not the lyrics.
