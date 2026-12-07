# AC Corner Practice

<img src="assets/icon.png" width="128" alt="Corner Practice logo" />

Practice a single corner or sector over and over in **Assetto Corsa 1** —
Gran Turismo 7 style. Drive a lap, mark a timestamp, and teleport back to that
exact spot with your recorded position, velocity, direction, gear **and tyre
temperatures**. After each teleport the car is held at the marker for a
configurable countdown (default **2 s**) so you can set the steering wheel
before launch.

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
3. Click the newest release (e.g. **v0.3.0**).
4. Under **Assets**, click **CornerPractice-0.3.0.zip** — the file downloads.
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
   | `F9`  | **Mark** — save marker (position, velocity, heading, gear, pedals, tyre temperatures) to `marker.json` |
   | `F10` | **Teleport** — car jumps back to the marker with the recorded state, is held there for the countdown (default 2 s, big timer in the app window), then released at the recorded speed |
   | `F11` | Clear the marker |

   During the countdown the car is pinned at the marker — use the time to put
   the steering wheel in the right position. Set the countdown to `0` in the
   settings for an instant release.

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

The same settings window has a **Countdown (s)** field — how long the car is
held at the marker after a teleport before it is released at the recorded
speed (default `2`, range 0–10, `0` = instant). Also persisted to
`settings.json`.

   The marker is also saved to
   `%USERPROFILE%\Documents\Assetto Corsa\corner_practice\marker.json`, so it
   survives game restarts.

## How it works

- **The Lua app (CSP, in-game)** reads the car state directly via
  `ac.getCar(...)` (position, velocity, gear, speed, per-wheel tyre
  temperatures) and hotkeys via `ac.isKeyPressed()`. On **F10** it calls
  `physics.setCarPosition(0, pos, dir)` + pins the car (position + zero
  velocity re-asserted every frame) for the configured countdown, then
  releases with `physics.setCarVelocity(0, vel)` + `physics.engageGear(0, gear)`
  (gear re-engaged again 0.25 s and 0.8 s later as a safety net, since the
  position reset drops it). Recorded tyre temperatures are restored with
  `physics.setTyresTemperature(...)` (core + inner/middle/outer surface, per
  wheel). Teleporting invalidates the current lap — expected; judge yourself
  by micro-sector times, not official laps.

## Troubleshooting

- **Hotkeys don't work** — make sure the game window has focus (the app reads
  in-game key state via CSP), or map wheel buttons with JoyToKey.
- **App not in the right-edge bar** — press `Ctrl+H`; check CSP settings →
  UI: General → "Hide apps taskbar" is off; fully restart AC after copying files.
- **Teleport does nothing / `setCarPosition: false`** — your CSP is too old;
  update to 0.3.x.
- **Car lands in neutral / wheelspin** — the gear is re-engaged on release and
  again 0.25 s and 0.8 s later; if it still drops to neutral, your CSP build may
  not fully support `physics.engageGear` for your car (e.g. H-shifter). The
  post-teleport countdown (default 2 s) also gives you time to straighten the
  wheel before launch.
- **Tyre temperatures reset after teleport** — they are restored from the
  marker (core + inner/middle/outer per wheel) via `physics.setTyresTemperature`;
  if your CSP is very old and lacks that function, the app skips it silently and
  only position/speed/gear are restored.
- **Teleported on game launch** — fixed in current version (stale commands are
  ignored at startup); update the Lua app.

## License

MIT — see [LICENSE](LICENSE).
