# Pulse

A set of black-glass desktop widgets for [Rainmeter](https://www.rainmeter.net/) on Windows 10/11:
square cards on a shared grid, Apple-style continuous corners, black glass, SF Pro type and smooth
animations. Everything idles at near-zero CPU, and animations only run while something moves.

![Pulse on the desktop](docs/screenshots/overview.jpg)

## Widgets

| Widget | Size | What it shows | Interactions |
| :--- | :--- | :--- | :--- |
| **CPU** · **Memory** | 1×1 | Usage ring that shifts colour with load, temperature¹, sparkline | Hover: busiest process |
| **dGPU** · **iGPU** | 1×1 | Per-GPU usage (Task Manager's method), temperature¹ | Hover: per-engine breakdown |
| **Battery** | 2×1 | Laptop plus Bluetooth devices and your phone (via Phone Link)², with charging state. Tiles slide in and out as devices connect | Scroll for a second row when more than 4 devices are connected · double-click: Bluetooth settings |
| **Network** | 1×1 | Download and upload speed with a graph | Hover: local IP · double-click: network settings |
| **Weather** | 1×1 | Current conditions, feels-like, high/low ([Open-Meteo](https://open-meteo.com/), no key) | |
| **Calendar** | 2×1 | Today plus the month grid (a 2×2 variant is included) | Scroll: change month · click the left side: back to today |
| **Media** | 2×2 | A turntable for whatever is playing (Spotify, a browser tab, any app in Windows' media controls)³: the cover art as a spinning picture disc, a progress ring and a tonearm that tracks the song. It takes the calendar's spot while music plays and hands it back when it stops | Click the record: play/pause · buttons: previous / next |
| **AI limits** · **GitHub** | 2×2 | One card, two pages. AI limits: 5-hour and weekly usage per Claude account (needs [cswap](#ai-limits)). GitHub: last 3 months of contributions, totals, public repos, best day (public data, no token) | Scroll: slide to the other page · hover: reset times · double-click: your GitHub profile |
| **Homelab** | 2×1 (card) and 4×1 (strip) | Your home server, from the homelab dashboard's read-only feed⁴: up or down, uptime, memory and temperature graphs, the number of new alerts with how many apps are up, the newest alert, Claude sessions, last backup. Says *Server down* when it doesn't answer, and keeps trying. The strip is a wide bar for the bottom of the screen (off in the layout: turn it on from Rainmeter) | Click ↻ to refresh now · *Clear alerts* · right-click: open the dashboard, or change the address and key |
| **Screen time** | 2×1 | Today's total, over a curved bar split between your top apps, with a legend² | Click: a full breakdown in the centre of the screen |
| **To Do** | 2×1½ | Open tasks from one Microsoft To Do list (your default *Tasks* list unless you pick another)², the number still to do, due dates (red overdue, blue today) | Pick the list at the top left · hover a task for its tick and bin, hold for its full title · *+* adds a task · scroll the list |
| **Control bar** | 2×½ | Power plan, Legion mode¹, temp-file cleaner, Galaxy Buds battery², Quick Share | Click an icon to open its options in place |
| **Clock** | | macOS lock-screen style date and time. When it appears, and as digits change, it can flip or draw itself in (trace, write, neon, liquid, brush, dissolve) | Right-click: pick the animation · double-click: Clock app |
| **Photos** | 1×1, two cards | Square photos from a folder you choose, always in greyscale, a new one every hour; the two cards never show the same photo | Right-click: next photo, choose the folder · scroll: hide the photo (and back) |

¹ Lenovo Legion / LOQ laptops only (read from Lenovo's GameZone WMI interface).
² Needs the [helper](#the-helper-optional).
⁴ Needs the homelab dashboard (its Widgets page makes a read-only key). Put the address and key in `@Resources\Homelab.inc`, or right-click the card; the file is kept when Pulse updates. Behind Cloudflare Access, add a service token there too.
³ Needs the WindowsNowPlaying plugin (by deathcrafter, from the Rainmeter forums). To check a "playing" stream that has no length, it listens to the speaker output level (never the microphone).

## Screenshots

| Left column | Right column |
| :---: | :---: |
| ![Calendar, AI limits and GitHub](docs/screenshots/left-column.jpg) | ![Battery, CPU, memory, GPUs, network, weather, control bar and screen time](docs/screenshots/right-column.jpg) |

**Screen time breakdown**: click the screen time card for today by hour, the last 7 days and your most used apps.

![Screen time detail](docs/screenshots/screen-time-detail.jpg)

**Control bar**: each icon opens its options inside the same card. Here, power plans:

![Control bar with power plans open](docs/screenshots/control-bar-open.jpg)

## Install

1. Install [Rainmeter 4.5+](https://www.rainmeter.net/).
2. Download `Pulse_x.y.z.rmskin` from [Releases](../../releases) and double-click it. Keep **Apply included layout** ticked.
3. **Media card:** install the WindowsNowPlaying plugin (see ³ above). Without it the media card stays hidden and the calendar shows as usual.
4. **Blur (off by default):** the cards are tinted black glass drawn by Rainmeter itself. The [FrostedGlass](https://github.com/TheAzack9/FrostedGlass) blur is switched off (`Disabled=1` under `[Glass]` in `@Resources\Theme.inc`): on recent Windows 11 builds its layer doesn't blur, and Windows rounds it to its own smaller corner, so it shows as a dark box past the card corners. To try it anyway, install the plugin and remove that line.
5. **Font:** the widgets use **SF Pro Display** (Regular, Medium, Bold). Install it, or use another font by changing `Font`, `FontSemi` and `FontNumber` in `@Resources\Theme.inc` (and the two faces in `Clock\Clock.ini`), e.g. `Segoe UI Variable Display`.
6. Optional: install [the helper](#the-helper-optional) for temperatures, devices, screen time and more.

The layout is made for **1920×1080 at 125% scaling** with the taskbar at the top. On other screens, drag the widgets where you want them. To resize everything, change `S` (the scale) in `@Resources\Theme.inc`.

## The helper (optional)

`PulseTemps.exe` is a small background program (C#, source included) that feeds the widgets data Rainmeter can't read itself. It writes everything to `HKCU\Software\Pulse`.

| Feature | Details |
| :--- | :--- |
| CPU/GPU temperatures, Legion mode | Lenovo GameZone WMI (Legion/LOQ only; needs admin) |
| Device batteries | Bluetooth device properties plus Phone Link's phone card, every 2 s |
| Location | Windows Location, every 15 min, so the weather follows you |
| Screen time | Foreground app every ~2 s, not counting idle time. Stored only on this PC in `%LOCALAPPDATA%\Pulse\ScreenTime` |
| To Do tasks | Reads the Microsoft To Do app's own local database (a copy, so the app is never locked). No sign-in, but it's only as fresh as the app's last sync on this PC; the card shows how old it is when it's over a day. With several accounts signed in, set `HKCU\Software\Pulse\ToDoAccount` to the account's folder name under `…\Microsoft.Todos_8wekyb3d8bbwe\LocalState\AccountsRoot`; otherwise the most recently synced account is used |
| Card corners | Clips each card's window to its rounded shape (`Radius` in `Theme.inc`) |
| Desktop icons | Moves any desktop icon that lands under a widget to the nearest free spot (skipped with auto-arrange) |
| Edge bumps | Cursor on the left screen edge opens Widgets; the right edge opens the notification centre. Only while you're on the desktop, never over an app |

**Install:** from an **admin** PowerShell:

```powershell
cd "$env:USERPROFILE\Documents\Rainmeter\Skins\Pulse\@Resources\PulseTemps"
powershell -ExecutionPolicy Bypass -File install-helper.ps1
```

It copies the helper to `C:\Program Files\PulseTemps` and adds a scheduled task that starts it at every sign-in with admin rights (Lenovo's WMI needs them). Remove it with `install-helper.ps1 -Uninstall`.

`PulseAct.exe` runs at user level and handles the control bar's actions (switch power plan, ask the helper for a Legion mode, measure and clean `%TEMP%`).

## Configure

Right-click any widget and choose **Pulse settings...** for one window with all of it: widgets on and off, copies on other monitors (scaled to fit), corners and opacity, the clock's animation, photo folders, the weather's place, the Homelab address and key, and your GitHub username. Or edit the files:

| What | Where |
| :--- | :--- |
| GitHub username | `User=` in `Stack\Stack.ini` (and in `GitHub\GitHub.ini` if you use the standalone card) |
| Weather location without the helper | `Lat` / `Lon` in `@Resources\Location.inc` |
| Scale, corner radius (`Radius`, default 17), colours, card tint (`Ground`), fonts, blur on/off | `@Resources\Theme.inc` |
| Power plans in the control bar | `PLANS` in `@Resources\ControlBar.lua` and the plan buttons in `Control\Control.ini` (the third is Lenovo's *Legion Performance Mode*) |

### AI limits

Claude rows come from `cswap list --json` (`claude-swap`, a multi-account switcher for Claude Code; it must be on your `PATH`), run every minute. Without it, the AI page is empty.

## Privacy

Nothing leaves your PC except requests to Open-Meteo (your rounded coordinates, for the weather) and GitHub (the public profile you set). Screen time, your To Do tasks and everything else the helper collects stays in your user registry and `%LOCALAPPDATA%\Pulse`.

## Build

```powershell
powershell -ExecutionPolicy Bypass -File tools\build.ps1
```

This compiles both helpers with the C# compiler built into Windows (.NET Framework 4.x) and writes `dist\Pulse_<version>.rmskin`. The version comes from `RMSKIN.ini`.

## Credits

- Blur (optional, off by default): [FrostedGlass](https://github.com/TheAzack9/FrostedGlass) by theAzack9 and contributors
- Media: the WindowsNowPlaying plugin by deathcrafter
- Weather: [Open-Meteo](https://open-meteo.com/)
- Icons: Segoe Fluent Icons; brand logos belong to their owners

## License

[MIT](LICENSE)
