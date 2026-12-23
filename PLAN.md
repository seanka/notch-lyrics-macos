# Notch Lyrics: implementation plan

Status, 23 December 2026: **your week of normal use has started.** Version 0.8 is in Applications, since 16:18 on the first day. The [checklist](#checklist-for-the-week) is in section 6, and the week ends on 30 December with stop or go. Milestones 0 to 3 are built and in use. What is still open in them is on the checklist. The first extra of milestone 5, words that light up as they are sung, is built and installed. In version 0.6, Earlier and Later move the lyrics at once. Version 0.7 adds the song title and the artist, off until you turn them on. Version 0.8 fixes what the [review before 1.0.0](docs/review-1.0.md) found, and the [list of changes](CHANGELOG.md) says what is new. Results: [0](docs/milestone-0-results.md), [1](docs/milestone-1-results.md), [2](docs/milestone-2-results.md), [3](docs/milestone-3-results.md), [4](docs/milestone-4-results.md), [5](docs/milestone-5-results.md), [song title](docs/song-title-results.md).

"Notch Lyrics" is a working name. Numbers marked *measured* were tested on your Mac today. Other numbers are simulations, estimates or design choices.

## 1. What we are building

A small background app that shows the current line of the song playing in Spotify, with the next line below it, in a black shape attached to the MacBook notch. No subscription, no Spotify login, no API key. For your own use on this Mac only.

It is meant to replace Dynamic Lyrics, the app you use now. Both draw at the notch, so only one can be on at a time.

Lyrics come from LRCLIB, a free database run by volunteers.

Left out of version 1: album art, playback buttons, themes, unsynced lyrics, other music players and external displays. The song title was on this list too, until you asked for it on 23 December. It is now an extra with its own switch, see [milestone 5](#third-extra-song-title-and-artist).

This replaces something I suggested earlier: album art, and an island that expands when you hover. Expanding when you hover over the lyrics would block the tab underneath. Expanding only over the notch itself is possible, but I left it out to keep version 1 small. Tell me if you want it.

## 2. Decisions

### What you decided

| # | Question | Your answer | What it changes |
|---|---|---|---|
| 1 | Where the line goes | A, a shelf below the menu bar | Layout in section 4 |
| 2 | Words lighting up as they are sung | Whole lines first, words later | Words are the first extra in milestone 5. Word timing is saved from the start. |
| 3 | What you use most days | Bluetooth headphones | You adjust the sound delay by ear in milestone 1, once per pair of headphones. Full-screen apps, external monitors and playback on other devices get no work in version 1. |
| 4 | What must be better than Dynamic Lyrics | Accuracy, staying out of the way, look and feel | The three goals below |
| 4a | Look, chosen on your screen in milestone 0 | Moulded | Curved inner corners, soft spring when it opens and closes |
| 4b | One line or two, chosen on your screen in milestone 0 | Two: the current line and the next one, dimmed | The shelf is 48 pt high instead of 28, so it covers more of the window below |
| 4c | Very small text in fast songs, asked on 23 December | Never below 10 pt, and a shelf up to 440 pt wide instead of 400 | A few phrases change faster than every 0.9 s. Songs with long lines cover 20 pt more on each side. |
| 4d | Whether the app saves its event log by itself, asked on 23 December | Yes | Once a minute, only on this Mac, deleted after 14 days. The settings turn it off. |
| 4e | How words light up, chosen by eye on 23 December | Each word fades to white, with a soft contrast | Unsung words are 72% white, brighter than the next line. You turned down a stronger contrast (50%) and a light that sweeps through each word. |
| 4f | Earlier and Later, asked for on 23 December because a press seemed to do nothing | A press must have an effect you can see | One press moves the lyrics 0.25 s, at once, also in the middle of a line and while paused. The menu stays open for it. How I understood it: the lyrics move, their speed stays the same. |
| 4g | Song title and artist, asked for on 23 December, chosen by eye from four looks | A small line in the middle, above the lyrics. While nothing is sung, the shelf does not close but shrinks to the width of the notch and keeps the title. | The shelf is 11 pt higher, and 20 pt stay covered in breaks. Off until you turn it on. |

### What "better" means

| Goal | How we will know |
|---|---|
| **Lyrics accuracy** | You name about five songs that Dynamic Lyrics gets wrong or can't find. Each one is right here, or shows nothing with a reason. They join the regression songs in section 8. |
| **Staying out of the way** | The stop-or-go trial in milestone 1, and the movement count in milestone 3. |
| **Look and feel** | You picked from three looks on your real screen in milestone 0, not from a description. |

### The look: Moulded

Curved inner corners, so the shelf looks as if it grows out of the notch, with a soft spring when it opens and closes. System typeface. The looks you turned down were Quiet (square inner corners, crossfade only) and Editorial (the moulded shape with a rounded or serif typeface).

### I will use these defaults unless you object

| # | Topic | Default |
|---|---|---|
| 5 | Calls and screen sharing | Hide automatically while any app uses the microphone. Voice chat would hide lyrics too. macOS's own speech recognition does not count, because on your Mac it listens all the time. So dictation may not hide them. Sharing your screen without a microphone is not detected, so use the shortcut first. Not yet tested in a real call. |
| 6 | Full-screen apps | Hidden in version 1, with the window setting `.fullScreenNone` |
| 7 | Song without synced lyrics | Nothing at the notch. The menu bar icon says why. |
| 8 | Not sure the timing is right | Show the best guess, mark it "unsure" in the menu, one click switches to the other timing |
| 9 | Japanese, Korean and similar songs | Original script. Tell me if you prefer Latin letters. If Spotify shows only English names, the app cannot tell. Press "Wrong lyrics" once and it remembers your choice for that artist. |
| 10 | Word timing exists only in the wrong language | Show the right language, without word highlighting |
| 11 | Live, remix, acoustic and cover versions | Strict: show nothing rather than the studio version's lyrics |
| 12 | Text size | 14 pt to start. You choose between 14, 16 and 18 by eye in milestone 1. |
| 13 | Show/hide shortcut | One global shortcut, chosen by you in milestone 1 |
| 14 | What LRCLIB is told about the app | Name and version. They also ask for a link or email, so this does not fully meet their request. I will not send your email. |
| 15 | Listening history | Saved lyrics amount to a list of songs you played, kept only on this Mac. The settings can clear it, and can stop online lookups. While "Show lyrics at the notch" is off, nothing is looked up either. The event log has no titles, but the record numbers in it can be looked up, so it is a history too. |
| 16 | Signing identity | macOS remembers the Spotify permission only if every build is signed by the same identity. Settled in milestone 0: your personal Apple Development certificate, team `GHTUG2YU8H`, valid until 22 December 2027. |
| 17 | macOS version | Only macOS 27, the version you run |
| 18 | Source control | A Git repository on this Mac. There is one on GitHub too, which will be public. `main` is there since 23 December and holds only the first plan. Nothing is pushed without your word. |

### Only your ears can settle this

LRCLIB can store two different timings for the same song. *Measured:* on "Satu Bulan" they are 7.3 s apart, on "Love Story" 1.25 s. I can detect the disagreement but not hear which one is right.

You listened in milestone 0, and word timing won on all three songs. "Love Story" took two rounds: you first said neither timing was right, then picked the same word timing over that of another record.

## 3. Where I would push back

1. **The strip is the real risk, not the code.** In simulation the shape is open for about 80% of a song, whatever the rules for closing it. Several of your windows are maximised, so it will sit over the middle of the tab bar. With two lines it also covers the top of the address bar. Fading when the pointer comes near fixes clicking a tab, but not glancing at one. So milestone 1 is a rough version you use for real work, and we stop there if the strip annoys you more than the lyrics please you.
2. **Movement is what gets apps like this deleted.** Resizing the shape for each line caused about 530 movements per hour of music in simulation. One width per song, closing only in long breaks, brought that down to about 80.
3. **Finding lyrics is easy. Finding the right ones is not.** The database holds junk entries 3 seconds long, English words filed under a Japanese song, and different recordings of the same length. Most of the lyrics work goes into rejecting bad matches.
4. **Some songs will show nothing.** *Measured:* 21 of 24 mostly well-known songs had synced lyrics, and the other 3 were instrumentals. That is before the stricter checks in section 5. Expect fewer for less-known artists.
5. **"No subscription" still means two dependencies.** One is a volunteer-run lyrics service, the other is Spotify's old AppleScript support. Songs you have already played would survive losing the first. Nothing survives losing the second.
6. **It will sometimes be wrong.** The app can check title, artist and length, but not whether a volunteer typed or timed a line correctly. The answer is a quick "Wrong lyrics" menu item, not cleverer code.

## 4. The design

![Three layout options, to scale](docs/island-options.svg)

The drawing is from before milestone 0 and shows A with one line.

### Why not B or C

**B** looks more like one object. But it covers the menu bar on both sides of the notch, 90 pt on each side at full width, so it hides the last menus in apps that have many. Xcode is one.

**C** covers no window, but there is no room for it. *Measured:* your status icons start about 147 to 185 pt right of the notch, and our own icon takes about 38 of that. A typical 24-character line needs about 170 pt plus padding. Splitting lines into short phrases would make them fit, but the text would then change every second or two. On the left, app menus vary, and seeing where they end needs the powerful Accessibility permission.

### Layout

- The top 38 pt keep the exact outline of the notch (220 pt wide). No menu or icon is ever covered.
- The shelf hangs below it, 48 pt high, bottom corners rounded at 14 pt, inner corners curved.
- One width per song, set by its widest line, from 220 to 440 pt. *Measured:* 3 of 12 songs reach 440 at a text size of 14 pt, and 8 of 12 at 16.
- Two lines of text, centred, 18 pt of padding on each side. The current line is 14 pt semibold, white on black. The next line sits below it at 86% of the size and 60% white.
- The second row shows whatever comes next: the next phrase if the current line is split, otherwise the next line. It is empty after the last line.
- A line that does not fit is shown as two or more phrases in turn. It never scrolls. Phrases change at word times when known, otherwise in proportion to their length, and each stays at least 0.9 s. A line too fast for that gets smaller text, down to 10 pt. If that is not enough either, its phrases change faster, but not under 0.5 s. *Measured:* in 397 records nothing was smaller than 10 pt, and the quickest phrase stayed 0.72 s.
- The maximum width stays the same at every text size, so larger text means more split lines. The shelf is 48 pt high at 14 pt, 54 at 16 and 60 at 18. *Measured* on 12 well-known songs: 0.3% of lines at 14 pt, 5% at 16 and 12% at 18. With the 400 pt of before it was 5, 12 and 22%.
- All positions are read from macOS at launch and when displays change. None are fixed in the code.

With "Show Song Title" on:

- Title and artist stand in one row above the lyrics, centred, 10 pt semibold (11 at a text size of 18). The title is 60% white, the artist 50%. They change only with the song.
- The shelf is 59, 65 or 72 pt high instead of 48, 54 or 60. Its width and the way lines are split stay the same.
- While nothing is sung, only the title is left: 220 pt wide, exactly like the notch, and 20 pt high (22 at a text size of 18).
- What does not fit ends in "…", for the title and the artist separately. Nothing scrolls. Notes like "feat. …" or "Remastered 2011" are left out. "Live", "Remix" and everything the app is not sure about stay.

### Behaviour

| Situation | What you see |
|---|---|
| Line being sung | The line, appearing about 0.15 s early. The next line slides up into its place in 0.24 s. |
| Line being sung, with "Highlight Words" on | Words that are not sung yet are 72% white. Each fades to full white in 0.18 s, at its real time and not early. Only with word timing. Other lines look as before. |
| Short break | The last line stays, with the next one below it |
| Long break (8 s or more, see section 5) | The shelf closes, then reopens 0.6 s before the next line |
| Nothing is sung, with "Show Song Title" on | Before the first line, in long breaks and after the last line, the shelf shrinks to the title instead of closing. It widens again when it would otherwise open. |
| Skip to another song | The old line, and the old title, disappear as soon as the app notices. Spotify announces track changes, so this is normally immediate, and about 1 s at worst. |
| Seek within a song | The correct line, without animation, within about 1 s. Spotify does not announce seeks, so this cannot be faster without reading more often. |
| Paused | The line stays 2 s, then the shelf closes |
| You press Later | The lyrics are held back at once. Words that are not due yet go dim again, and the previous line comes back if it is still due. |
| You press Earlier | The lyrics jump ahead at once, by words or to the next line |
| You press either while paused | The same, and the shelf shows the lyrics again for 2 s |
| Pointer comes within 8 pt, or drags something there | Fades out fully in 0.12 s, returns 0.4 s after the pointer leaves |
| Pointer left there for 5 s | Lyrics return until the pointer moves again, by more than 2 pt |
| Any app uses the microphone, except macOS's own speech recognition | Hidden, returns 5 s after it stops |
| Full-screen app in front | Hidden in version 1 |
| Ad, podcast, local file, instrumental, no lyrics | Hidden, with the reason in the menu |
| Spotify does not answer, or briefly looks closed | The line continues for up to 5 s, then hides. The menu says so. |
| Spotify is buffering | The line stays and does not advance |
| Playing on another device | Not tested in version 1. If the position jumps around, hidden with the reason. |
| Permission refused or removed | Hidden. The menu says so, and the settings have a button to the right page of System Settings. |
| Spotify closed, Mac asleep or locked | Hidden, and the app stops checking |
| Reduce Motion is on | Fades only, nothing slides, and the shelf does not grow or shrink |
| Increase Contrast is on | The next line is 85% white instead of 60%, and unsung words are 75% instead of 72%. The song title is 85% instead of 60%, the artist 75% instead of 50%. |

### Menu bar icon

- Status in words, for example "Hidden: microphone in use" or "No synced lyrics for this song"
- Show or hide lyrics
- Wrong lyrics
- Move the lyrics: one row for this song and one for the present headphones or speakers, each saved on its own. A row has Earlier, the present value, Later, and an arrow back to zero.
  - One press moves 0.25 s, or 0.05 s with Option held. Holding the button repeats it. The menu stays open.
  - At the limit, 30 s for a song and 1 s for a sound output, the button is grey.
  - With the keyboard: up and down to the row, then left for Earlier, right for Later, 0 for zero. VoiceOver treats a row as one control that goes up and down.
- A line if your corrections cannot be saved or read
- Settings
- Quit

While "Show lyrics at the notch" is off, the menu says only that, with Settings and Quit.

### Settings

Since version 0.8, everything you choose once is here and not in the menu, on three pages:

- **General:** show lyrics at the notch, the Spotify permission, the shortcut, open at login, and the version. "Open at login" shows what macOS says, and works only for the copy in Applications.
- **Lyrics:** text size, highlight words, song title, and Earlier and Later for the present headphones or speakers. Highlight and title are off until you turn them on.
- **Privacy:** look up new songs online, clear saved lyrics, and the event log.

A new shortcut needs Control or Option. Command alone is refused, because ⌘C as a shortcut would stop copying in every app.

A crowded menu bar can hide this icon behind the notch. The shortcut still works. On your Mac the icon is visible, so the small window planned for milestone 3 was not built.

## 5. How it works

### Parts

```
notch-lyrics/
  PLAN.md
  project.yml                 xcodegen project, Swift 6 mode, fixed signing identity
  Packages/LyricsCore/        tested without a window or a signature
   LyricsCore                 logic only: no windows, no network, no files
    PlaybackState             what is playing, and what to do when that changes
    SongCheck                 makes sure a position belongs to the song it is reported for
    PlaybackClock             predicts the position between readings
    SungWord, Highlight       which words a phrase has, and how the light on them moves
    TimingStep                how far one press of Earlier or Later goes, and where it ends
    LineSchedule              which line now, when the next change is due
    LRCParser                 line-timed lyrics
    LyricsfileParser          word-timed lyrics (LRCLIB's own format)
    TitleCleaner, RecordPicker
    PhraseSplitter
    PointerFade, Presence     when the pointer is in the way, and when nobody is there
    MovementCount             how often the music moved the shelf, from the event log
    EventLogs, WeekSummary    put the log files of a week together, and sum them up
   LyricsLibrary              network and files
    LRCLIB, LyricsService     talk to LRCLIB, and decide when to ask
    LyricsStore               saved lyrics, and your corrections in a separate file
   LyricsCheck                a command that lists the lyrics chosen for a list of songs, and why
   LogCheck                   a command that sums up the event logs of a week
  App/
    SpotifyReader             asks Spotify what is playing
    SystemWatcher             sleep, lock, displays, sound output, microphone in use
    Engine                    connects the parts and hands each change over on time
    IslandPanel, IslandView   the window and the drawing
    WordLight                 dims the words of the current line until they are sung
    SongTitle                 fits title and artist into one row
    SettingsWindow            also asks for the Spotify permission
    StatusMenu, Shortcut, LoginItem
    TimingRow                 Earlier and Later in the menu, which stays open for them
    EventLog                  adds events to a file once a minute
    Tests                     the app's own code, without a window, Spotify or the network
  scripts/
    install-app.sh            builds, signs and puts the app into Applications
```

No third-party packages. No sandbox, because the app is not distributed. xcodegen signs with no fixed identity and uses Swift 5 unless told otherwise, so `project.yml` must set the identity, team, bundle ID and Swift 6.

The rule that keeps it reliable: LyricsCore takes an event and a time, and returns what to show. It has no clock, window or network of its own, so a fault seen in daily use can be saved and replayed as a test.

### Reading Spotify

- Raw Apple Events go to the running Spotify process from a background queue, once a second. Addressing the process instead of the app name means our app cannot relaunch Spotify by accident. *Measured:* 2 to 30 ms per reading, depending on conditions. Plan for 30.
- State and position come from one reading. The track ID is read before and after, and the reading is dropped if it changed. "Before" can be the end of the previous reading if that is at most 2 s old, which saves one question a second. A position reading that took longer than 50 ms is ignored.
- Between readings the app predicts the position. *Measured:* off by 1.4 ms typically, and by no more than 4 ms in 95% of readings.
- Compared with the prediction, a difference under 40 ms is ignored, 40 to 250 ms is corrected silently, and 250 ms or more is confirmed by a second reading and treated as a seek.
- Spotify's own change notifications only trigger an earlier reading. Nothing depends on them. *Measured:* they arrive on track changes (10 of 10), pauses (14 of 14) and resumes (9 of 10), but never on a seek (0 of 27).
- After a resume, the app takes a fresh reading before it moves on. *Measured:* the song continues about 0.3 s further than the position Spotify gave while paused.
- If two quick readings in a row give the same position, Spotify is buffering. Until version 0.4 the app took that for a small seek, again and again, so in simulation the position moved back and forth by up to 0.4 s. While Spotify buffers, the app reads four times a second.
- One failed reading changes nothing on screen. *Measured:* three times, Spotify looked closed for about 1 s while it was running. Cause unknown. Spotify counts as closed only when macOS reports that its process ended, or after 5 s without an answer.
- The sound output and the microphone are checked once a second, right after a reading, because the processor is awake then. Only apps that use sound at that moment are asked whether they are recording. Every 5 s all of them are asked. *Measured:* macOS announces when an app starts to use sound, but not when it starts to record.
- Every lookup remembers which song it was for. A result that arrives after the song has changed is saved but never shown.

### Window and pointer

- One transparent window, 456 by 117 pt, that never changes size, ignores all clicks and never takes keyboard focus. *Measured:* a packaged test app did not take focus.
- It sits at menu bar level plus 3 and joins all desktops. It uses `.fullScreenNone` to stay out of full-screen apps, set once at launch. Leaving out `fullScreenAuxiliary`, the original plan, was not enough: the shelf stayed visible over Safari. With `.fullScreenNone` you did not see it, but the log has one miss in four, right after the setting was changed. Milestone 1 confirms it. Possible fallback: a Dock window at layer 20 was listed on the desktop 9 of 9 times and never in full screen (0 of 10).
- While the shelf is visible, also the small one with only the title, the app reads the pointer position 10 times a second. Listening for mouse movement would miss drags.
- The settings window is released when it closes. *Measured:* closed but kept, it used about 0.9% CPU, more than everything else together.
- While music plays, the app asks macOS not to slow it down (App Nap), without keeping the Mac awake.

### Drawing on time

Each line is handed to Core Animation 0.05 s early with an exact start time, so a seek or skip has little to undo. Nothing redraws every frame. The song title is drawn once per song. Timers use zero tolerance. *Measured:* the default Swift timer was typically 114 ms late, zero tolerance about 2 ms.

The light on the words of a line is one animation, handed over together with the line. The app does nothing more until the next line, unless the clock changes: a pause, a seek, a correction, the delay of the sound output or the timing of the song. Then a new animation takes over from the light as it is. After a correction under 250 ms, a word that is lit stays lit.

macOS puts the screen together again for every step of that light, and this work shows up under its window server, not under the app. So the light changes at most 30 times a second, and rests between words.

A break is counted from the end of singing, which is known only from word timing or a blank time stamp. If a song has neither, the shelf closes 8 s after a line starts, and only when the next line is at least 12 s away.

### Bluetooth

*Measured:* macOS reports about 170 ms of delay for your current Bluetooth output and 27 ms for the built-in speakers. We don't know whether Spotify's position already allows for it. If it does not, lyrics run about 0.14 s earlier on Bluetooth than on the speakers.

Milestone 0 did not settle this, and you chose to skip the tap test. Instead, milestone 1 has an "earlier or later" setting for each sound output. It starts at zero, you adjust it by ear, and the app remembers it whenever that output is used. Since version 0.6, a press moves the lyrics at once and exactly. Small corrections from Spotify's position are still joined gently, so that lit words do not flicker. If you end up near the delay macOS reports, the app can fill in that value by itself for other headphones later.

### Choosing lyrics

1. Your own correction for this song, if there is one.
2. Saved lyrics. Works offline.
3. Wait until the song has played for 1 s, so skipping through a playlist sends nothing.
4. Ask LRCLIB for the exact title, artist, album and length.
5. Search with a cleaned-up title if step 4 found nothing, has no word timing or fails a check below, or if the title, artist or album contains Japanese, Korean or Chinese characters.

A record is rejected if any of these is true:

- Its length differs from Spotify's by more than 4 s. A difference of 2 to 4 s is also rejected, unless title, artist and version match exactly and no closer record exists.
- Its title or artist does not match after ignoring case, accents and punctuation.
- One side is a different version. Only known harmless endings are removed (Remastered, feat., From, Single Version). Any other bracketed or dashed text must match, including language versions and re-recordings.
- It has fewer than 5 lines, or its last line starts more than 2 s after the song ends.

Added in milestone 2, after looking at real records:

- The album can give a version away. "Love Story" on a tour album is rejected, although its title is plain.
- Two different guests in the titles mean two versions.
- If Spotify's title says "instrumental", nothing is shown and nobody is asked. LRCLIB holds sung lyrics under such titles.
- If records with the right title and artist say "instrumental", they win over lyrics without word timing, unless there are more different timings than such records. The words of a sung "Take Five" are filed under the instrumental, copied with 10 different lengths. In about 260 records of sung songs, not one was wrongly marked instrumental.

Several records often pass. Language comes first: if they exist in more than one script, the original script wins. After that comes word timing, which is why step 5 searches for it. Then ties go to the exact album, then to timing that other distinct records agree with, never to the order the server returned them in. A closer length does not win by itself: for a 236.3 s "Love Story" you preferred the timing of the 235 s record to that of a 236 s one.

**One timing source per song, never mixed.** The rule is to use the word-timed data when its text matches the record's own line-timed text at 80% or more, otherwise the line-timed text. If the two differ by more than 0.35 s, the song is marked unsure. You confirmed the word timing by ear on all three songs, the third one with some doubt.

**"Wrong lyrics"** first offers the other timing of the same record, then searches for other records. Versions with the same text and line times count as one, so every press changes something. When none are left, the menu says so and offers to hide lyrics for this song. A timing change is saved with the version it was made for. The menu can also go back to the app's own choice.

### Saving

- The full LRCLIB record is saved with its ID and date, in `~/Library/Application Support/NotchLyrics`. Word timing is kept from day one, so adding the highlight later needs no new downloads.
- Your corrections and timing changes live in a separate file that updates never touch.
- Line-only and unsure songs are checked again after 30 days, others after 180. A better version is used from the next play, never in the middle of a song. A version you chose or whose timing you changed is never replaced.
- "Clear Saved Lyrics" keeps your corrections unless you tick a box to delete them too.
- "Not found" is retried after 1 day, then 7, then 30. A network failure is never saved as "not found".
- If LRCLIB says it is busy, the app waits as long as it is told to.

### Permissions and privacy

macOS should ask you for one permission: to let this app control Spotify. That is Apple's wording; the app only reads what is playing. It is requested once, from a small window that explains it, and regular readings can never raise the dialog. It needs no microphone, screen recording or Accessibility access, which milestone 0 confirmed with a signed app. It checks whether the microphone is in use without listening to it. Whether that works in a real call is tested in milestone 1.

LRCLIB sees the title, artist, album and length of each new song, plus your IP address. Nothing else leaves the Mac. The app cannot tell when a Spotify private session is on, so it would still look those songs up.

The event log holds times, the names of apps that use the microphone, the names of your sound outputs and LRCLIB record numbers. It has no titles, artists or lyrics, and no names of other apps. The app adds to it once a minute, in `~/Library/Application Support/NotchLyrics/logs`. It deletes its own files after 14 days, or earlier if they pass 25 MB together. Copies you save yourself stay until you delete them.

Developers report that an app can no longer reliably keep its window out of screen recordings on current macOS, so the plan does not rely on that.

## 6. Milestones

Each one ends with something you can check. My time is a rough estimate of my own working time, including builds and tests.

| Milestone | My time | Your time |
|---|---|---|
| 0. Answer the unknowns | about 20 min | about 30 min |
| 1. Rough but real | about 25 min | 2 to 3 working days of normal use |
| 2. The right lyrics | about 15 min | about 20 min of listening |
| 3. Polished | about 10 min | about 10 min |
| 4. Live with it | about 10 min | 1 week of normal use |
| **Total before extras** | **about 80 min, plus fixes** | **about 1 hour of attention, over 10 days or more** |
| 5. Extras you choose | about 10 min each | a few minutes each |

### Milestone 0: answer the unknowns

A small signed test app that reads Spotify, fetches the lyrics for three songs, and shows the line in a plain panel under the notch, with one button to switch between the two timings. It never controls Spotify: you press the buttons there. The two lyric parsers and the clock are written here and kept.

Switch off Dynamic Lyrics' island first. This app will not touch it.

Done when each of these has a written answer. A tick means it passed. Details are in [docs/milestone-0-results.md](docs/milestone-0-results.md).

- [x] You have seen the shelf in three looks on your real screen with placeholder text, and picked one. **Moulded, with two lines.**
- [ ] You have named about five songs that Dynamic Lyrics gets wrong or cannot find. **Not named yet. Needed for milestone 2.**
- [x] Which of the two timings is right for "Satu Bulan", "Love Story" and "Hati-Hati di Jalan"? Listen on the built-in speakers. **Word timing for all three. Love Story took a second round.**
- [x] Does Spotify send a notification on pause and on seek? **On pause yes, on seek no.**
- [ ] Does the panel stay out of full-screen apps? **Not with the planned setting. With `.fullScreenNone` you did not see it, but the log has one miss, so milestone 1 checks again.**
- [x] Does the permission prompt appear once, and stay away after three rebuilds? **Yes.**
- [ ] Does Spotify's position already include the Bluetooth delay? With each pair of headphones you use, play the same 30 seconds of a song with a clear beat on the speakers, then on Bluetooth, and tap a key on ten beats each time. If the Bluetooth taps come about 0.14 s later, the app must correct for it. **Not tested. You chose to skip it and adjust by ear in milestone 1.**

### Milestone 1: rough but real

The current and next line under the notch in the Moulded look, exact lookup, one width per song, long lines split into phrases, closing in long breaks, three text sizes, fade near the pointer, hiding while the microphone is in use, show/hide shortcut, permission window, event log and a minimal menu. Also the "earlier or later" setting for each sound output.

On the first day with your Bluetooth headphones, adjust that setting before you judge anything else. Otherwise lyrics that run early could spoil the trial.

Known gaps during this trial: no search fallback and only basic matching, so some songs will show nothing or the wrong lyrics. Judge the strip, not the lyrics.

Done when each of these is ticked. Details are in [docs/milestone-1-results.md](docs/milestone-1-results.md).

- [ ] Ten familiar songs follow along through pauses and seeks. The log shows line changes within 20 ms of their planned time.
- [ ] You can click a browser tab under the shelf 20 times and hit it first time. Dragging a tab there makes the shelf fade.
- [ ] The shelf stays out of full-screen Safari and one other full-screen app, ten visits in a row, with nothing changed after launch.
- [x] A single failed reading never hides or resets the lyrics. **Yes, in the automatic tests and with a scripted player. Not yet seen with the real Spotify.**
- [ ] On your Bluetooth headphones, you have adjusted the setting until lyrics fit as well as on the speakers. It is still there after disconnecting and reconnecting, and the speakers keep their own. The value you ended on is written down.
- [ ] Typing in another app is never interrupted.
- [ ] Quitting Spotify never makes it relaunch.
- [ ] Lyrics hide in one real call in each call app you use, muted and unmuted.
- [x] The playback cases in section 8 pass as automatic tests, and 10,000 random event orders never break the rule there. **Yes.**

**Stop or go.** After 2 to 3 working days you decide whether the strip is acceptable. If not, we change the layout or stop.

**Changed on 23 December 2026:** the plan was to build nothing else before that decision. By starting the session for milestone 2, you chose to build it alongside the trial, because choosing the right lyrics does not depend on the layout. The decision itself is unchanged. If you stop, the work on milestone 2 may be thrown away. Milestones 3 to 5 were still to wait for your decision.

**Changed again the same day:** you chose to build milestone 3 before the decision too. It is small, and the processor use already affected the app you use. Milestones 4 and 5 still wait.

**Changed a third time the same day:** the trial goes on as the week of normal use in milestone 4. Both ask you to do the same thing, and hardly anything is left to build that a "stop" would waste. You agreed by starting the session for milestone 4. Stop or go stays yours at any time, and is asked again at the end of the week. Milestone 5 waits for it.

### Milestone 2: the right lyrics

Search fallback, all rejection rules, saved lyrics, "Wrong lyrics", timing changes, "Look up new songs online" and "Clear saved lyrics".

Done when each of these is ticked. Details are in [docs/milestone-2-results.md](docs/milestone-2-results.md).

- [ ] For 50 songs you actually listen to, the app lists which lyrics it chose and why. You check by ear the 15 it is least sure of, and none is from a different song or version. **The list works. It needs your songs and your ears.**
- [ ] The share of those 50 songs with lyrics is written down, and you decide whether it is enough.
- [ ] The regression songs in section 8 give the listed results, and so do your own five. **The regression songs do. Your five are not named yet.**
- [x] A song played before works with Wi-Fi off. **Yes, in an automatic test with a network that fails. Not yet with Wi-Fi really off.**
- [x] Skipping ten songs quickly sends no more than one or two requests. **Yes, two at most, in an automatic test. Not yet with the real Spotify.**

### Milestone 3: polished

Reduce Motion, Increase Contrast, sleep and wake, display changes, parked pointer, and the control window if your menu bar hides the icon.

Done when each of these is ticked. Details are in [docs/milestone-3-results.md](docs/milestone-3-results.md).

- [ ] Shelf openings and closings caused by the music are counted over at least 2 hours of your own listening. About 80 per hour is expected. More than 120 means the closing rules need work. **The counting works. It needs 2 hours of your music.**
- [x] The app averages at most 0.5% CPU over 10 minutes of playback. **0.46% without the menu, over 9 minutes. The full 10 minutes gave 0.75%, because you also used the menu and the settings. On 23 December you decided that this counts as met.**
- [x] After waking the Mac, the line is right or hidden within 2 s. **Yes, in automatic tests. Not yet with a Mac that really slept.**

### Milestone 4: live with it

Open at login, installed in Applications, then a normal week with Dynamic Lyrics closed. The week started on Wednesday 23 December 2026 at 11:33 and ends on Wednesday 30 December. It began with version 0.4. At 12:45 on the first day you had version 0.5 installed, so the app was closed for about a minute. At 14:13 version 0.6 followed, and the app was closed for about 7 seconds. At 15:20 you had version 0.7 installed. The app was already closed then, since 14:47 at the latest. You quit it yourself, and the log shows a normal quit. It does not count as a crash. At 16:18 version 0.8 followed, and the app was closed for about 7 seconds. Details are in [docs/milestone-4-results.md](docs/milestone-4-results.md).

Done when:

- [ ] 7 days without a crash, a stuck line, or a line from the wrong song.
- [ ] The event log lists every hidden period with its reason, and the ten you look at are correct.
- [ ] You no longer want the old app open.

#### Checklist for the week

It gathers everything still open from milestones 1 to 4. If something looks wrong, note the time and what you saw. The log has the rest.

**Today**

- [ ] Turn on "Open at login" in the settings.
- [ ] Connect your Bluetooth headphones and press Earlier or Later in their row of the menu until the lines fit. Hold Option for small steps. Write down the value: ______ s. Disconnect and reconnect once: is it still there, and did the speakers keep their own?

**At work, the first days**

- [ ] Click a browser tab under the shelf 20 times, and drag one there.
- [ ] Go to full-screen Safari and one other full-screen app, ten visits in a row. The shelf stays away.
- [ ] One real call in each call app you use, muted and unmuted. The lyrics hide.
- [ ] Close the lid once while a song plays. After waking, the line is right or hidden within 2 s.

**The music**

- [ ] Send me 50 songs you listen to (select them in Spotify, press Command-C, paste), and listen to the 15 the app is least sure of.
- [ ] Name five songs that Dynamic Lyrics gets wrong. Try "Wrong Lyrics", and Earlier and Later under "This song", on one of them.
- [ ] Listen for 2 hours in total. The app counts the movements by itself.

**Once, a minute each**

- [ ] Quit Spotify and leave it closed for a minute. It does not come back.
- [ ] Leave the pointer on the lyrics for 5 s. They return.
- [ ] Turn on Reduce Motion once, and see whether you like it.

**On 30 December**

- [ ] Run the summary, and check the ten hidden periods it asks about: `swift run --package-path Packages/LyricsCore LogCheck`
- [ ] No crash, no stuck line and no line from the wrong song in 7 days? Did typing in another app ever get interrupted?
- [ ] Do you still want the old app?
- [ ] **Stop or go.** Does the two-line shelf, now up to 440 pt wide, cover too much of your browser?

A day on which you hardly use the Mac does not count. If the holidays take some, the week ends later.

### Milestone 5: extras you choose

Pick from section 7, one at a time, each with its own off switch.

**Started before stop or go.** At the start of the project you chose words as the first extra. On 23 December 2026, on the first day of the week, you said to build it already. You knew that this puts the work at risk: **if the answer on 30 December is stop, it may be thrown away.** It is built on its own branch. You then chose to install it at once, with the switch off, instead of after the week.

#### First extra: words light up as they are sung

Done when each of these is ticked. Details are in [docs/milestone-5-results.md](docs/milestone-5-results.md).

- [x] You picked the look by eye from three. **Each word fades to white, with a soft contrast.**
- [x] With the switch off, the drawing is the same as in version 0.4. **Yes, compared pixel by pixel at 160 moments.**
- [x] The light follows pauses, resumes, seeks, corrections, a changed delay and a song change in the middle of a line. **Yes, in automatic tests. Not yet with the real Spotify.**
- [ ] The words fit what you hear, in songs you know. **Only you can tell. By ear, word timing is confirmed on three songs.**
- [x] The app stays within 0.5% on average with the light on. **0.47% in normal playing, over 8 min 47 s. The full 10 minutes gave 0.80%, because of five new songs in a row and five timing steps in the menu. On 23 December you decided that this counts as met.**
- [x] It is installed. **Yes, version 0.5 since 23 December, 12:45, with the switch off.**
- [ ] You turned it on, and want to keep it on. **It is on since 23 December, and the words light up. You noticed that many of your songs have no word timing.**

#### Second change: Earlier and Later move the lyrics at once

You asked for this on 23 December. Before, a press moved 0.05 or 0.1 s and closed the menu, so it seemed to do nothing. Details are in [docs/milestone-5-results.md](docs/milestone-5-results.md#earlier-and-later-version-06).

- [x] A press moves the lyrics at once and exactly, in both directions, also in the middle of a line, across lines and while paused. **Yes, in automatic tests, with the light on and off.**
- [x] The menu stays open, and the lyrics go on moving meanwhile. **Yes, tried with the real menu and an invented song.**
- [x] A button that can do nothing is grey, and there is a way back to zero. **Yes, in the menu and in Settings.**
- [x] Values you saved before stay as they are. **Yes.**
- [x] It is installed. **Yes, version 0.6 since 23 December, 14:13.**
- [x] It does what you meant. **Yes, you confirmed it on 23 December, after trying version 0.6.**

#### Third extra: song title and artist

You asked for this on 23 December. Details are in [docs/song-title-results.md](docs/song-title-results.md).

- [x] You picked the look by eye from four. **The small line in the middle, and a small shelf instead of none while nothing is sung.**
- [x] With the switch off, the drawing is the same as in version 0.6. **Yes, compared pixel by pixel in 648 pictures.**
- [x] The title never belongs to another song than the lyrics. **Yes, in automatic tests, also after quick skips. Not yet with the real Spotify.**
- [x] Long titles, other scripts, a missing artist, Reduce Motion and Increase Contrast. **Yes, in automatic tests, and I looked at pictures of each.**
- [ ] The app stays within 0.5% on average with the title on. **No: 1.08% over 10 minutes in the real app, with the lit words on too. The quiet part was 0.43%. The rest are short bursts. The title does not cause them, it costs about 3 ms per song. Their cause is still open.**
- [x] It is installed. **Yes, version 0.7 since 23 December, 15:20, with the switch off.**
- [ ] It is what you meant, and you want to keep it on. **You turned it on on 23 December. Only you can tell.**

No other extra is started.

## 7. Ideas

| Idea | Verdict |
|---|---|
| Words light up as they are sung | **Built and installed, off until you turn it on. See milestone 5.** Strongest extra. *Measured:* 9 of 10 songs had word timing in one sample. In another it was 6 of 10: 4 of 5 English songs, but only 2 of 5 Indonesian ones. |
| Sung words take the album cover's colour | Good with the highlight, pointless without it. Needs a cover download per song. |
| Hold a shortcut to peek at the previous line | Less useful now that the next line is always shown. |
| Lyrics beside the notch in full-screen apps | Possible: in milestone 0 the shelf showed over full-screen Safari with the original window setting. Promising, because I expect that strip to be black and empty. It must hide when the pointer reaches the top of the screen, because the menu bar appears there. Untested, and only worth it if you start using full screen. |
| Bookmark a moment: a shortcut saves the song and the time in it | Cheap and personal. Good candidate. |
| Hide in chosen apps, for example Safari | Useful if the strip bothers you in only one or two apps. |
| Thin line under the notch that shrinks as the next line approaches | Charming, but adds movement. Only if long breaks feel empty. With the song title on, they no longer are. |
| Translation or Latin letters under the line | Only if you listen in languages you don't read. Makes the covered strip much taller. |
| A made-up word highlight for songs without word timing | No. It would be visibly wrong and make the real one look unreliable. |
| Audio bars that move to the beat | No. Constant movement that tells you nothing, and it probably needs permission to record audio. |
| Glass effect | No. The notch is solid black, so glass would show the seam. |
| Checking sync by listening to the audio | No. Another sensitive permission, heavy work, unreliable result. |

## 8. Tests

Lyrics text never goes into the repository. Test files use real timestamps with invented text.

**Regression songs**, each chosen because it breaks a simple rule:

| Song | What it catches | Correct result |
|---|---|---|
| Satu Bulan (Bernadya) | Two timings 7.3 s apart in one record | Word timing, first line at 0.72 s, marked unsure |
| Hati-Hati di Jalan (Tulus), record 34314975 | Two timings with the first line 18 s apart | Word timing, first line at 13.28 s, marked unsure |
| Love Story, original and Taylor's Version | Different recordings, 0.5 s apart in length | Each gets its own version |
| Love Story, the 236.3 s version | A record closer in length has the worse timing | Word timing of the 235 s record 8202, first line at 16.29 s |
| Despacito, original and Remix | Different lyrics, nearly the same length | The Remix never shows the original |
| Die With A Smile, studio and Acoustic | Same length, different recording | Acoustic lyrics or nothing for the Acoustic |
| Idol (YOASOBI) | English lyrics filed under the Japanese song | Japanese lyrics when Spotify shows a Japanese title. Otherwise after one press of "Wrong lyrics". |
| The Winner Takes It All (Mamma Mia!) | Film suffix in the title | Accepted, although 3.1 s longer |
| Rap God (Eminem) | Very long, very fast lines | No line cut off |
| Take Five (Dave Brubeck) | Instrumental | Hidden, menu says "Instrumental" |
| Your five songs (not named yet) | What Dynamic Lyrics gets wrong for you | Right lyrics, or nothing with a reason |

**Playback cases:** natural track change, ten quick skips, seek forward and back, a 2 s and a 2 h pause, a resume 0.3 s past the paused position, one failed reading, repeat one, buffering, sleep in the middle of a line, Spotify quitting in the middle of a line, permission removed, slow replies, and a lookup that finishes after the song has changed. For the light on the words also: a correction of up to 0.25 s, a changed delay, and each of these in the middle of a line. For Earlier and Later: a press in both directions, in the middle of a line, across lines, while paused and at the limits, with the light on and off. For the song title: quick skips, a song without lyrics in between, breaks, pauses, and turning the switch on in the middle of a song.

**The rule that must always hold:** once the app has noticed a track change, no line and no title from the previous song is visible, whatever order events arrive in.

## 9. Known, unknown and risky

| Unknown | Settled in | If the answer is bad |
|---|---|---|
| Which timing to trust | Milestone 0: word timing, on all three songs | Reverse the rule, or mark more songs unsure |
| Pause and seek notifications | Milestone 0: pause yes, seek no | Accepted: a seek can show the wrong line for up to about 1 s |
| Bluetooth delay | The week in milestone 4, by ear. The tap test was skipped. | You set it once per pair of headphones |
| Staying out of full-screen apps | The week in milestone 4. The first setting failed, `.fullScreenNone` looks right. | Detect full screen by the missing Dock window. Only tried with Safari. |
| Why Spotify sometimes looks closed for a second | The week in milestone 4, from the event log | Ignore it for up to 5 s, as planned |
| Whether you accept the strip, now two lines high and up to 440 pt wide | The week in milestone 4 | Change the layout or stop |
| Microphone detection in real calls | The week in milestone 4 | Shortcut only, and you have to remember it |
| Lyrics for the music you actually play | The week in milestone 4, with your 50 songs | You decide whether the share is enough |

Measurements come from small samples: 24 mostly well-known songs for coverage, 9 or 10 for layout, movement and record checks, and a few minutes of playback. Milestones 0 to 2 repeat them on your own listening.

## Sources

- [LRCLIB API documentation](https://lrclib.net/docs.md): limits, identification, record fields
- [Apple developer forum thread 826308](https://developer.apple.com/forums/thread/826308): overlay windows over full-screen apps
- Apple's macOS 27 SDK headers: NSWindow, NSScreen, AppleEvents, AudioHardware
