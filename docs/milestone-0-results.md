# Milestone 0: results

22 December 2026, on your MacBook with macOS 27. Two rounds with the test app in `Lab/`.

"You" marks what you judged by eye or ear. "Log" marks what the test app recorded. The log and your answers are in `~/Library/Application Support/NotchLyricsLab/`, outside the repository.

## Summary

| Question from the plan | Answer | Settled by | Status |
|---|---|---|---|
| Which look? | Moulded, with two lines | You | Answered |
| Five songs that Dynamic Lyrics gets wrong | None named yet | | **Open** |
| Which timing is right? | Word timing for Satu Bulan and Hati-Hati di Jalan. Neither for Love Story. | You | **Two of three** |
| Does Spotify announce pause and seek? | Pause yes, seek no | Log | Answered |
| Does the panel stay out of full-screen apps? | Not with the planned setting. With `.fullScreenNone` you did not see it, but the log has one miss. | You and log | **Nearly: confirm in milestone 1** |
| Does the permission prompt appear once and stay away? | Yes, through three rebuilds | You and log | Answered |
| Does Spotify's position include the Bluetooth delay? | Unknown, no headphones at hand | | **Not tested** |

## 1. The look

You compared the looks on your real screen with invented text and chose **Moulded**. You then asked for two lines instead of one. In the second round you switched between one and two lines on the real screen and kept two.

I read "two lines" as the current line in white and the next line below it, smaller and dimmed. When the song moves on, the next line slides up and becomes the current one.

Two lines make the shelf 48 pt high instead of 28. In a browser it covers the tabs and also the top of the address bar. That works against "staying out of the way", and it is what the milestone 1 trial has to judge.

## 2. Your five songs

Not named yet. Nothing in milestone 1 depends on them. Milestone 2 needs them.

## 3. Which timing is right

You listened on the built-in speakers. The app called the timings A and B and did not say which was which.

| Song | Line timing starts | Word timing starts | Your answer |
|---|---|---|---|
| Satu Bulan | 7.80 s | 0.72 s | Word timing |
| Hati-Hati di Jalan (record 34314975) | 31.26 s | 13.28 s | Word timing |
| Love Story (record 8202) | 17.44 s | 16.29 s | Neither. You picked word timing once along the way, then went back to neither. |

**Why Love Story probably failed.** Your version in Spotify is 236.3 s long. The record is for a 235 s version. LRCLIB also has 236 s records, and their word timing is different: the first line starts at 15.86 s, and over the whole song the lines come about 0.27 s earlier (median).

That is an explanation, not a result. I added the 236 s record to the test app for the second round, but no song was played in that round, so nobody has heard it.

**What it does show:** asked for the exact length of 236.266 s, LRCLIB still returned the 235 s record. An exact lookup can therefore return the wrong version, and the app has to compare lengths itself.

## 4. Pause and seek

Counted from the raw log of both rounds.

| Action | Announced by Spotify |
|---|---|
| Pause | 11 of 11 |
| Resume | 7 of 8 |
| Seek | 0 of 23 |
| Track change | 8 of 8 |

A seek is only noticed by the reading that happens once a second, plus about 0.1 s to confirm it. So the wrong line can stay for up to about 1.1 s.

The per-action list in `answers.json` is unreliable: the test app matched announcements to the wrong action when actions came quickly after each other. The table does not use it.

## 5. Full-screen apps

The plan expected the shelf to stay out of full-screen apps if `fullScreenAuxiliary` was left out. **That was wrong.** You saw it over full-screen Safari, and the log agrees.

In the second round you tried three other settings:

| Setting | Did you see the shelf over Safari? | Log: shelf on screen, per visit to Safari |
|---|---|---|
| `.fullScreenNone` | No | 1 of 4 |
| A lower window level | Yes | 2 of 3 |
| Hide when the menu bar is gone | Yes | 3 of 3 |

`.fullScreenNone` is the one to use. Its one miss came within a few seconds of changing the setting, and the shelf was gone on the next visit. The lower level had an odd result right after a change too. So a change may only take effect after a switch or two, which would not matter to an app that sets it once at launch. I have not tested that, so milestone 1 has to.

The third setting cannot work here: the menu bar's window was listed as on screen in all 10 visits to full-screen Safari.

**A possible fallback:** a window belonging to the Dock (layer 20) was listed on the desktop 9 of 9 times and in full screen 0 of 10 times. Only tried with Safari.

## 6. Permission

- For about 13 minutes the app read Spotify once a second without permission. No dialog appeared. It came only when you clicked the button, and you answered it.
- I then built and opened the app three more times. Each build had a different code signature hash, and each found the permission in place at launch. You confirmed that no dialog came back.
- The app is signed with your personal Apple Development certificate, team `GHTUG2YU8H`, valid until 22 December 2027.
- It did not need microphone, screen recording or Accessibility permission. It could still read whether the microphone is in use and where the pointer is. Whether the microphone check works in a real call is a milestone 1 question.

## 7. Bluetooth delay

**Not tested.** You had no headphones with you, and no taps were recorded.

What is at stake: macOS reports about 170 ms for your Bluetooth output. If Spotify's position does not allow for that, lyrics will run about 0.14 s earlier on headphones than on the speakers, on top of the 0.15 s lead they have on purpose.

To do it later, about 5 minutes: open the test app, go to **Headphone delay**, and follow the steps there with each pair you use.

## Also measured

| What | Result |
|---|---|
| Time per reading | about 17 ms typically, 25 ms or less in 95% (270 readings) |
| Prediction between readings | 0.7 to 2.9 ms off typically. Much more just after a seek or resume, until the next reading corrects it. |
| Line changes | 1.1 ms late typically, 1.2 ms at most (only 10 changes) |
| Parsers | 204 real LRCLIB records read without an error. All 11,511 lines and 55,600 words match an independent parser. |

Two surprises that milestone 1 has to handle:

- **Spotify sometimes looks closed when it is not.** Three times, a reading reported "not running" for about 1 second while Spotify was paused. Its process had been running since 13:54 the whole time. I could not reproduce it in 233 readings over 50 seconds, so the cause is unknown. One failed reading must not hide the lyrics or reset anything.
- **After a pause, the song continues about 0.3 s further than the position Spotify gave while paused.** The app has to take a fresh reading on resume and not continue from the paused position.

## Does milestone 1 change?

Yes, but not in size. It is still the same rough app and the same stop-or-go trial. The changes:

1. Two lines in the Moulded look, 48 pt high.
2. `.fullScreenNone` from launch, checked with Safari and one other app.
3. Seeks are found by the once-a-second reading only.
4. One failed reading is ignored, and every resume takes a fresh one.
5. The Bluetooth tap test comes first. Without it, the trial could blame the lyrics for a delay that is really the headphones.

For milestone 2, the lyrics lookup must also search when the record's length does not match Spotify's.

## What is left for you

- Headphone delay, before milestone 1's trial (about 5 minutes)
- Love Story, closer match, in the test app under **Which timing is right** (about 2 minutes)
- Your five songs, before milestone 2
