# Milestone 4: results

23 December 2026. **Your week of normal use has started: Wednesday 23 December, 11:33, until Wednesday 30 December.** Version 0.4 is in Applications as "Notch Lyrics" and running. What you do during the week is in the [checklist in the plan](../PLAN.md#checklist-for-the-week).

## Where it stands

None of these can be true before the week is over, so none is ticked.

| Done when (from the plan) | State | What the week has to show |
|---|---|---|
| 7 days without a crash, a stuck line, or a line from the wrong song | Open | The summary lists every run that ended without quitting. A stuck or wrong line only you can see. |
| The event log lists every hidden period with its reason, and the ten you look at are correct | Open | The summary lists them and picks ten to check. |
| You no longer want the old app open | Open | Only you can say. |

## What was built

**You decided three things today:**

- The app saves its event log by itself.
- Text never gets smaller than 10 pt.
- The shelf may be 440 pt wide instead of 400. That was your idea.

| What | How it works |
|---|---|
| **Open at Login** | In the menu, off until you turn it on. It asks macOS every time the menu opens, so a change in System Settings shows too. A copy outside Applications cannot be turned on. |
| **Event log on disk** | Written about once a minute, when the Mac goes to sleep and when the app quits. A crash loses a minute at most. The app deletes its own files after 14 days, or earlier if they pass 25 MB. "Keep an Event Log on This Mac" in the menu turns it off. |
| **Summary of the week** | `LogCheck` lists every run and how it ended, hidden time by reason, failed readings, late line changes, visits to full-screen apps and movements per hour. |
| **Install script** | Builds, signs and copies the app into Applications. It refuses if the app is open, if something it did not sign is in the way, or if the new build has the wrong signature. |

**What the log holds:** times, names of apps that use the microphone, names of your sound outputs, and LRCLIB record numbers. No titles and no lyrics, but a record number can be looked up. Version 0.3 also noted which app was in front when you changed desktops. I found that after I had asked you, so 0.4 no longer does it. Your saved log from this morning has none, because you did not change desktops.

## The text and the shelf

Measured with real lyrics. "Split" means a line is shown as two or more phrases.

| | Before | Now |
|---|---|---|
| Smallest text, Rap God | 7.2 pt | 10 pt |
| Quickest phrase, Rap God | 0.9 s | 0.72 s, one of 186 |
| Phrases under 10 pt in 397 records | not measured | none of 30,378 |
| Lines split at 14 pt, 12 well-known songs | 5% | 0.3% |
| Lines split at 16 pt, **your setting** | 12% | 5% |
| Lines split at 18 pt | 22% | 12% |

When I asked you, I gave the numbers for 14 pt only. At 16 pt the gain is smaller, and 8 of the 12 songs use the full 440 pt.

## What was checked

**The installed copy.** It is the one that runs. It is signed by team `GHTUG2YU8H`, and its signature is valid. All settings carried over. Spotify answered at once, without a new permission dialog. Another app was in front before and after it opened, so it took no keyboard focus.

**Processor use.** 0.34% over 50 s with music. That is not the 10-minute test. Writing the log costs 0.25 ms a minute.

**Line changes this morning.** Your saved log of version 0.3 covers 47 minutes: 607 line changes, none of them late, no failed readings, and 72 movements an hour. The plan asks for 2 hours before judging that.

**Tests.** 248 automatic tests pass: the 221 from before and 27 new ones. The new app tests also passed 20 times in a row. I broke 17 rules on purpose. The tests noticed 15 at first. I sharpened two of them, and now they notice all 17.

**The install script.** Tried in a practice folder: first install, update, wrong signature, failed build, a folder that cannot be written, and something else in the way. Every refusal left the old app as it was.

## Old copies

You agreed, and four old copies of the app are deleted: 0.1, 0.2 and 0.3 in the three build folders, and a test build in a temporary folder. macOS now knows only the one in Applications. Future builds go into a folder that Spotlight skips, and the install script deletes its build when it is done.

Two copies of the test app from milestone 0, `NotchLyricsLab.app`, are still in the main checkout's build folder. It is another app with another name, so I left it.

## Not checked

- "Open at Login" with a real login. Only you may turn it on.
- Whether the log tells a shutdown from "Quit". That needs a real shutdown.
- How the wider shelf looks. I did not look at your screen.
- Finding the app with Spotlight. On 23 December Spotlight listed only 1 of the 38 apps in your Applications folder, so this is not about Notch Lyrics. It would also explain why it once opened a copy in a build folder. I changed nothing there. Open the app from Applications.

## Worth knowing

- To install a new version, quit the app, then run this. macOS asks for your password to sign, unless you chose "Always Allow".

```bash
./scripts/install-app.sh
```

- If a build is stopped while it signs, the next one fails with "invalid or unsupported format for signature". Delete `build.noindex` and try again.
- To see the summary at any time, or every hidden period with `--all`:

```bash
swift run --package-path Packages/LyricsCore LogCheck
```

- Both commands need this branch, `claude/confident-carson-0aacd4`. The app itself does not: removing the worktree no longer removes it.
