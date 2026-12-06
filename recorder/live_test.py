"""M1 spike: live readout from Assetto Corsa shared memory.

Run AC with a Practice session on track, then run this script.
It prints speed, world position, heading, lap info and session at 10 Hz.

Usage:  python live_test.py
"""

from __future__ import annotations

import sys
import time

from ac_shmem import ACSharedMemory, _decode_wchar, try_connect


def main() -> int:
    print("Waiting for Assetto Corsa (shared memory)...", flush=True)
    ac = None
    while ac is None:
        ac = try_connect()
        if ac is None:
            time.sleep(1.0)
    print("Connected.", flush=True)

    last_packet = -1
    with ac:
        st = ac.static()
        print(f"track={_decode_wchar(st.track)!r} car={_decode_wchar(st.carModel)!r} "
              f"player={_decode_wchar(st.playerNick)!r} sectors={st.sectorCount}")
        print("status: 0=OFF(menu) 1=REPLAY 2=LIVE 3=PAUSE — drive on track for LIVE")
        while True:
            ph = ac.physics()
            gr = ac.graphics()
            if ph.packetId == last_packet:
                time.sleep(0.005)
                continue
            last_packet = ph.packetId
            x, y, z = gr.carCoordinates
            vx, vy, vz = ph.velocity
            speed_ms = (vx * vx + vy * vy + vz * vz) ** 0.5
            print(
                f"lap={gr.completedLaps:2d} sector={gr.currentSectorIndex} "
                f"speed={ph.speedKmh:6.1f} km/h ({speed_ms:5.1f} m/s) "
                f"pos=({x:8.1f},{y:7.1f},{z:8.1f}) heading={ph.heading:6.3f} "
                f"gear={ph.gear} rpm={ph.rpms:5d} status={gr.status} session={gr.session} "
                f"lastLap={gr.iLastTime}ms",
                flush=True,
            )
            time.sleep(0.1)


if __name__ == "__main__":
    try:
        sys.exit(main())
    except KeyboardInterrupt:
        print("\nStopped.")
