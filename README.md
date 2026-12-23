# Notch Lyrics

The line that is being sung in Spotify, right below the notch of your MacBook.

![The top of a MacBook screen. A black shelf grows out of the notch and shows the song title, the line being sung and the next line. The words light up one after another.](docs/images/shelf.gif)

Notch Lyrics is a small Mac app that runs in the background. It reads which song Spotify is playing, looks up lyrics with times on [LRCLIB](https://lrclib.net), and shows the current line and the next one. It needs no account, no Spotify login and no API key.

*The pictures on this page are drawn by the app's own code. The browser around it, the song and the lyrics are made up.*

## What it does

| Lines only | With title and highlighted words |
|---|---|
| ![Two lines of lyrics below the notch](docs/images/lines.png) | ![The same lines with the song title above them, and the words that were already sung in white](docs/images/title-and-words.png) |

- **Follows the song.** Pausing, skipping and jumping around in Spotify all work. Long lines are split into parts that fit.
- **Gets out of the way.** The shelf fades when the pointer comes near, so you can still reach the browser tab under it. It closes in long breaks, and hides in full-screen apps and while an app uses the microphone, for example in a call.
- **Shows nothing rather than the wrong song.** Title, artist and length have to match. A live version does not get the lyrics of the studio version. If the timing is doubtful, the menu says so.
- **Can be corrected.** *Wrong Lyrics* offers another version. *Earlier* and *Later* move the lyrics while you listen, for one song or for one pair of headphones. The app remembers both.
- **Works offline** for songs you have played before.
- **Respects your Mac's settings** for Reduce Motion, Increase Contrast and VoiceOver.

## What you need

- a MacBook with a notch and Apple silicon
- macOS 27
- the Spotify app for Mac (the web player does not work)
- Xcode 27 and [XcodeGen](https://github.com/yonaskolb/XcodeGen), because there is no ready-made download yet
- an Apple Development certificate. A free Apple account is enough: Xcode makes one under Settings › Accounts › Manage Certificates.

## Install

```bash
brew install xcodegen
```

```bash
git clone https://github.com/seanka/notch-lyrics-macos.git
```

Open `project.yml` and put your own team ID after `DEVELOPMENT_TEAM`. You find it in Keychain Access: open your Apple Development certificate and look for *Organizational Unit*. Then run this in the project folder:

```bash
./scripts/install-app.sh
```

The script builds the app, signs it and puts it into Applications as *Notch Lyrics*. It never replaces an app that you did not sign yourself.

The first time you open the app, its settings appear:

1. Press **Allow…** next to *Reading what is playing*. macOS asks whether Notch Lyrics may control Spotify. The app only reads the song and the position, and never changes playback.
2. Turn on **Show lyrics at the notch**. If you use another app that draws at the notch, turn that one off first.
3. Play a song.

**Update:** get the new code, quit the app and run the script again. Your settings, saved lyrics and corrections stay.

**Go back to an older version:** `git checkout` that version, quit the app and run the script again.

## Use it

Everything you need while a song plays is in the menu bar icon: why nothing is shown, *Hide Lyrics*, *Wrong Lyrics*, and *Earlier* and *Later*. If the menu bar is so full that the icon disappears behind the notch, open the app again from Applications to get to the settings.

The rest is in the settings, including a shortcut that hides the lyrics from any app.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/settings-dark.png">
  <img alt="The three pages of the settings: General, Lyrics and Privacy" src="docs/images/settings-light.png">
</picture>

If lines come too early on Bluetooth headphones, press *Later* until they fit. The app keeps a separate value for each pair of headphones and for the speakers.

## Privacy

- **LRCLIB** gets the title, artist, album and length of each new song, and the name and version of this app. Like any website, it also sees your internet address. *Look up new songs online* turns this off.
- **On your Mac**, the app saves lyrics, your corrections and an event log in `~/Library/Application Support/NotchLyrics`. Saved lyrics amount to a list of songs you have played. *Clear…* deletes them.
- **The event log** has times and record numbers, but no titles and no lyrics. The app deletes it after 14 days, and you can turn it off.
- There are no statistics, no advertising and no other servers.

## Limits

- Lyrics on LRCLIB are typed and timed by volunteers. Some songs are missing and some are wrong.
- Only some songs have a time for every word. Without it, the app shows whole lines and highlights nothing.
- It shows lyrics only at the built-in screen, not on external displays or in full-screen apps.
- In measurements of about 10 minutes, the app used between 0.4% and 1.2% of one processor core.

## Remove it

Turn off *Open at login* in the settings, quit the app and move *Notch Lyrics* from Applications to the Trash. This also deletes what the app has saved, including your corrections:

```bash
rm -r ~/Library/Application\ Support/NotchLyrics
```

```bash
defaults delete dev.notchlyrics.app
```

```bash
tccutil reset AppleEvents dev.notchlyrics.app
```

## For developers

The app is written in Swift with AppKit, SwiftUI and Core Animation, and uses no outside libraries.

| Folder | What is in it |
|---|---|
| `Packages/LyricsCore` | Reading lyrics files, choosing between records, timing, and everything about LRCLIB. No user interface. |
| `App/Sources` | Reading Spotify, drawing the shelf, the menu and the settings |
| `App/Tests` | Tests of the app with a pretend Spotify and a pretend LRCLIB |
| `scripts` | Build, test and install |

There are about 380 tests. They open no window, and do not touch Spotify or your files:

```bash
swift test --package-path Packages/LyricsCore
```

```bash
./scripts/test-app.sh
```

[PLAN.md](PLAN.md) has the decisions behind the app and the measurements they rest on. [CHANGELOG.md](CHANGELOG.md) lists what changed in each version.

Please keep real lyrics out of issues, tests and commits. They are copyrighted, so this repository uses invented ones.

## Credits and licence

Lyrics come from [LRCLIB](https://lrclib.net), a free and open database. If you enjoy the app, consider adding a missing song there.

Notch Lyrics has nothing to do with Spotify, Apple or LRCLIB. Their names belong to them.

This repository has no licence yet. You can read the code, but all rights stay with the author.
