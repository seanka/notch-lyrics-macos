# Milestone 5: results

23 December 2026. **The first extra is built: words light up as they are sung.** It is version 0.5, on the branch `claude/milestone-5-4374de`. You had it installed the same day at 12:45, with the switch off.

You started this before stop or go. If the answer on 30 December is stop, it may be thrown away. No other extra is started.

**Added later that day:** Earlier and Later move the lyrics at once. That is version 0.6, described [at the end](#earlier-and-later-version-06). You had it installed at 14:13. Everything up to there is about version 0.5.

## What it does

- In the current line, words that are not sung yet are 72% white. Each fades to full white in 0.18 s, at the moment it is sung. The next line stays as it was.
- "Highlight Words" in the menu turns it on. It is **off** until you do.
- Only with real word timing. A song that has times for lines only looks as before, and with the switch on the menu says so.
- With Reduce Motion it looks the same: whole words fade, and nothing sweeps across. With Increase Contrast, unsung words are 75% white.

**You chose the look by eye** from three, in a small window with an invented song at 16 pt:

| Look | Unsung words | |
|---|---|---|
| **Each word fades to white, with a soft contrast** | 72% white | **Your choice, and my recommendation** |
| The same with a stronger contrast | 50% white | A new line starts darker than the next line below it, which is 60% white |
| A light that sweeps through each word | 50% white | Moves almost all the time, and needs almost twice as many frames from macOS |

## Where it stands

| Done when (from the plan) | State | How I know |
|---|---|---|
| You picked the look by eye | **Done** | See above |
| With the switch off, the drawing is as in version 0.4 | **Done** | 160 moments compared pixel by pixel, at three text sizes, with Reduce Motion and with Increase Contrast: no difference |
| The light follows whatever happens to the song | **Done in tests** | Pause, resume, seek, a correction of 0.04 to 0.25 s, a changed delay, buffering and a song change, each in the middle of a line. Not yet with the real Spotify. |
| The words fit what you hear | Open | Only you can tell |
| At most 0.5% on average with the light on | **Met, by your decision** | 0.80% over 10 minutes. Without two bursts, which come from skipping songs and from the menu, 0.47%. See below |
| Installed | **Done** | Version 0.5 runs from Applications |
| You turned it on, and want to keep it on | Open | It is on, and you saw the words light up with the real Spotify. Keeping it is your decision |

## Processor use

**Ten minutes in the real app, with the light on: 0.80%. That is over the limit of 0.5%.** Measured on 23 December from 13:08 to 13:18, in steps of 10 s. Only time with the screen on, the Mac unlocked and Spotify playing counted. I fixed that rule before the test, and left nothing out.

| | Time | Processor use |
|---|---|---|
| All of it | 10 min 8 s | **0.80%** |
| First burst, 13:08:38 to 13:09:18 | 41 s | 3.1% |
| Second burst, 13:13:22 to 13:14:02 | 41 s | 2.8% |
| Everything else | 8 min 47 s | 0.47% |

I split off the bursts after seeing the numbers, so the 0.47% explains the result but does not replace it. Each burst took more than 1 s of processor time. The light needs about 0.1 ms per line, so it cannot be the cause by itself. With your permission I read the event log from 13:08 to 13:15. It shows what happened in both:

- **First burst: five songs in 36 s.** Each one was looked up, and three of them have no word timing. Looking up one song takes 0.03 to 0.09 s on a fast core of the processor, and 0.12 to 0.21 s on a slow one. The rest of the burst I did not measure separately.
- **Second burst: five timing steps for one song in 16 s.** They can only be made in the menu, and opening the menu costs about 0.1 s or more each time, as in milestone 3.

Neither comes from the light, and both cost the same with the switch off. Looking at the desktop you switch to costs 0.3 ms, so that is not it either.

A first try the same day does not count: the screen went off after 190 s. Until then it was 0.45%. With the screen off, the app used 0.01%.

**The light itself: next to nothing.** One line takes the app 0.19 ms without the light and 0.29 ms with it, over 600 lines each. While an invented song played, the measuring program used 0.05% without the light and 0.07% with it. On top of the 0.46% from milestone 3, that makes about 0.48%. The quiet parts of the real test fit that.

**macOS: a little more.** The window server draws what the app hands over. In four quiet moments, with a new line about every 3.5 s:

| | Window server, share of one core |
|---|---|
| Nothing moves | 5.7% |
| Lines without the light | 20.9% (15.5 to 23.8%) |
| Lines with the light | 22.6% (21.0 to 24.9%) |

So the light adds about 2 points, which is less than the differences between two runs without it. It was measured in a small window on the desktop, not at the notch.

Two things keep it low. Each phrase is one animation, handed over once, so the app does nothing while the words light up. And I limited the light to 30 frames a second: in a full line of 3 s, macOS then draws about 50 frames instead of 178. Between words it rests.

## What was checked

**Tests.** 308 automatic tests pass: the 248 from before and 60 new ones. I broke 27 rules on purpose, one at a time. At first the tests missed two of them, so I sharpened those tests. Now they notice all 27.

**Real records.** In the six regression songs of the plan that have word timing, all 365 lines can light up, whole or split. None of their 3,036 words has an end time, so the app never relies on one. I looked at counts only, never at the words.

**Difficult text.** Words that overlap, repeat or run backwards in time, Japanese and Thai without spaces, Hebrew from right to left, both directions in one line, emoji, and smaller text. If the words in a file do not add up to its line, that line stays as it is now.

**The installed copy.** Version 0.5 runs from Applications, signed by team `GHTUG2YU8H`. The app was quit in the normal way and was closed for 70 seconds. The switch was off then, and your text size and the other settings I looked at carried over. With the switch off it used 0.40% over 50 s. That is not the 10-minute test, and I did not check whether music was playing.

**Not checked after the installation:** what the log of the week holds since the restart, and how the shelf looks. I did not look at your screen.

## A fault I found on the way

While Spotify buffers, the app took the stand-still for a small seek, again and again. With whole lines you would hardly notice. With lit words, they would have flickered. Now it recognises buffering at the second reading, and the line and the light stand still.

**This is the one change that also applies with the switch off.** It is in version 0.5 only. I found it with a simulated player, not with the real Spotify.

## Only you can check

1. Do the words light up when you hear them? Take a few songs you know well. Word timing is confirmed by ear on three songs only, and the check with 50 of your songs is still open.
2. On your Bluetooth headphones, set Earlier or Later first. A wrong delay is easier to notice with words than with lines.
3. Does it disturb you while you work? It moves more than whole lines do.
4. Pause, skip and jump a few times.

## Worth knowing

- You noticed that many of your songs have no word timing. If the first match has none, the app already searches LRCLIB for another version that does. In a chart of 47 songs in milestone 2, 11 had none. Of the six songs in the log between 13:08 and 13:15, two had word timing, three had times for lines only, and one was not found. That is too few to say how it is for all your music.
- One of the two songs with word timing you moved 0.3 s earlier. So its words came too late for you at first. The timing of the sound output may be the reason, if other songs need the same.
- In very fast songs, words light up faster than 0.18 s apart. In Rap God that is more than half of them, so it looks more like a wave.
- After a correction under 0.25 s, a word that is lit stays lit. The light waits instead of going back.
- Versions 0.5 and 0.6 are on this branch only. Installing from the branch of milestone 4 would bring back version 0.4. That is also the way back, if you want it: quit the app, then run `scripts/install-app.sh` there.
- The preview window and the measuring programs are not in the repository.

## Earlier and Later, version 0.6

You asked for this because the buttons seemed to do nothing. They did move the lyrics, but only by 0.05 or 0.1 s, and the menu closed after every press. A small step was also hidden by the light, because a lit word never went dim again.

I understood your request like this: a press must have an effect you can see. The lyrics move, and their speed stays the same. **If you meant something else, tell me.**

### What it does now

- The menu has a row for **this song** and one for **your present headphones or speakers**: Earlier, the present value, Later, and an arrow back to zero.
- **Later** holds the lyrics back at once. Words that are not due yet go dim again, and the previous line comes back if it is still due. **Earlier** makes them jump ahead.
- One press moves **0.25 s**. With Option held it is 0.05 s. Holding the button repeats it. Settings works the same way.
- The menu stays open, so you can watch the lyrics while you press.
- While paused, a press shows the lyrics again for 2 s, so you see what it did.
- At the limit, 1 s for a sound output and 30 s for a song, the button is grey.
- Values you saved before stay exactly as they are.
- Keyboard: go to the row with up and down, then left, right, or 0 for zero. VoiceOver treats a row as one control that goes up and down.

I kept the proposed steps. In the invented song a word lasts 0.45 s, so 0.25 s visibly changes which words are lit. Most small corrections from Spotify's position are smaller than that, and they are still joined gently.

### What was checked

**Tests.** 333 automatic tests pass: the 308 from before and 25 new ones. They cover a press in both directions, in the middle of a line, across lines, while paused and at the limits, with the light on and off, and that small corrections from readings behave as before. I broke 21 rules on purpose, one at a time. Three went unnoticed at first. For the small steps in the app a test was missing, so I added it. The other two showed code that was not needed, so I made it simpler. Now the tests notice every rule that is left.

**The real menu**, opened by a separate program with the app's own code and an invented song, in a corner of the screen and not at the notch:

| Checked | Result |
|---|---|
| One press, holding for 1 s, back to zero | The menu stays open. Holding gave 5 steps in the first second. |
| Lines and light while the menu is open | They go on. Two line changes in 4 s, as the song has them. |
| Later, just after a new line has appeared | The previous line comes back at once, fully lit. The new one returns 0.25 s later, with its words dim. |
| Holding Later on the sound output | Stops at 1 s, and the button turns grey |
| Up, down, left, right, 0 and Escape | Work. On other items, left and right change nothing. |
| Opening it three times in a row | It shows the saved value each time |
| The buttons in the Settings window | Same steps, repeat while held, stop at 1 s |

**Processor use.** Opening the menu costs about 77 ms of work instead of 58 (middle of 11 openings each). Before, every press needed the menu opened again. Now one opening is enough for as many presses as you like, and holding a button for 1 s cost 44 ms, measured once. While the menu is open and nothing is pressed, the rows are not touched. A press changes only the number, and a button if it turns grey.

**The installation**, on 23 December at 14:13. The app was quit in the normal way and was closed for about 7 seconds. Version 0.6 runs from Applications, the signature is valid, and your settings are the same as before.

### What I could not check

- **Mouse clicks after the first opening.** macOS drops artificial clicks from the second opening of a menu on, even in a plain menu without any of the app's code. There I used the keyboard, and pressed the button from the program.
- **The Option key in the open menu.** Artificial events cannot hold it down. One test did move by 0.05 s once, which fits with Option being held on the keyboard at that moment. The tests no longer depend on it.
- **VoiceOver itself.** The tests check what the app tells it, not how it sounds.
- **Spotify, your headphones, and whether it does what you meant.** With a song playing, open the menu and press Later a few times.
