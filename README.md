<picture>
  <source media="(prefers-color-scheme: dark)" srcset="brand/logo-dark.svg">
  <img src="brand/logo-light.svg" alt="Saibar سيبار" width="420">
</picture>

# Saibar

Turns the MacBook notch into a live island for music, timers, battery and AI agents.
Native Swift, with no third-party libraries.

![The open island](docs/screenshot.png)

## Features

- **Music:** shows what's playing in any app, such as Spotify, Anghami, Apple
  Music, or SoundCloud and YouTube Music in a browser, with previous, play/pause and next
- **Song covers:** the one the app gives macOS, or found online when it gives none, as Chrome doesn't
- **Timer:** four quick timers you can set, counting down beside the notch
- **Battery:** current level, with alerts when you plug in or run low
- **Dana, the pearl:** a pet from Bahrain's pearl diving heritage who watches
  Claude Code, Codex and Antigravity, on your screen or inside the island. Her face shows what your
  agents are doing, her shine fades as you use your limit, and her shell closes
  when you reach it. A diver's rope tugs from the notch when an agent needs you,
  and each finished task earns a pearl
- **Pearl shop:** spend pearls on shells, accessories, technology and friends for
  Dana. Finish three tasks in a day for a bonus, collect badges, and rise from
  Pearl to Golwah to Jiwan
- **Special days:** Dana dresses up by herself for her country's National Day,
  Ramadan and Eid, and puts on headphones when music plays
- **Tasks:** add a task and press Return; tick it off, or start a 25-minute focus
  timer for it. Kept on your Mac, and finished tasks clear at midnight
- **Meetings:** your next meetings from the Calendar app, including Google and
  Outlook calendars added there, with a Join button for Zoom, Meet, Teams and Webex
  calls. The closed island reminds you a few minutes before
- **Notes:** press Control-Option-N in any app to write down an idea; Return saves it
- **Clock and prayer times:** the time, the Hijri date, today's
  prayers and a countdown to the next one, using the official method for each of
  eight Gulf cities, with an optional alert at prayer time
- **Updates:** checks this repository's releases once a day and installs new
  versions with one click
- **Settings:** a game-style window with Dana's room, the shop and a page for each feature

Swipe sideways with two fingers to change page, or click the dots.

**Make the island yours.** In Settings → Island, every page is built from blocks:
Dana, agent limits, conversations, music, timer, battery, today, meetings, tasks,
notes, clock and prayer times. Drag blocks from the library onto the island,
drag them around to move them, or drop one on another page's tab. Click a block
to pick its size (small, wide, tall, large or a full page) and its options, like
hiding the song cover or showing all five prayers. Add pages from a template,
rename, hide, reorder, duplicate or delete them, and go back to the usual layout
at any time.

![The clock and prayer times page](docs/clock.png)

![The settings window](docs/settings.png)

![Dana's moods](docs/dana.png)

On displays without a notch, it draws its own.

## The name

On Gulf pearling boats the *saib* (سيب) held the diver's rope and pulled them up
when they tugged. Saibar does that for your AI agents, from the bar at the top of
your screen.

## Install

Requires macOS 14 or later.

1. Download the `.dmg` from the [Releases](https://github.com/0xAmo2/saibar/releases) page.
2. Open it and drag **Saibar** to **Applications**.
3. Open the app. It isn't notarized by Apple, so macOS blocks it the first time.
   Go to **System Settings → Privacy & Security** and click **Open Anyway**.

Move the pointer onto the notch to open the island. Settings are behind the gear
in the island, or the pearl icon in the menu bar.

## Privacy

Once a day, if **Settings → Updates → Check automatically** is on, the app asks
GitHub for the latest release. GitHub sees your IP address, as with any download.

When a player gives macOS no cover, as Chrome doesn't, the app sends the song's
title and artist to YouTube to find one. Turn this off with **Settings → Music → Find song covers online**.
Nothing else leaves your Mac.

Meetings are read from the Calendar app only after you allow it, and stay on your
Mac, as do tasks and notes.

**Settings → AI Agents → Connect** adds hooks, a documented feature of each tool,
after saving a copy of the file next to it:

| Agent | File | Covers |
|---|---|---|
| Claude Code | `~/.claude/settings.json` (hooks and a status line) | Terminal, desktop app and editors |
| Codex | `~/.codex/hooks.json` | The ChatGPT app, Codex CLI and editors |
| Antigravity | `~/.gemini/config/hooks.json` | Its app, IDE and CLI |

The hooks record each conversation's state, its project name, the app it runs in
and your usage limits on your Mac, never prompts or code. **Disconnect** removes
them. Codex asks you to approve new hooks once, in its **Settings → Hooks**:
Saibar's seven show there as "Hook 1" under each event, and their command
ends in `Saibar/agent-helper event codex`.

## Connecting agents

Each agent shows with its own logo, read from its app on your Mac; Saibar
doesn't include those logos. Without the app, a lettered badge stands in.

What each agent can tell Saibar:

| | Working and done | Needs you | 5-hour and weekly limits |
|---|---|---|---|
| Claude Code | Yes | Yes | Yes, from its status line |
| Codex | Yes | Yes | Yes, asked of Codex every five minutes |
| Antigravity | Yes | No: it has no event for this | Only with the Antigravity CLI installed |


Requires Claude Code 2.1.335 or later. Limits need a claude.ai subscription and
appear after the first reply in a session. If you already use another status
line, it is kept, and limits aren't shown.

## Build it yourself

Requires Xcode.

```sh
./build.sh run   # build and launch
./build.sh dmg   # make the installer
```

## Code

Everything is in `Sources/Saibar`:

| File | Job |
|---|---|
| `IslandController.swift` | Window over the notch and hover detection |
| `IslandModel.swift` | Island size and what it shows |
| `IslandView.swift` | Shape, animation, and the rows used by blocks |
| `IslandLayout.swift` | The pages and blocks you build, and fitting blocks on the 4 by 4 grid |
| `IslandPages.swift`, `BlockViews.swift` | Pages, dots, swiping, and how each block looks at each size |
| `IslandEditor.swift` | Settings → Island, where pages are built |
| `PrayerTimes.swift` | Cities and prayer time calculation |
| `AppSettings.swift`, `SettingsView.swift` | Saved settings and their window |
| `MusicController.swift`, `YouTubeArtwork.swift` | Now playing and song covers |
| `AgentMonitor.swift`, `AgentConnector.swift` | Agent states, limits and forecast, and connecting Claude Code, Codex and Antigravity |
| `AgentViews.swift`, `AntigravityUsage.swift` | The Agents page and badges, and Antigravity's limits |
| `DanaView.swift`, `PetController.swift` | Drawing Dana and moving her around |
| `Wardrobe.swift`, `Art.swift` | Pearl shop, outfits, special days, and the generated drawings |
| `Updater.swift` | Checking for and installing new releases |
| `Planner.swift`, `Meetings.swift`, `PlannerPages.swift` | Tasks, notes, calendar meetings and their pages |
| `HotKey.swift` | The Control-Option-N shortcut |
| `CountdownTimer.swift`, `BatteryMonitor.swift` | Timer and battery |

### Adding a feature

1. Put its logic in a new `@Observable` class, like `CountdownTimer`, and add it to `IslandModel`.
2. Make it a block: add a case to `BlockKind` in `IslandLayout.swift` with its name,
   sizes and options, say when it has something to show in `IslandModel.isAvailable`,
   and draw it in `BlockView`. It then shows up in the library in Settings → Island.
3. To show it beside the closed notch, add a case to `IslandModel.Activity` and `CompactView`.
4. Add its settings to `AppSettings`, and a page for it in `SettingsView.swift`
   by adding a case to `SettingsPage`.

### Adding something to the shop

Draw it in [`art/dana`](art), add it to `DanaItem.all` in `Wardrobe.swift`, then
run `swift scripts/make-art.swift`. See [`art/README.md`](art/README.md).

### Changing the icon and logo

The icons, logos, colors and rules for using them are in [`brand`](brand).
Edit `brand/icon.svg` or `brand/menu-bar.svg`, then run `swift scripts/make-icon.swift`.

### Releasing

Change the version in `Resources/Info.plist`, then push a matching tag such as
`v0.1.0`. GitHub Actions builds the installer and publishes the release, and
installed copies offer the update within a day.

`SaibarRepository` in `Resources/Info.plist` names this repository,
`0xAmo2/saibar`, where installed copies look for updates. A fork should change it
to its own.

## Limitations

Prayer times are calculated from the sun's position, using each country's official
method: Umm al-Qura for Bahrain and Saudi Arabia, and the Kuwaiti and Qatari
methods. They can differ from your mosque's times by a minute or two.

Special days use the Umm al-Qura calendar, so Ramadan and Eid can start a day
earlier or later than announced where you live.

Music information comes from a private macOS framework, and song covers from
YouTube Music's undocumented search. An update to either could break them.

## License

[MIT](LICENSE). Not affiliated with Apple, Google or YouTube.
