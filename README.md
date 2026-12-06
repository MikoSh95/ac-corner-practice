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
| Windows | 10/11 (shared memory is Windows-only) |
| Assetto Corsa 1 (Steam) | any recent patch — **AC Evo is not supported** |
| Custom Shaders Patch (CSP) | **0.3.x preview** (needs `physics.setCarPosition` / `setCarVelocity`, added in 0.3.0-preview124+) |
| Python | **3.12 (64-bit)** — 3.12.7 is the version tested and proven working; 3.10+ should also work. Install via pyenv or python.org |
| Python package | `keyboard` (global hotkeys) |

Offline (single-player) sessions only — CSP ignores teleport calls online.

## Installation

1. **Install CSP** via Content Manager if you don't have it, and update it to
   the latest 0.3.x preview (Content Manager → CSP).
2. **Install the in-game Lua app**: copy the `lua/CornerPractice` folder into
   `<Steam>\steamapps\common\assettocorsa\apps\lua\` so you have
   `apps\lua\CornerPractice\manifest.ini` and `CornerPractice.lua`.
3. **Enable the app**: Content Manager → **Content → Miscellaneous → Lua Apps**
   → tick **Corner Practice**.
4. **Install the recorder**:
   ```
   python -m venv .venv
   .venv\Scripts\pip install -r requirements.txt     # just: keyboard
   cd recorder
   ```

## Usage

1. Start AC via Content Manager, enter a **Practice** session, and get on track.
2. In-game, open the app window: move the mouse to the **right edge** of the
   screen and click **Corner Practice** (if the bar is hidden, press `Ctrl+H`).
   The window shows live debug info (marker, last event, teleport result).
3. In a terminal, run the recorder:
   ```
   .venv\Scripts\python recorder.py
   ```
4. Drive. Use the hotkeys:

   | Key | Action |
   |---|---|
   | `F9`  | **Mark** — save marker (position, velocity, heading, gear, pedals) to `marker.json` |
   | `F10` | **Teleport** — car jumps back to the marker with recorded state |
   | `F11` | Clear the marker |

   **Wheel/button-box mapping:** if you don't want to reach for the keyboard
   mid-corner, map `F9`/`F10`/`F11` to buttons on your wheel or button box with
   a tool like [JoyToKey](https://joytokey.net/en/) — the recorder listens for
   global key presses, so any device that emits them works.

   The recorder writes JSON files into
   `%USERPROFILE%\Documents\Assetto Corsa\corner_practice\` and the Lua app
   watches that folder (atomic writes, so no partial reads).

5. `python live_test.py` is a minimal live-telemetry viewer (speed/position/
   lap) useful for verifying the shared-memory connection.

## How it works

- **Recorder (Python)** reads AC's read-only shared memory
  (`Local\acpmf_physics` / `acpmf_graphics` / `acpmf_static`) via `mmap` +
  `ctypes`, keeps a rolling lap buffer, and on hotkeys writes
  `marker.json` / `command.json`.
- **Lua app (CSP, in-game)** polls the same folder and on `teleport` calls
  `physics.setCarPosition(0, pos, dir)` + `physics.setCarVelocity(0, vel)`
  + `physics.engageGear(0, gear)` (gear re-engaged 0.25 s later as a safety
  net). Teleporting invalidates the current lap — expected; judge yourself by
  micro-sector times, not official laps.

See [docs/implementation-plan.md](docs/implementation-plan.md) for the full
architecture and build notes.

## Troubleshooting

- **Recorder waits forever on "Waiting for Assetto Corsa..."** — you must be on
  track in a session (not the menu); the shared memory maps only exist then.
- **App not in the right-edge bar** — press `Ctrl+H`; check CSP settings →
  UI: General → "Hide apps taskbar" is off; fully restart AC after copying files.
- **Teleport does nothing / `setCarPosition: false`** — your CSP is too old;
  update to 0.3.x.
- **Car lands in neutral / wheelspin** — make sure you restarted `recorder.py`
  after updating, so markers include the `gear` field.
- **Teleported on game launch** — fixed in current version (stale commands are
  ignored at startup); update the Lua app.

## License

MIT — see [LICENSE](LICENSE).
