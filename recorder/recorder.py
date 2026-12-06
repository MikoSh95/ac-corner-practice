"""M2: lap recorder + marker hotkeys for the Corner Practice app.

Reads AC shared memory, keeps a rolling buffer of the current lap, and on
hotkeys writes marker.json / command.json (atomically) into:

    %USERPROFILE%\\Documents\\Assetto Corsa\\corner_practice\\

Hotkeys (global):
    F9        Mark   - save marker at current position/speed
    F10       Teleport - ask the CSP Lua app to teleport to the marker
    F11       Clear marker
    Ctrl+C    quit

Requires: pip install keyboard
"""

from __future__ import annotations

import json
import os
import sys
import time
from collections import deque
from pathlib import Path

from ac_shmem import ACSharedMemory, _decode_wchar, try_connect

DOCS = Path(os.environ["USERPROFILE"]) / "Documents" / "Assetto Corsa" / "corner_practice"
MARKER_FILE = DOCS / "marker.json"
COMMAND_FILE = DOCS / "command.json"

SAMPLE_HZ = 60
BUFFER_SECONDS = 300  # keep up to 5 min of samples (one lap + margin)


def atomic_write_json(path: Path, data: dict) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_suffix(path.suffix + ".tmp")
    tmp.write_text(json.dumps(data, indent=1), encoding="utf-8")
    os.replace(tmp, path)


def main() -> int:
    import keyboard  # pip install keyboard (global hotkeys, Windows)

    DOCS.mkdir(parents=True, exist_ok=True)

    print("Waiting for Assetto Corsa...", flush=True)
    ac = None
    while ac is None:
        ac = try_connect()
        if ac is None:
            time.sleep(1.0)
    print("Connected.", flush=True)

    st = ac.static()
    track = _decode_wchar(st.track)
    car = _decode_wchar(st.carModel)
    print(f"track={track!r} car={car!r}")
    print(f"hotkeys: F9=mark F10=teleport F11=clear | IPC dir: {DOCS}")

    samples: deque[dict] = deque()
    marker: dict | None = None
    last_lap = -1
    last_packet = -1
    last_sample_t = 0.0
    last_status = None
    status_file = DOCS / "status.json"

    def snapshot(t: float, ph, gr) -> dict:
        return {
            "t": round(t, 4),
            "pos": [round(gr.carCoordinates[i], 3) for i in range(3)],
            "vel": [round(ph.velocity[i], 3) for i in range(3)],
            "speedKmh": round(ph.speedKmh, 2),
            "heading": round(ph.heading, 4),
            "gear": ph.gear,
            "rpms": ph.rpms,
            "gas": round(ph.gas, 3),
            "brake": round(ph.brake, 3),
            "steerAngle": round(ph.steerAngle, 4),
            "lap": gr.completedLaps,
            "sector": gr.currentSectorIndex,
        }

    last_hotkey_t = 0.0

    def on_mark():
        nonlocal marker, last_hotkey_t
        now = time.monotonic()
        if now - last_hotkey_t < 0.4:  # ignore key auto-repeat while held
            return
        last_hotkey_t = now
        if not samples:
            print("MARK: no samples yet", flush=True)
            return
        s = samples[-1]
        marker = {
            "track": track, "car": car,
            "t": s["t"], "pos": s["pos"], "vel": s["vel"],
            "speedKmh": s["speedKmh"], "heading": s["heading"],
            "gear": s["gear"], "rpms": s["rpms"],
            "gas": s["gas"], "brake": s["brake"], "steerAngle": s["steerAngle"],
            "setAt": time.strftime("%Y-%m-%d %H:%M:%S"),
        }
        atomic_write_json(MARKER_FILE, marker)
        print(f"MARK @ t={s['t']}s speed={s['speedKmh']} km/h pos={s['pos']} -> marker.json", flush=True)

    def on_teleport():
        nonlocal marker, last_hotkey_t
        now = time.monotonic()
        if now - last_hotkey_t < 0.4:
            return
        last_hotkey_t = now
        if marker is None:
            if MARKER_FILE.exists():
                marker = json.loads(MARKER_FILE.read_text(encoding="utf-8"))
            else:
                print("TELEPORT: no marker set (press F9 first)", flush=True)
                return
        atomic_write_json(COMMAND_FILE, {"cmd": "teleport", "seq": int(time.time() * 1000)})
        print(f"TELEPORT -> command.json (marker t={marker['t']}s, {marker['speedKmh']} km/h)", flush=True)

    def on_clear():
        nonlocal marker, last_hotkey_t
        now = time.monotonic()
        if now - last_hotkey_t < 0.4:
            return
        last_hotkey_t = now
        marker = None
        if MARKER_FILE.exists():
            MARKER_FILE.unlink()
        print("CLEAR: marker removed", flush=True)

    keyboard.add_hotkey("f9", on_mark)
    keyboard.add_hotkey("f10", on_teleport)
    keyboard.add_hotkey("f11", on_clear)

    with ac:
        while True:
            ph = ac.physics()
            gr = ac.graphics()
            now = time.monotonic()

            if status_file.exists():
                try:
                    txt = status_file.read_text(encoding="utf-8")
                    if txt != last_status:
                        last_status = txt
                        print(f"LUA status: {txt.strip()}", flush=True)
                except OSError:
                    pass
            if ph.packetId != last_packet:
                last_packet = ph.packetId
                if gr.status == 2 and now - last_sample_t >= 1.0 / SAMPLE_HZ:  # AC_LIVE
                    last_sample_t = now
                    samples.append(snapshot(now, ph, gr))
                    while samples and samples[0]["t"] < now - BUFFER_SECONDS:
                        samples.popleft()
                    if gr.completedLaps != last_lap:
                        last_lap = gr.completedLaps
                        print(f"lap {last_lap} started, lastLap={gr.iLastTime} ms, "
                              f"buffer={len(samples)} samples", flush=True)
            time.sleep(0.002)


if __name__ == "__main__":
    try:
        sys.exit(main())
    except KeyboardInterrupt:
        print("\nStopped.")
