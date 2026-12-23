# Review before version 1.0.0

23 December 2026. I reviewed version 0.7 (commit `dfafa9d`): the design, the code, the tests, privacy, cost and what a release needs. Nothing was fixed, and this page is the only file I added.

## Verdict

**Not ready for 1.0.0 yet, but close.** I found nothing that shows the wrong song's lyrics, and no crash with ordinary data. The look matches the plan in every state I drew. Three things are missing:

1. **Your corrections can get lost in three ways.** Each one is rare, and each is a small fix. They break a promise of the plan, so they come first.
2. **The week is not over.** Whether the shelf covers too much of your browser is decided on 30 December, and most of the checklist is still open.
3. **The release itself:** version number, a short README with a list of changes, how to remove the app, and `main`, which still holds only the first plan.

How sure I am is marked at each finding:

- **Proven**: I made it happen, with the app's own code in a temporary copy and invented songs.
- **Read**: it follows from the code, and I did not make it happen.

## What became of it

Added later on 23 December. You asked for 1.1, 2.1, 2.3 and 3.1, for the version in the settings and for a README, and left the rest to me. Everything marked "done" is in version 0.8. **It has been installed since 23 December, 16:18.** The findings below describe version 0.7 and are unchanged.

| Finding | Decision | What was done, or why not |
|---|---|---|
| 1.1 Chosen lyrics forgotten | **Done**, you asked | The choice stays. Until LRCLIB has the record again, you see the app's own pick. The app asks again once a day. |
| 1.2 Earlier or Later lost | **Done** | My suggestion below was too weak. The check ends seconds after the song starts, so you usually press the button *after* the new version is saved. Better lyrics now wait until the song is over, and are dropped if you corrected the old ones. "Wrong Lyrics" had the same fault. |
| 1.3 Corrections not saved | **Done** | The menu says so, and the app tries again every minute. A test reads a file as version 0.8 writes it, so later versions cannot lose it. |
| 1.4 The week | **Open** | Only you can do it. |
| 1.5 The release | **Partly done** | README, list of changes, how to remove the app, and the right version for LRCLIB. The number is 0.8. It becomes 1.0.0 after your "go". `main` and a tag are your decision. |
| 2.1 Lookups while off | **Done**, you asked | Nothing is looked up while the switch is off. Spotify is read every 4 s instead of every second, because the settings show its state. |
| 2.2 A changed field at LRCLIB | **Done** | A damaged field no longer costs the whole record. |
| 2.3 No limits | **Done**, you asked | The four limits, and at most 2,000 lines per song. |
| 2.4 Processor in busy minutes | **Not changed** | A second measurement with the title on gave 1.08%, and 0.43% in the quiet part ([details](song-title-results.md#processor-use)). The short bursts remain, and their cause is still open. Find it before changing the code. |
| 3.1 Menu and settings | **Done**, you asked | Eight lines in the menu while a song plays instead of up to 17, everything else on three pages of the settings. I suggested waiting until after the week. You had 0.8 installed on the first day, so the week tests the new menu. |
| 3.2 Shortcuts | **Done** | Names for the special keys, and Control or Option is needed. A shortcut you already have goes on working. |
| 3.3 Other programs may look in | **Not now** | It changes the signature, and the Spotify permission depends on that. Not worth the risk during the week. Do it if others get the app. |
| 3.4 Plan and app differ | **Done** for the facts | The finished milestones stay in the plan for now. Moving them is tidying, not a fault. |
| 3.5 Installing | **Done** | The old version is never deleted if something fails. The certificate is unchanged. |
| 5 Improvements | **Not now** | New features after your "go". |
| 6 What to remove | **Done**, except the evidence for the week | That code goes after 30 December. |

Tests now: 280 for the logic, 12 of them with the real LRCLIB, and 104 for the app. All pass. At first, one app test failed now and then, because tests that run at the same time shared their settings. Now every test has its own. For that, the code handles your settings a little differently than the installed build of 0.8. This is the only difference between the two, and the app behaves the same. I put 13 of the old faults back into a copy, and the new tests noticed each one.

## 1. Must be fixed before 1.0.0

Something is in this group if your own work can disappear without a word, or if "1.0.0" would not be true without it.

### 1.1 Lyrics you chose are forgotten if LRCLIB once says "not there"

- **What you would notice:** you picked other lyrics with "Wrong Lyrics". Later you use "Clear Saved Lyrics" and keep your corrections. The next time the song plays, the app's own choice is back, for good.
- **When:** the saved lyrics are gone, and LRCLIB answers "not found" for the record you chose. One such answer is enough, also if the record is back a minute later.
- **Where:** `Packages/LyricsCore/Sources/LyricsLibrary/LyricsService.swift:222-231`. An answer of 400 counts as "not found" too (`LRCLIB.swift:98-101`).
- **How I know:** proven. The choice was deleted from the corrections file, and stayed deleted after LRCLIB was fine again.
- **Suggestion:** keep the choice, show the app's own pick for now, and ask for the chosen record again later.
- **Size and risk:** small, low risk.

### 1.2 Earlier or Later is lost if new lyrics arrive during the same play

- **What you would notice:** you move the lyrics of a song until they fit. The next time it plays, they are off again.
- **When:** the app checks a song again after 30 days (180 for the ones it is sure of). If you press the button during exactly that play, and LRCLIB has a better version by then, the new version is saved without your shift. The songs checked after 30 days are the ones with doubtful timing, so also the ones you are most likely to move. It cannot happen before late January.
- **Where:** `LyricsService.swift:154` looks at your shift only when the song starts. `:253-254` saves the new version without looking again. The shift belongs to the old version (`:375-377`).
- **How I know:** proven. The next play used the new version with no shift. The plan says: "A version you chose or whose timing you changed is never replaced."
- **Suggestion:** look at the corrections once more right before saving, and keep the old version if there is one.
- **Size and risk:** small, low risk.

### 1.3 If corrections cannot be saved or read, only the log is told

- **What you would notice:** nothing, until your corrections are gone after the next start.
- **When:** the disk is full, or the file is damaged. This Mac has about 7 GB free, and its disk was full once during this project.
- **Where:** `LyricsService.swift:386-392` (saving) and `:71-76` (reading). An unreadable file is put aside and kept, which is right, but nobody tells you.
- **How I know:** proven, with a folder that cannot be written: 1 correction before quitting, 0 after the restart. I did not fill a real disk. Also proven: if one field is missing in the file, all corrections count as unreadable. A later version that adds a field would cause exactly that.
- **Suggestion:** one line in the menu, as the event log already has (`StatusMenu.swift:71`), and another attempt a minute later. Also a test that reads a corrections file written by 1.0.0, so that no later version can lose it.
- **Size and risk:** small, low risk.

### 1.4 The week has to end first

- **What is open:** stop or go, Bluetooth headphones, real calls, full-screen apps, waking from sleep, and the 50 songs. Only you can do these.
- **Why it matters:** the real notch, the real Spotify and your own music are what the automatic tests cannot cover. If the answer on 30 December is "stop", 1.0.0 is not needed.
- **Settled now:** the plan still calls it open why version 0.6 was closed on 23 December (`PLAN.md:376`). **You quit it yourself.** The log shows a normal quit too, and there is no crash report. It does not count as a crash.

### 1.5 What makes it a release

- **Version number:** `project.yml:40` says 0.7. LRCLIB has been told "NotchLyrics/0.2" since version 0.2 (`LRCLIB.swift:125`). It should come from the app's own version, so that it cannot be forgotten again.
- **README and list of changes:** there are none. One page is enough: what it does, install, update, go back, remove.
- **Removing it** is written nowhere. It means: quit, turn off "Open at Login", delete the app, delete `~/Library/Application Support/NotchLyrics`, delete the settings (`defaults delete dev.notchlyrics.app`), and remove the Spotify permission in System Settings.
- **`main`** holds only the first plan. Everything else is on side branches, and there is no tag. Bringing it to `main` is your decision.
- **Size and risk:** small, no risk for the app.

## 2. Should be fixed

### 2.1 With "Show lyrics at the notch" off, the app goes on asking LRCLIB

- **What you would notice:** nothing, and that is the problem. The switch looks like "off", but the app still reads Spotify every second and sends the title, artist, album and length of each new song.
- **Where:** `App/Sources/Engine.swift:128-133` and `:365-371`. Neither looks at the switch.
- **How I know:** proven. With the switch off, a new song caused two requests to LRCLIB.
- **Suggestion:** no lookups while it is off. "Look Up New Songs Online" stops them today, but only if you think of it.
- **Size and risk:** small, low risk.

### 2.2 A small change at LRCLIB could stop all new lyrics

- **What you would notice:** "Could not reach the lyrics service" for every new song, although the service is fine.
- **Where:** `Packages/LyricsCore/Sources/LyricsCore/LyricsRecord.swift:2-13`. The app reads the field `hasWordSync` and never uses it. If LRCLIB changes its type, the whole record counts as unreadable.
- **How I know:** proven. With a number instead of true or false, every lookup failed. Songs that are already saved go on working.
- **Suggestion:** drop that field, and ignore a damaged field instead of the whole record. Only the number of the record has to be there.
- **Size and risk:** small, low risk.

### 2.3 There is no limit for what LRCLIB may send

- **What you would notice:** in ordinary use, nothing. Anybody can add lyrics to LRCLIB, though. A record made to do harm could close the app every time that song plays.
- **How I know:** proven, with invented data:

| Sent | Result |
|---|---|
| Lyrics file with 1,400 levels inside each other (1,200 are fine) | The app crashes, `BlockYAML.swift:36-90` |
| "Try again after: not a number" | The app crashes, `LRCLIB.swift:112-114` |
| One line of 10,000 characters | The app stands still for 1.1 s, `PhraseSplitter.swift:44-94` |
| A very large answer | Read: it is loaded completely, whatever its size, `LRCLIB.swift:32-39` |

- I do not know whether LRCLIB would accept such records. I did not try, because it is a public service.
- **Suggestion:** four limits: 5 MB per answer, 50 levels, 1,000 characters per line, and only real numbers as waiting time.
- **Size and risk:** small, low risk.

### 2.4 Processor use is over the limit in busy minutes

- **What you would notice:** probably nothing. The limit of the plan is 0.5% of one processor core on average.
- **How I know:** I watched the installed app for 10 minutes on 23 December from 15:37 to 15:47, in steps of 30 s, while you used the Mac as usual:

| | App |
|---|---|
| All 10 minutes | **1.19%** |
| The busiest 30 s | 4.70% |
| The last 4.5 minutes, without a burst | 0.49% |

- Version 0.5 looked the same: 0.80% in total, 0.47% without the bursts. You accepted that then. Skipping songs and using the menu caused the bursts that time.
- **What I do not know:** what caused them this time. I did not note whether music played or what you did. I also ran small commands of my own in the first 6 minutes, among them one short build. That can make the first part look worse.
- **Memory** grew from 63 to 86 MB in the first 6 minutes, then stayed almost the same. 10 minutes are too short to rule out a slow leak.
- **The drawing by macOS itself:** its window server used 11% on average in the last 4 minutes. That is everything on your screen together, so the shelf's share is less than that. In the first 6 minutes it was 28%, while Claude was writing in its own window. A real answer needs a comparison with the lyrics hidden.
- **Suggestion:** do not change the code yet. First repeat the test once while you listen without touching the app, and once with the lyrics hidden, 10 minutes each. If the quiet part stays under 0.5%, it is good enough for 1.0.0.
- **Size and risk:** 20 minutes of your time, no risk.

## 3. Could be improved

### 3.1 The menu holds too much, and settings are in two places

- **What you would notice:** the menu has up to 17 entries while a song plays. Highlight, title, online lookup, login, log and "Clear" are only in the menu. The notch switch and the shortcut are only in Settings. Text size and sound timing are in both.
- **Where:** `StatusMenu.swift:37-75`, `SettingsWindow.swift:60-85`.
- **How I know:** I had the app build both, and read them as somebody who sees them for the first time.
- **Suggestion:** keep in the menu what you need while a song plays: status, hide, wrong lyrics, the two timing rows, Settings, Quit. Move the rest to Settings.
- **Size and risk:** medium, low risk. Best after the week, so that the week tests one menu.

### 3.2 Shortcuts: wrong signs, and ⌘C is accepted

- **What you would notice:** a shortcut with F5 or an arrow key shows a box instead of the key's name in Settings. If you choose ⌘C by mistake, copying stops working in every app until you remove it.
- **Where:** `App/Sources/Shortcut.swift:15-28`.
- **How I know:** proven for the signs: macOS has no letter for them in its font. Proven that ⌘C is accepted. I did not try what happens to copying afterwards.
- **Suggestion:** names for the special keys, and Command alone is not enough.
- **Size and risk:** small, low risk.

### 3.3 Other programs may look into the app

- **What you would notice:** nothing. The installed app is signed as a test build (`get-task-allow`), and the extra protection of macOS is off (`project.yml:20`). A program you run could enter the app and use its permission to control Spotify.
- **How I know:** I read the signature of the installed app. A program that can do this already runs under your name and could do worse, so this is not urgent.
- **Suggestion:** change both for installed builds. Then check once that macOS keeps the Spotify permission.
- **Size and risk:** small. Medium risk, because the permission depends on the signature.

### 3.4 Where the plan and the app differ

- The plan promises a button to the right settings page in the menu when the permission is missing. It is in Settings, one click further (`SettingsWindow.swift:106-114`).
- Decision 18 says the repository has no remote. There is one on GitHub, and `main` was pushed there on 23 December at 15:32. It holds the first plan and the layout pictures, no code.
- `docs/song-title-results.md:32` says 360 tests pass. That includes the 12 that ask the real LRCLIB and are skipped in a normal run. So it is 348, and 12 on request.
- The plan has 524 lines and the results pages 713. For 1.0.0, move the finished milestones out of the plan. What stays: the decisions, how it works, and what is open.

### 3.5 Installing

- If moving the new app into place fails, and moving the old one back fails too, the clean-up deletes the old one (`scripts/install-app.sh:39-47`). Read, and very unlikely. Your settings and lyrics are not touched.
- The certificate is valid until 22 December 2027. After that you need a new one to build. If its name differs, macOS asks for the Spotify permission again. The app does not open Settings by itself then (`App/Sources/NotchLyricsApp.swift:25`): the lyrics stay away, and only the menu says why. I expect the installed app to go on running after that date, but I could not check it.

## 4. Leave as it is

- **The shelf.** I drew and looked at 72 pictures: 14, 16 and 18 pt, with highlight and title on and off, long lines, breaks, opening and closing, Reduce Motion, Increase Contrast, Japanese, Hebrew, Thai, emoji and very long titles. No line is cut off or out of place. Even the smallest, darkest text, the artist, has a contrast of 6.8 to 1. The usual minimum is 4.5.
- **Two lines in Reduce Motion lie on top of each other for a moment** while they change. That is how a soft change without movement looks. It takes a quarter of a second.
- **The rule that no line of another song is ever shown.** I looked for a way around it, with late answers, quick skips and settings changed in between, and found none.
- **Choosing lyrics strictly.** It is better to show nothing than the lyrics of another recording.
- **How saved lyrics are written:** one file per song, corrections apart from them, and never half a file.
- **The timing rows in the menu:** they work with the keyboard, and VoiceOver treats them as one control. I checked that in the code, not by ear.
- **Going back to an older version** is safe today. The saved files have not changed since version 0.2.
- **Tests:** all 360 pass: 270 for the logic, 12 of them against the real LRCLIB, and 90 for the app. They are strong on timing and song changes. They have gaps exactly where I found the faults: corrections together with a failing LRCLIB, data made to do harm, and the shortcut.

## 5. What to improve next

At most five, the most useful for you first. None is needed for 1.0.0.

| # | Improvement | Why for you | Cost |
|---|---|---|---|
| 1 | A switch for one line instead of two | The shelf would be 32 pt high instead of 54 at your text size. It would still cover tabs, but probably no longer the address bar. **The best answer if you are unsure on 30 December.** | Small to medium |
| 2 | Hide in apps you choose, such as your browser | For the case that the shelf bothers you in one app only | Medium |
| 3 | Say which app uses the microphone, and let you ignore it | "Hidden: microphone in use" leaves you guessing. The app already knows the name. | Small |
| 4 | "Look Again" for a song without lyrics | Today you can do nothing, and the app waits 1, 7 and then 30 days | Small |
| 5 | All settings in one place, see 3.1 | A short menu for every day | Medium |

## 6. What to remove

- **After the week:** the code that only collects evidence for the trial. It notes whether the shelf is listed in full-screen apps (`Engine.swift:469-478`, `IslandPanel.swift:28-42`), and it reads logs of the first versions (`EventLogs.swift:18-20`, `WeekSummary.swift:34, 75`).
- **"Save Event Log"** in the menu. The log has saved itself since version 0.4.
- **Unused code:** `lineIndex` and `otherTexts` (`SyncedLyrics.swift:20, 37`), used only by tests, `hasWordSync` (see 2.2) and `language` (`LyricsfileParser.swift:6`).
- **A misleading name:** `wasSeeking` in `Engine.swift:335` holds a position, not a yes or no.

## 7. Privacy

- LRCLIB gets the title, artist, album and length of a song, and "NotchLyrics/0.2". Nothing else leaves the Mac. 2.1 is the only surprise.
- Saved lyrics have no end date. They are a list of what you have played, and stay until you clear them. The log is deleted after 14 days. The plan says both.
- I searched the whole Git history: no secrets, no real lyrics, no paths with your name.

## 8. Only if others get the app or see the repository

Nothing here matters while the app is only on your Mac.

- The commits carry two of your email addresses, one from work. The plan names your Apple team. `main` is already on GitHub. I did not check who can see it.
- Other people could not open the app without a warning. That needs a paid certificate and Apple's check (notarization).
- There is no licence. LRCLIB asks apps for a link or an email address, which this app does not send. What LRCLIB and Spotify allow for a shared app is not checked.

## 9. What I could not check

**Only you can:**

- How the shelf feels over your real browser, all day
- Bluetooth headphones, a real call, full-screen apps and closing the lid
- Whether the words fit what you hear, and the 50 songs

**Not checked by me:**

- The real notch. I drew the shelf with the app's own code, but not on your screen.
- A disk that is really full. I used a folder that cannot be written instead.
- The first start with macOS's real permission question, and VoiceOver by ear.
- What the shelf alone costs macOS, and what caused the bursts, see 2.4.
