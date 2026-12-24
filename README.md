<picture>
  <source media="(prefers-color-scheme: dark)" srcset="brand/logo-dark.svg">
  <img src="brand/logo-light.svg" alt="Saibar سيبار" width="420">
</picture>

# Saibar: a Dynamic Island for Mac

**Saibar turns the MacBook notch into a live Dynamic Island for macOS.** Move the
pointer onto the notch and it opens into pages for music, timers, battery, tasks,
meetings, notes, the clock, prayer times and your AI agents: Claude Code, Codex and
Antigravity. You build each page yourself from blocks, the way you arrange widgets.

It's free, open source and written in native Swift and SwiftUI, with no third-party
libraries. It runs on Apple silicon and Intel Macs with macOS 14 or later, and on
displays without a notch it draws its own.

![The open island: Dana and the agents, the song playing, quick timers and the next meeting](docs/island.png)

**[Download the latest version](https://github.com/0xAmo2/saibar/releases/latest)** ·
[Features](#features) · [How it works](#how-it-works) · [Install](#install) ·
[Privacy](#privacy) · [Build it yourself](#build-it-yourself)

## Features

### The closed notch

While closed, the island grows a little to the sides of the notch to show what's
going on: the song playing with its cover, a timer counting down, a meeting about to
start, the battery when you plug in, a note just saved, or Dana when an agent needs
you. When nothing is happening, it hides behind the notch completely.

![The closed island showing the song playing, and a timer counting down](docs/closed.png)

### Pages you build yourself

Every page of the island is made of **blocks** on a 4 by 4 grid. In
**Settings → Island**:

- Drag a block from the library onto the island, or press **+**
- Drag blocks around to move them, or drop one on another page's tab to send it there
- Click a block to choose its size (small, wide, tall, large or a full page) and its
  options, such as hiding the song cover, showing all five prayers, or which agent's
  limits to show
- Add pages from a template (Blank, Focus or My day), and rename, hide, reorder,
  duplicate or delete them
- Choose whether the island opens on the page you last looked at, or on the first
- Go back to the usual layout at any time; removing anything can be undone

The editor shows the island at its real size, with your real music, tasks and limits.

![Settings → Island: the block library, the island at real size, and the page settings](docs/editor.png)

A page built from small blocks: clock, battery, music, timer, Claude's limits and
prayer times.

![A custom page made of small blocks](docs/custom.png)

The twelve blocks:

| Block | Shows | Sizes |
|---|---|---|
| Dana and agents | Dana's mood, what your agents are doing, and the limits closest to running out | Small, wide, large |
| Agent limits | 5-hour and weekly use, for the closest agent or one you pick | Small, wide, tall |
| Conversations | Each agent conversation, with **Go to** to bring its app forward | Wide, large, full |
| Music | Song, artist, cover, and previous, play or pause, and next | Small, wide, tall, large |
| Timer | Your four quick timers, then the countdown | Small, wide |
| Battery | Level, and whether it's charging | Small |
| Today | The next meeting today, or the first task left | Wide |
| Meetings | The next meeting with **Join**, then the rest of today and tomorrow | Small to full |
| Tasks | Add, tick off and delete tasks | Wide, large, full |
| Notes | Write an idea and see recent ones | Wide, large, full |
| Clock | The time and the Hijri date | Small, tall, large |
| Prayer times | Countdown to the next prayer, or all five | Small, wide, large |

Swipe sideways with two fingers to change page, or click the dots.

### Music and song covers

Saibar shows what's playing in any app that tells macOS about it: Spotify, Anghami,
Apple Music, and SoundCloud, YouTube and YouTube Music in a browser. The cover is the
one the app gives macOS. Chrome gives none, so for browser players Saibar looks the
song up on YouTube Music, in Arabic for Arabic titles, and understands titles written
as "Singer - Song".

### Dana and your AI agents

<img src="docs/dana.png" alt="Dana's moods" width="560">

**Dana (دانة)** is a pearl from Bahrain's pearl diving heritage, and she watches your
AI agents. Her face shows what they are doing: working, done, or waiting for you.
Her shine fades as you use your limit, and her shell closes when you reach it. When an
agent needs you, a diver's rope tugs from the notch, and each finished task earns a
pearl.

The **Agents** page lists every conversation from Claude Code, Codex and Antigravity,
with whoever needs you first, and each agent's 5-hour and weekly limits. **Go to**
brings that conversation's app to the front.

![The Agents page: three conversations and each agent's limits](docs/agents.png)

| | Working and done | Needs you | 5-hour and weekly limits |
|---|---|---|---|
| Claude Code | Yes | Yes | Yes, from its status line |
| Codex | Yes | Yes | Yes, asked of Codex every five minutes |
| Antigravity | Yes | No: it has no event for this | Only with the Antigravity CLI installed |

Each agent shows with its own logo, read from its app on your Mac. Saibar doesn't
include those logos; without the app, a lettered badge stands in.

### Tasks, meetings and notes

<table>
<tr>
<td><img src="docs/tasks.png" alt="The Tasks page"></td>
<td><img src="docs/meetings.png" alt="The Meetings page"></td>
</tr>
</table>

- **Tasks:** type a task and press Return. Tick it off, or start a 25-minute focus
  timer for it. Finished tasks clear at midnight
- **Meetings:** your next meetings from the Calendar app, including Google and Outlook
  calendars added there, with a **Join** button for Zoom, Google Meet, Teams and Webex.
  The closed island reminds you a few minutes before
- **Notes:** press **Control-Option-N** in any app, write the idea, and press Return.
  The island closes again and you're back where you were. Hover a note to copy it or
  turn it into a task

![The Notes page](docs/notes.png)

### Clock and prayer times

The time, the Hijri date, today's five prayers and a countdown to the next one, for
eight Gulf cities, each using its country's official method. An alert at prayer time
is optional.

![The clock and prayer times page](docs/clock.png)

### Pearl shop and special days

Spend the pearls Dana earns on shells, accessories, technology and friends for her.
Finish three tasks in a day for a bonus, collect badges, and rise from Pearl to Golwah
to Jiwan. She dresses up by herself for National Day, Ramadan and Eid, puts on
headphones when music plays, and holds an hourglass while a timer runs.

![Settings: Dana's room, with what she wears, the next special day and badges](docs/settings.png)

### Updates

Saibar checks this repository's releases once a day and installs a new version with
one click, from **Settings → Updates**. Your tasks, notes, pearls and layout stay as
they are.

## How it works

- **The island** is a borderless window that floats over the menu bar, exactly over
  the notch. It never takes the keyboard unless you're typing in it, so the app you're
  using stays in front. The pointer opens it; leaving closes it.
- **The notch size** comes from macOS, which reports the screen's safe area and the
  menu bar space on each side of the camera. Without a notch, Saibar draws a black
  bar of the same shape.
- **Music** is read from the Now Playing information macOS keeps for every player,
  the same source as Control Center.
- **Agents** report to Saibar through hooks, a documented feature of each tool. Each
  hook runs a small helper inside Saibar that writes the conversation's state to a
  file on your Mac, and the island watches that folder.
- **Meetings** come from the Calendar app through Apple's EventKit, after you allow it.
- **Prayer times** are calculated on your Mac from the sun's position. No server is
  asked.
- **Your layout and everything else** is saved in Saibar's preferences on your Mac.
  Someone who downloads Saibar starts fresh, with the usual layout.

## The name

On Gulf pearling boats the *saib* (سيب) held the diver's rope and pulled the diver up
when they tugged. Saibar does that for your AI agents, from the bar at the top of your
screen.

## Install

Requires macOS 14 or later, on an Apple silicon or Intel Mac.

1. Download `Saibar-x.y.z.dmg` from the [latest release](https://github.com/0xAmo2/saibar/releases/latest).
2. Open it and drag **Saibar** to **Applications**.
3. Open Saibar. It isn't notarized by Apple, so macOS blocks it the first time. Go to
   **System Settings → Privacy & Security** and click **Open Anyway**.

Move the pointer onto the notch to open the island. Settings are behind the gear in
the island, or the pearl icon in the menu bar.

To uninstall, quit Saibar from its menu bar icon and move it from Applications to the
Trash. If you connected agents, press **Disconnect** for each one in **Settings → AI
Agents** first.

## Privacy

Nothing leaves your Mac except these two requests, both of which you can turn off:

- Once a day, if **Settings → Updates → Check automatically** is on, Saibar asks
  GitHub for the latest release. GitHub sees your IP address, as with any download.
- When a player gives macOS no cover, as Chrome doesn't, Saibar sends the song's title
  and artist to YouTube to find one. Turn this off with **Settings → Music → Find song
  covers online**.

Meetings are read only after you allow it, and they stay on your Mac, as do tasks and
notes.

**Settings → AI Agents → Connect** adds Saibar's hooks after saving a copy of the file
next to it:

| Agent | File | Covers |
|---|---|---|
| Claude Code | `~/.claude/settings.json` (hooks and a status line) | Terminal, desktop app and editors |
| Codex | `~/.codex/hooks.json` | The ChatGPT app, Codex CLI and editors |
| Antigravity | `~/.gemini/config/hooks.json` | Its app, IDE and CLI |

The hooks record each conversation's state, its project name, the app it runs in and
your usage limits, never prompts or code. **Disconnect** removes them. Codex asks you
to approve new hooks once, in its **Settings → Hooks**: Saibar's seven show there as
"Hook 1" under each event, and their command ends in
`Saibar/agent-helper event codex`.

Claude Code needs version 2.1.335 or later. Its limits need a claude.ai subscription
and appear after the first reply in a session. If you already use another status line,
it's kept, and limits aren't shown.

## Build it yourself

Requires Xcode.

```sh
./build.sh run   # build and launch
./build.sh dmg   # make the installer, for Apple silicon and Intel
```

## Code

Everything is in `Sources/Saibar`:

| File | Job |
|---|---|
| `IslandController.swift` | The window over the notch, and hover detection |
| `IslandModel.swift` | The island's size, its pages, and what it shows |
| `IslandView.swift` | Shape, animation, the closed notch, and the rows blocks use |
| `IslandLayout.swift` | Pages and blocks, and fitting blocks on the 4 by 4 grid |
| `IslandPages.swift`, `BlockViews.swift` | Pages, dots, swiping, and each block at each size |
| `IslandEditor.swift` | Settings → Island, where pages are built |
| `PrayerTimes.swift` | Cities and prayer time calculation |
| `AppSettings.swift`, `SettingsView.swift` | Saved settings and their window |
| `MusicController.swift`, `YouTubeArtwork.swift` | Now playing and song covers |
| `AgentMonitor.swift`, `AgentConnector.swift` | Agent states, limits and forecast, and connecting each agent |
| `AgentViews.swift`, `CodexUsage.swift`, `AntigravityUsage.swift` | The Agents page and badges, and Codex's and Antigravity's limits |
| `DanaView.swift`, `PetController.swift` | Drawing Dana and moving her around |
| `Wardrobe.swift`, `Art.swift` | Pearl shop, outfits, special days, and the generated drawings |
| `Updater.swift` | Checking for and installing new releases |
| `Planner.swift`, `Meetings.swift`, `PlannerPages.swift` | Tasks, notes, calendar meetings and their views |
| `HotKey.swift` | The Control-Option-N shortcut |
| `CountdownTimer.swift`, `BatteryMonitor.swift` | Timer and battery |

### Adding a block

1. Put its logic in a new `@Observable` class, like `CountdownTimer`, and add it to
   `IslandModel`.
2. Add a case to `BlockKind` in `IslandLayout.swift` with its name, sizes and options,
   say when it has something to show in `IslandModel.isAvailable`, and draw it in
   `BlockView`. It then appears in the library in Settings → Island.
3. To show it beside the closed notch, add a case to `IslandModel.Activity` and
   `CompactView`.
4. Add its settings to `AppSettings`, and a page for them in `SettingsView.swift` by
   adding a case to `SettingsPage`.

### Adding something to the shop

Draw it in [`art/dana`](art), add it to `DanaItem.all` in `Wardrobe.swift`, then run
`swift scripts/make-art.swift`. See [`art/README.md`](art/README.md).

### Changing the icon and logo

The icons, logos, colors and rules for using them are in [`brand`](brand). Edit
`brand/icon.svg` or `brand/menu-bar.svg`, then run `swift scripts/make-icon.swift`.

### Releasing

Change the version in `Resources/Info.plist`, then push a matching tag such as
`v0.2.0`. GitHub Actions builds the installer and publishes the release, and installed
copies offer the update within a day.

`SaibarRepository` in `Resources/Info.plist` names this repository, `0xAmo2/saibar`,
where installed copies look for updates. A fork should change it to its own.

## Limitations

- Prayer times use each country's official method: Umm al-Qura for Bahrain and Saudi
  Arabia, and the Kuwaiti and Qatari methods. They can differ from your mosque's by a
  minute or two.
- Special days follow the Umm al-Qura calendar, so Ramadan and Eid can start a day
  earlier or later than announced where you live.
- Music information comes from a private macOS framework, and song covers from YouTube
  Music's undocumented search. An update to either could break them.

## License

[MIT](LICENSE). Saibar is an independent project, not affiliated with Apple, Google,
YouTube, Anthropic or OpenAI. "Dynamic Island" describes the idea; Saibar isn't an
Apple product.
