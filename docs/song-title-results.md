# Song title and artist: results

23 December 2026. **Built as version 0.7, on the branch `claude/song-title-8cd5bf`.** You had it installed the same day at 15:20, with the switch off.

![On the left a line being sung, on the right a break](song-title.png)

The picture comes from the app's own drawing code, with an invented song.

## What it does

- "Show Song Title" in the menu turns it on. It is **off** until you do.
- Title and artist stand in a small line above the lyrics. They change only when the song changes.
- While nothing is sung, the shelf no longer closes. It shrinks to the width of the notch, and only the title stays. That is before the first line, in long breaks and after the last line.
- It still closes when you pause (after 2 s), hide the lyrics, are in a call or lock the Mac. Songs without lyrics show nothing, as before.
- What is too long ends in "…". Nothing scrolls. "feat. …" and "Remastered 2011" are left out, "Live" and "Remix" stay.

## You asked: is the small shelf a good idea?

**Yes.** It looks like a slightly taller notch. The title is there for the whole song, not only while somebody sings. And the shelf shrinks instead of vanishing, which is calmer.

What it costs:

- In breaks, 20 pt under the notch stay covered, where nothing is covered today. That is the upper half of about two tabs in the middle of a browser. It fades when the pointer comes near, like the big shelf.
- There is room for about 32 characters. Longer titles are cut shorter in breaks than above the lyrics, and swap once when the shelf changes its size. Short ones do not move at all.
- One small movement more per song, when its lyrics arrive. If a song ends without singing, one more at the end.
- While lyrics are shown, the shelf is 11 pt higher.

## What was checked

| Checked | Result |
|---|---|
| Automatic tests | 360 pass: the 333 from before and 27 new ones |
| Switch off, compared with version 0.6 | 648 pictures, pixel by pixel: no difference |
| Title and lyrics belong to the same song | Yes, also after quick skips and with a song without lyrics in between |
| Japanese, Thai, Arabic, Hebrew, emoji, no artist, three text sizes, Reduce Motion, Increase Contrast | Tests, and I looked at pictures of each |
| The pointer, with the small shelf | It fades when the pointer is on the title or 5 pt below it, not when the pointer is where only the big shelf would be |
| Event log | Holds no titles and no artists |
| Signed build | Works, with the same signature as the installed version, so macOS should keep the Spotify permission |
| Installation, 15:20 | Version 0.7 is in Applications, the signature is valid, and your settings are the same as before. The app was closed before I started, and I did not open it. It has been running since 15:21, and you turned the title on. |

I broke 26 rules on purpose, one at a time. Four went unnoticed at first, because two safety nets covered the same case. I removed the spare ones. Now the tests notice every rule that is left.

## Processor use

**Ten minutes in the real app, with the title and the lit words on: 1.08%. That is over the limit of 0.5%.** Measured on 23 December from 15:51 to 16:01, in steps of 10 s, while you used the Mac. Only time with the Mac unlocked and Spotify playing counted. I fixed that rule before the test. All 60 steps counted.

| | Steps of 10 s | Processor use |
|---|---|---|
| All of it | 60 | **1.08%** |
| Quiet steps, 0.7% or less | 44 | 0.43% |
| Busy steps, up to 11.3% | 16 | 2.9%, which is 4.6 s of 6.5 s of work |

I split off the busy steps after seeing the numbers. So the 0.43% explains the result but does not replace it. With version 0.5 it was 0.80% in all and 0.47% in the quiet part.

**The title is not the cause of the busy steps.** It costs about 3 ms per song: 19.5 ms for a new song without it, 22.5 with it, over 20 invented songs, twice each. **What the cause is, I don't know.** In version 0.5 it was skipping songs and using the menu. The event log would show whether it is the same again, but I have not read it.

**With an invented song**, the app's own engine and the lit words on. Each number was measured once, over 29 s in lines and 16 s in a break.

| | Title off | Title on |
|---|---|---|
| While lines are sung | 0.26% | 0.25% |
| In a break | 0.08% | 0.17% |

In breaks it is more, because the app now watches the pointer there too. These numbers do not include the real Spotify, so they are lower than in the real app.

## What I could not check

- **How it looks at the real notch.** The pictures and tests use invented songs.
- **Whether you like it while you work.** Only you can tell.

## Worth knowing

- The title comes with the lyrics, not from a separate question to Spotify. So the two cannot belong to different songs, and no title is shown while the app is still looking for lyrics.
- The event log counts how often the lyrics open and close, as before. It does not count the small shelf.
- The way back is the switch. Version 0.6 is on the branch `claude/milestone-5-4374de`. Installing from there would bring it back.
