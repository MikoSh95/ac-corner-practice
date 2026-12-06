# AC Corner Practice

<img src="assets/icon.png" width="128" alt="Corner Practice logo" />

Practice a single corner or sector over and over in **Assetto Corsa 1** —
Gran Turismo 7 style. Drive a lap, mark a timestamp, and teleport back to that
exact spot with your recorded position, velocity, direction and gear.

```
drive lap → F9 (mark) → F10 (teleport back to the marker) → repeat
```

📺 **Demo:** full-quality video on [YouTube](https://www.youtube.com/watch?v=EiKzeeGX_-4), or watch the GIF below:

![Corner Practice demo](assets/demo.gif)

## Requirements

| Component | Version |
|---|---|
| Windows | 10/11 |
| Assetto Corsa 1 (Steam) | any recent patch — **AC Evo is not supported** |
| Custom Shaders Patch (CSP) | **0.3.x preview** (needs `physics.setCarPosition` / `setCarVelocity`, added in 0.3.0-preview124+) |

Offline (single-player) sessions only — CSP ignores teleport calls online.

## Installation

### Downloading (no GitHub experience needed)

1. Open https://github.com/MikoSh95/ac-corner-practice in your browser.
2. On the repo page, look at the right-hand side — click **Releases** (or scroll
   down to the "Releases" section).
3. Click the newest release (e.g. **v0.2.1**).
4. Under **Assets**, click **CornerPractice-0.2.1.zip** — the file downloads.
5. Drag that `.zip` file onto the **Content Manager** window — done, it installs itself.

### Setup

1. **Install CSP** via Content Manager if you don't have it, and update it to
   the latest 0.3.x preview (Content Manager → CSP).
2. **Install the app** — two options:
   - **Drag & drop (recommended):** download the `CornerPractice-<version>.zip`
     asset from the [latest GitHub release](https://github.com/MikoSh95/ac-corner-practice/releases)
     and drop it onto the Content Manager window.
   - **Manual:** copy the `lua/CornerPractice` folder into
     `<Steam>\steamapps\common\assettocorsa\apps\lua\` so you have
     `apps\lua\CornerPractice\` with `manifest.ini`, `CornerPractice.lua` and `icon.png`.

   To build the zip yourself: `.\scripts\package.ps1` (Windows) — it reads the
   version from `manifest.ini`.
3. **Enable the app**: Content Manager → **Content → Miscellaneous → Lua Apps**
   → tick **Corner Practice**.

No external scripts, no terminal, no Python environment needed.

## Usage

1. Start AC via Content Manager, enter a **Practice** session, and get on track.
2. Open the app window: move the mouse to the **right edge** of the screen and
   click **Corner Practice** (if the bar is hidden, press `Ctrl+H`). The window
   shows live debug info (marker, last event, teleport result).
3. Drive. Use the hotkeys:

   | Key | Action |
   |---|---|
   | `F9`  | **Mark** — save marker (position, velocity, heading, gear, pedals) to `marker.json` |
   | `F10` | **Teleport** — car jumps back to the marker with recorded state |
   | `F11` | Clear the marker |

   **Wheel/button-box mapping:** if you don't want to reach for the keyboard
   mid-corner, map the hotkeys to buttons on your wheel or button box with
   a tool like [JoyToKey](https://joytokey.net/en/) — the app listens for
   in-game key presses, so any device that emits them works.

### Custom hotkeys

The keys are user-definable — no reinstall needed. Open the **Corner Practice**
window in-game and click the **gear icon (settings)**:

![Custom hotkeys settings](assets/settings.png)

Type any key name from the game's key list (e.g. `F9`, `G`, `H`, `Space`) into
the Mark / Teleport / Clear fields. The choice is saved to
`Documents\Assetto Corsa\corner_practice\settings.json` and survives restarts.
The main window always shows which keys are currently active.

   The marker is also saved to
   `%USERPROFILE%\Documents\Assetto Corsa\corner_practice\marker.json`, so it
   survives game restarts.

## How it works

- **The Lua app (CSP, in-game)** reads the car state directly via
  `ac.getCarState(0)` (position, velocity, gear, speed) and hotkeys via
  `ac.isKeyPressed()`. On **F10** it calls `physics.setCarPosition(0, pos, dir)`
  + `physics.setCarVelocity(0, vel)` + `physics.engageGear(0, gear)` (gear
  re-engaged 0.25 s later as a safety net). Teleporting invalidates the current
  lap — expected; judge yourself by micro-sector times, not official laps.

See [docs/implementation-plan.md](docs/implementation-plan.md) for the full
architecture and build notes.

## Troubleshooting

- **Hotkeys don't work** — make sure the game window has focus (the app reads
  in-game key state via CSP), or map wheel buttons with JoyToKey.
- **App not in the right-edge bar** — press `Ctrl+H`; check CSP settings →
  UI: General → "Hide apps taskbar" is off; fully restart AC after copying files.
- **Teleport does nothing / `setCarPosition: false`** — your CSP is too old;
  update to 0.3.x.
- **Car lands in neutral / wheelspin** — the gear is re-engaged 0.25 s and 0.8 s
  after the teleport; if it still drops to neutral, your CSP build may not fully
  support `physics.engageGear` for your car (e.g. H-shifter).
- **Teleported on game launch** — fixed in current version (stale commands are
  ignored at startup); update the Lua app.

## License

MIT — see [LICENSE](LICENSE).
