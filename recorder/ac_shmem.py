"""Assetto Corsa shared-memory reader (AC1).

Maps the three read-only shared memory pages published by acs.exe:
  Local\\acpmf_physics   -> SPageFilePhysics  (per physics step: speed, velocity, heading, ...)
  Local\\acpmf_graphics  -> SPageFileGraphic  (HUD rate: position, lap timing, session, ...)
  Local\\acpmf_static    -> SPageFileStatic   (session constants: track, car, player, ...)

Struct layouts follow Kunos' shared-memory documentation with #pragma pack(4).
wchar_t fields are read as uint16 arrays (2 bytes per char on Windows).
"""

from __future__ import annotations

import ctypes
import mmap
from ctypes import (Structure, c_float, c_int, c_uint16, c_uint32, c_void_p,
                    c_wchar_p, sizeof, windll)

FILE_MAP_READ = 0x0004


def _map_exists(tagname: str) -> bool:
    """True if the named shared memory map already exists (i.e. AC is running).

    Uses OpenFileMapping (read-only probe) so we never *create* the mapping
    ourselves — mmap(tagname=...) would create it and could clash with acs.exe.
    """
    kernel32 = windll.kernel32
    kernel32.OpenFileMappingW.restype = c_void_p
    kernel32.OpenFileMappingW.argtypes = [c_uint32, c_int, c_wchar_p]
    handle = kernel32.OpenFileMappingW(FILE_MAP_READ, False, tagname)
    if handle:
        kernel32.CloseHandle(handle)
        return True
    return False

PACK = 4


def _wchar(n: int):
    return c_uint16 * n


class SPageFilePhysics(Structure):
    _pack_ = PACK
    _fields_ = [
        ("packetId", c_int),
        ("gas", c_float),
        ("brake", c_float),
        ("fuel", c_float),
        ("gear", c_int),
        ("rpms", c_int),
        ("steerAngle", c_float),
        ("speedKmh", c_float),
        ("velocity", c_float * 3),
        ("accG", c_float * 3),
        ("wheelSlip", c_float * 4),
        ("wheelLoad", c_float * 4),
        ("wheelsPressure", c_float * 4),
        ("wheelAngularSpeed", c_float * 4),
        ("tyreWear", c_float * 4),
        ("tyreDirtyLevel", c_float * 4),
        ("tyreCoreTemperature", c_float * 4),
        ("camberRAD", c_float * 4),
        ("suspensionTravel", c_float * 4),
        ("drs", c_float),
        ("tc", c_float),
        ("heading", c_float),
        ("pitch", c_float),
        ("roll", c_float),
        ("cgHeight", c_float),
        ("carDamage", c_float * 5),
        ("numberOfTyresOut", c_int),
        ("pitLimiterOn", c_int),
        ("abs", c_float),
        ("kersCharge", c_float),
        ("kersInput", c_float),
        ("autoShifterOn", c_int),
        ("rideHeight", c_float * 2),
        ("turboBoost", c_float),
        ("ballast", c_float),
        ("airDensity", c_float),
    ]


class SPageFileGraphic(Structure):
    _pack_ = PACK
    _fields_ = [
        ("packetId", c_int),
        ("status", c_int),
        ("session", c_int),
        ("currentTime", _wchar(15)),
        ("lastTime", _wchar(15)),
        ("bestTime", _wchar(15)),
        ("split", _wchar(15)),
        ("completedLaps", c_int),
        ("position", c_int),
        ("iCurrentTime", c_int),
        ("iLastTime", c_int),
        ("iBestTime", c_int),
        ("sessionTimeLeft", c_float),
        ("distanceTraveled", c_float),
        ("isInPit", c_int),
        ("currentSectorIndex", c_int),
        ("lastSectorTime", c_int),
        ("numberOfLaps", c_int),
        ("tyreCompound", _wchar(33)),
        ("replayTimeMultiplier", c_float),
        ("normalizedCarPosition", c_float),
        ("carCoordinates", c_float * 3),
        ("penaltyTime", c_float),
        ("flag", c_int),
        ("idealLineOn", c_int),
        ("isInPitLane", c_int),
        ("surfaceGrip", c_float),
        # tail of the struct (mandatoryPitDone, wind, assists, ...) not needed yet
    ]


class SPageFileStatic(Structure):
    _pack_ = PACK
    _fields_ = [
        ("smVersion", _wchar(15)),
        ("acVersion", _wchar(15)),
        ("numberOfSessions", c_int),
        ("numCars", c_int),
        ("carModel", _wchar(33)),
        ("track", _wchar(33)),
        ("playerName", _wchar(33)),
        ("playerSurname", _wchar(33)),
        ("playerNick", _wchar(33)),
        ("sectorCount", c_int),
        ("maxTorque", c_float),
        ("maxPower", c_float),
        ("maxRpm", c_int),
        ("maxFuel", c_float),
        ("suspensionMaxTravel", c_float * 4),
        ("tyreRadius", c_float * 4),
        ("maxTurboBoost", c_float),
        ("airTemp", c_float),
        ("roadTemp", c_float),
        ("penaltiesEnabled", c_int),
        ("aidFuelRate", c_float),
        ("aidTireRate", c_float),
        ("aidMechanicalDamage", c_float),
        ("aidAllowTyreBlankets", c_int),
        ("aidStability", c_float),
        ("aidAutoClutch", c_int),
        ("aidAutoBlip", c_int),
    ]


def _decode_wchar(arr) -> str:
    """Decode a c_uint16 wchar_t array into a Python string (up to NUL)."""
    chars = []
    for v in arr:
        if v == 0:
            break
        chars.append(chr(v))
    return "".join(chars)


class ACSharedMemory:
    """Context manager that maps the three AC shared memory pages."""

    MAPS = {
        "physics": ("Local\\acpmf_physics", SPageFilePhysics),
        "graphics": ("Local\\acpmf_graphics", SPageFileGraphic),
        "static": ("Local\\acpmf_static", SPageFileStatic),
    }

    def __init__(self):
        self._maps: dict[str, mmap.mmap] = {}
        self._structs: dict[str, Structure] = {}

    def __enter__(self) -> "ACSharedMemory":
        for key, (tagname, stype) in self.MAPS.items():
            if not _map_exists(tagname):
                raise OSError(f"shared memory map not found: {tagname} (is AC on track?)")
            size = sizeof(stype)
            try:
                m = mmap.mmap(-1, size, tagname=tagname)
            except OSError:
                # Some AC builds create the mapping slightly larger.
                m = mmap.mmap(-1, 8192, tagname=tagname)
            self._maps[key] = m
            self._structs[key] = stype.from_buffer(m)
        return self

    def __exit__(self, *exc):
        for m in self._maps.values():
            m.close()
        self._maps.clear()
        self._structs.clear()

    @property
    def available(self) -> bool:
        return bool(self._maps)

    def physics(self) -> SPageFilePhysics:
        return self._structs["physics"]

    def graphics(self) -> SPageFileGraphic:
        return self._structs["graphics"]

    def static(self) -> SPageFileStatic:
        return self._structs["static"]


def try_connect() -> ACSharedMemory | None:
    """Return a connected ACSharedMemory, or None if AC is not running."""
    try:
        return ACSharedMemory().__enter__()
    except (OSError, FileNotFoundError):
        return None


if __name__ == "__main__":
    for key, (tag, st) in ACSharedMemory.MAPS.items():
        print(f"{key:9s} {tag:28s} sizeof={sizeof(st)}")
