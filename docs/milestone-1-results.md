# Milestone 1: results

23 December 2026. The app is written, signed and running, and passes every check that needs no window at the notch. **You have seen the lyrics at the notch, and they stay there while a song plays.** How it looks and feels in daily use is what your trial has to show.

## Where it stands

| Done when (from the plan) | State | How I know |
|---|---|---|
| Playback cases pass, and 10,000 random event orders never break the rule | **Done** | Automatic tests |
| A single failed reading never hides or resets the lyrics | **Done in tests** | Automatic tests, and a scripted player that looked closed for 1 s. Not yet seen with the real Spotify. |
| Ten songs follow along, line changes within 20 ms | Open | 19 of 19 changes were on time in the scripted run. No real song has been followed yet, because Spotify was paused. |
| Clicking tabs under the shelf | Open | Needs you |
| Staying out of full-screen apps | Open | The setting is made before the window first appears. Needs you. |
| Bluetooth setting | Open | Saving per output works. The value needs your ears. |
| Typing is never interrupted | Open | The packaged app took no focus at launch. Not tried yet with the shelf showing. |
| Quitting Spotify never relaunches it | **Nearly** | You quit and reopened Spotify yourself while the app was running, and it carried on with the new one. The app talks to the running process, not to the name. Leave Spotify closed for a minute once to be sure. |
| Hidden during real calls | Open | Needs you |

**The signed build.** It is signed with the fixed identity, and the signature is valid. Signing failed twice while your screen was locked, and once it waited for your password. Expect that dialog again after a rebuild, unless you chose "Always Allow".

**The first start.** The app ran as a background app, took no keyboard focus, and used about 0.7% CPU while idle. Its settings window opened behind the window in front, so it looked as if nothing had happened. My fix for that did not help at launch. Opening the app a second time brings the window to the front. Once lyrics are turned on, the app no longer opens this window at launch. The window also opened right under the notch. That is fixed, and it now opens in the middle.

## What was checked

**Tests.** 91 tests pass. The random test runs 10,000 event orders and checks 128,699 displayed lines. I also broke the code on purpose in four places: keeping the old song's lyrics, accepting a late lookup, believing a single refusal, and not asking for a fresh position after sleep. The tests caught three at first. I added one for sleep, and now they catch all four.

**A scripted player.** The app's own code ran for 46 seconds against a stand-in for Spotify that seeks, pauses, resumes, looks closed for a second and changes song. The lyrics came from the real LRCLIB. I compared the line on the shelf with the right line about every 5 ms.

| Event | What the shelf did |
|---|---|
| Normal playback | The right line in 6,380 comparisons over 23 phrases, apart from the two moments below |
| Spotify looks closed for 1 s | Nothing changed |
| Seek | Wrong line for 0.56 s |
| Pause | Closed after 2.4 s: 0.4 s to notice, then the planned 2 s |
| Resume | Back after 0.87 s |
| Next song | Noticed after 0.4 s, new lyrics 1.7 s later |

The stand-in announces nothing, so these are the slow cases. The real Spotify nearly always announces pauses, resumes and song changes, and the app then reads at once. It never announces seeks, so expect up to about 1 s there.

**Real Spotify.** One windowless run read the paused song, found its lyrics in 1.7 s and gave the right status, "Hidden: paused". Nothing was playing, so it says nothing about following a song.

**Drawing.** I rendered 19 moments of the shelf into image files: opening, first line, next line, change of song, closing. That showed three faults, all fixed:

- The whole shelf would have been upside down on your screen.
- The corners were ragged for a moment while opening.
- The dimmed line changed its size slightly after moving.

**Settings, menu and shortcut.** Checked without showing them: changing the text size in the middle of a song, saving the sound setting per output, registering the shortcut and pressing it, and the settings window in light and dark. One fault fixed: closing the window while recording a shortcut left the old one switched off.

**First fault on your screen: the shelf went away after a second.** `com.apple.CoreSpeech`, a part of macOS for Siri and speech recognition, was listening to the microphone in 12 of 12 checks, and my rule took that for a call. My earlier check ran while your Mac was locked and found no listener. The app now ignores this one program, and every other listener still hides the lyrics. With the fix, the same code kept your song's lyrics up for 20 s while `CoreSpeech` was listening. Dictation probably runs through the same program, so it may no longer hide the lyrics. The log still notes every listener.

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
- The microphone check has not seen a real call yet.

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
