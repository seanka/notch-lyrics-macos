# Milestone 3: results

23 December 2026. Version 0.3 is built, tested and signed, and runs at your notch. While music plays, it stays under the processor limit. **With the menu and settings you used in the same 10 minutes, it does not.** You decide below whether that counts.

You chose to build this during the trial, before the stop-or-go decision, because it is small and the processor use already affects the app you use.

## Where it stands

| Done when (from the plan) | State | How I know |
|---|---|---|
| At most 0.5% CPU over 10 minutes of playback | **Missed as a whole, met without the menu** | 0.75% over the full 10 minutes. 0.46% over the 9 minutes of it without the menu. |
| After waking, the line is right or hidden within 2 s | **Done in tests** | Right after 2 to 4 ms with a stand-in for Spotify. Your Mac has not slept with it yet. |
| Movements by the music counted over 2 hours | Open | The counting works. It needs 2 hours of your listening. |

## Processor use

**The cause: the settings window went on working after you closed it.** It was laid out again with every reading of Spotify, although nobody could see it. In a 20 s sample of version 0.2, 155 of 166 working moments on the main thread belonged to that window.

| | Processor use |
|---|---|
| Version 0.2 on your Mac, three readings of 30 to 45 s | 1.4 to 1.5% |
| Of that, the closed settings window | about 0.9% |
| Version 0.3, first try, 10 minutes on your screen | 0.69% |
| Version 0.3 now, 10 minutes on your screen | 0.71% |
| Version 0.3 now, 10 minutes again | 0.75% |
| Of that, the 9 minutes without the menu | **0.46%** |
| Four minutes in a row without the menu or a new song | 0.39% |

What changed in the first try:

- The settings window is released when it closes, and while open it only follows what it shows.
- The pointer is still checked 10 times a second, with a timer that costs half as much.
- The microphone is still checked once a second, but only in apps that are using sound at that moment. Every 5 s, all apps are asked, as before. macOS announces when an app starts to use sound, but not when it starts to record. I tried that, so the app does not rely on it.

The first try missed the limit, so I looked again at what the app does while music plays. Two things stood out:

- **Opening the lyrics of a new song.** A search brings some twenty versions of the lyrics, and for each of them Swift translated the same search patterns again. Reading the time stamps is now about 25 times faster, and a new song costs less than half of what it did.
- **Three questions to Spotify every second**, each about 0.6 ms. Now it is two. The song is still checked before and after the position is read. "Before" is now the check at the end of the last reading, a second earlier.

### Why the total is still too high

The menu and the settings window. macOS notes when the menu is used, and nearly every burst falls on such a moment, in all three measurements:

- Opening the menu, or moving through it, costs about 0.1 s of processor time. That is an estimate, from the busiest half minutes.
- Opening the settings for 8 seconds cost about 1 s. That alone adds 0.17% to a 10-minute average.
- After the settings window closed, the app went straight back to 0.40%. In version 0.2 it stayed at 1.4%.

I have not looked for a way to make the menu cheaper. In a normal hour you open it rarely, and on a day of listening it hardly counts.

The 9 minutes leave out every 10 s in which the menu was used, or up to 3 s after. I chose that rule before the measurement ran. One costly stretch of 10 s is still in the 0.46%, because the menu simply stayed open then.

Every rate and limit in section 5 of the plan is unchanged.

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
| **Settings window behind others at launch** | It now stays above other windows until you click it. Checked on your screen: it opened in front of Safari. |

I also fixed three faults that nobody had noticed:

- If macOS had failed to announce an unlock, the lyrics would have stayed hidden until the next lock.
- While the Mac was locked, the app still asked macOS not to slow it down.
- Lyrics with time stamps in other digits, such as Arabic ones, would have crashed the app. Such lines are now skipped.

**Tests.** 221 automatic tests pass: the 176 from before and 45 new ones. 18 of the new ones test the app's own code, which had no tests until now. I broke 20 rules on purpose. The tests noticed 19. The other one was a second safeguard for the settings window, which is released without it too. The old and the new way of reading time stamps also gave the same result for 50,000 made-up files.

```bash
swift test --package-path Packages/LyricsCore
```

```bash
./scripts/test-app.sh
```

**Not built: the extra control window.** You can see the icon in the menu bar, so it is not needed.

## Counting movements

After at least 2 hours of music, choose "Save Event Log" in the menu, before you quit the app. Then:

```bash
swift run --package-path Packages/LyricsCore LogCheck ~/Library/Application\ Support/NotchLyrics/logs/*.jsonl
```

It counts what the music did. Pausing, skipping, calls and locking are listed apart. Logs of versions 0.1 and 0.2 work too, but they cannot tell a skip from the end of a song. The log still holds no titles and no lyrics.

## For you to decide

**Does the processor limit count as met?** I would say yes: the limit is there for the hours in which music plays and you do something else. I have not ticked it in the plan, because its words say "10 minutes of playback" and the full 10 minutes were over.

**The smallest text.** Very fast songs shrink some lines to about 7 pt, which is too small to read comfortably. I suggest 10 pt as the smallest size. The price: in those few lines the phrases would change faster than every 0.9 s, some after about half a second. I have not changed anything.

## What only you can do

The app was restarted at 10:44 on 23 December, so its event log starts there.

1. Listen for 2 hours, save the event log and count.
2. Close the lid or lock the Mac once while a song plays.
3. Turn on Reduce Motion once, under Accessibility in System Settings, and see whether you like it.
4. Leave the pointer on the lyrics for 5 seconds.

Still open from milestones 1 and 2: Bluetooth timing, clicking tabs under the shelf, full-screen apps, real calls, 50 songs, and stop or go.
