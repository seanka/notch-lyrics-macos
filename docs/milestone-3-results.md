# Milestone 3: results

23 December 2026. Version 0.3 is built, tested and signed. **It has not run on your screen yet**, and the 10-minute measurement is still to come.

You chose to build this during the trial, before the stop-or-go decision, because it is small and the processor use already affects the app you use.

## Where it stands

| Done when (from the plan) | State | How I know |
|---|---|---|
| At most 0.5% CPU over 10 minutes of playback | Open | 0.34% over 45 s, off screen. Needs 10 minutes on your screen. |
| After waking, the line is right or hidden within 2 s | **Done in tests** | Right after 2 to 4 ms with a stand-in for Spotify. Your Mac has not slept with it yet. |
| Movements by the music counted over 2 hours | Open | The counting works. It needs 2 hours of your listening. |

## Processor use

**The cause: the settings window went on working after you closed it.** It was laid out again with every reading of Spotify, although nobody could see it. In a 20 s sample of version 0.2, 155 of 166 working moments on the main thread belonged to that window.

| | Processor use |
|---|---|
| Version 0.2 on your Mac, three readings of 30 to 45 s | 1.4 to 1.5% |
| Of that, the closed settings window | about 0.9% |
| Version 0.3 off screen, 45 s, asking the real Spotify | 0.34% |
| The same with a stand-in for Spotify | 0.35% |
| Version 0.3 off screen with Spotify closed | 0.03% |

The off-screen runs pretended that a song was playing, because the real Spotify was paused. That both give the same number shows how rough 45 s is. Only the 10 minutes on your screen count.

What changed:

- The settings window is released when it closes, and while open it only follows what it shows.
- The pointer is still checked 10 times a second, with a timer that costs half as much.
- The microphone is still checked once a second, but only in apps that are using sound at that moment. Every 5 s, all apps are asked, as before. macOS announces when an app starts to use sound, but not when it starts to record. I tried that, so the app does not rely on it.

Every rate in section 5 of the plan is unchanged. Spotify is still read once a second with three questions.

## What else was built

| What | How it was checked |
|---|---|
| **Reduce Motion**: the shelf and the lines only fade | Automatic test: nothing but opacity is ever animated |
| **Increase Contrast**: the next line goes from 60% to 85% white | Automatic test |
| Both work at once when you change them in System Settings | Automatic test |
| **Sleep, lock, another user** | Automatic tests of the whole engine. The old line never shows, not even when Spotify answers slowly. |
| **Display changes** | Automatic tests: new resolution, notch gone and back, change during sleep |
| **Parked pointer**: lyrics return after 5 s, until the pointer moves | Automatic tests. Trembling by up to 2 pt does not count as moving. |
| **Counting movements** | Automatic tests, and a log written by the app itself |
| **Settings window behind others at launch** | It now stays above other windows until you click it. Not yet seen on screen. |

I also fixed two faults that nobody had noticed:

- If macOS had failed to announce an unlock, the lyrics would have stayed hidden until the next lock.
- While the Mac was locked, the app still asked macOS not to slow it down.

**Tests.** 213 automatic tests pass: the 176 from before and 37 new ones. 18 of the new ones test the app's own code, which had no tests until now. I broke 16 rules on purpose. The tests noticed 15. The 16th was a second safeguard for the settings window, which is released without it too.

```bash
swift test --package-path Packages/LyricsCore
```

```bash
./scripts/test-app.sh
```

## Counting movements

After at least 2 hours of music, choose "Save Event Log" in the menu, before you quit the app. Then:

```bash
swift run --package-path Packages/LyricsCore LogCheck ~/Library/Application\ Support/NotchLyrics/logs/*.jsonl
```

It counts what the music did. Pausing, skipping, calls and locking are listed apart. Logs of versions 0.1 and 0.2 work too, but they cannot tell a skip from the end of a song. The log still holds no titles and no lyrics.

## For you to decide

**The smallest text.** Very fast songs shrink some lines to about 7 pt, which is too small to read comfortably. I suggest 10 pt as the smallest size. The price: in those few lines the phrases would change faster than every 0.9 s, some after about half a second. I have not changed anything.

## What only you can do

1. Play music for 10 minutes, so that the processor use can be measured.
2. Say whether you can see the app's icon in the menu bar. If the notch hides it, a small window with the same controls is still to be built.
3. Listen for 2 hours, save the event log and count.
4. Close the lid or lock the Mac once while a song plays.
5. Turn on Reduce Motion once, under Accessibility in System Settings, and see whether you like it.
6. Leave the pointer on the lyrics for 5 seconds.

Still open from milestones 1 and 2: Bluetooth timing, clicking tabs under the shelf, full-screen apps, real calls, 50 songs, and stop or go.
