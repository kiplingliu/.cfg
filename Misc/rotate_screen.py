"""Rotate a Windows display using the Win32 API (no third-party packages).

Usage:
    python rotate_screen.py 90              # rotate primary monitor to 90 degrees
    python rotate_screen.py 0               # back to normal landscape
    python rotate_screen.py 180 -m 2        # rotate monitor #2 (see --list)
    python rotate_screen.py --list          # show monitors and current rotation
    python rotate_screen.py 270 --temporary # don't save to registry (reverts on reboot)

Angles: 0 = Landscape, 90 = Portrait, 180 = Landscape (flipped), 270 = Portrait (flipped)
"""

import argparse
import ctypes
import sys
from ctypes import wintypes

user32 = ctypes.WinDLL("user32", use_last_error=True)

# --- Constants -------------------------------------------------------------
ENUM_CURRENT_SETTINGS = 0xFFFFFFFF
DM_DISPLAYORIENTATION = 0x00000080
DM_PELSWIDTH = 0x00080000
DM_PELSHEIGHT = 0x00100000
CDS_UPDATEREGISTRY = 0x00000001
DISPLAY_DEVICE_ATTACHED_TO_DESKTOP = 0x00000001
DISPLAY_DEVICE_PRIMARY_DEVICE = 0x00000004

ANGLE_TO_DMDO = {0: 0, 90: 1, 180: 2, 270: 3}
DMDO_TO_ANGLE = {v: k for k, v in ANGLE_TO_DMDO.items()}

DISP_CHANGE = {
    0: "Success",
    1: "Restart required for the change to take effect",
    -1: "The display driver failed the specified graphics mode",
    -2: "The graphics mode is not supported",
    -3: "Unable to write settings to the registry",
    -4: "Invalid flags",
    -5: "Invalid parameter",
    -6: "Not supported on a DualView-capable system",
}


# --- Structures ------------------------------------------------------------
class POINTL(ctypes.Structure):
    _fields_ = [("x", wintypes.LONG), ("y", wintypes.LONG)]


class DEVMODEW(ctypes.Structure):
    # Display-device variant of the DEVMODEW union layout.
    _fields_ = [
        ("dmDeviceName", wintypes.WCHAR * 32),
        ("dmSpecVersion", wintypes.WORD),
        ("dmDriverVersion", wintypes.WORD),
        ("dmSize", wintypes.WORD),
        ("dmDriverExtra", wintypes.WORD),
        ("dmFields", wintypes.DWORD),
        ("dmPosition", POINTL),
        ("dmDisplayOrientation", wintypes.DWORD),
        ("dmDisplayFixedOutput", wintypes.DWORD),
        ("dmColor", ctypes.c_short),
        ("dmDuplex", ctypes.c_short),
        ("dmYResolution", ctypes.c_short),
        ("dmTTOption", ctypes.c_short),
        ("dmCollate", ctypes.c_short),
        ("dmFormName", wintypes.WCHAR * 32),
        ("dmLogPixels", wintypes.WORD),
        ("dmBitsPerPel", wintypes.DWORD),
        ("dmPelsWidth", wintypes.DWORD),
        ("dmPelsHeight", wintypes.DWORD),
        ("dmDisplayFlags", wintypes.DWORD),
        ("dmDisplayFrequency", wintypes.DWORD),
        ("dmICMMethod", wintypes.DWORD),
        ("dmICMIntent", wintypes.DWORD),
        ("dmMediaType", wintypes.DWORD),
        ("dmDitherType", wintypes.DWORD),
        ("dmReserved1", wintypes.DWORD),
        ("dmReserved2", wintypes.DWORD),
        ("dmPanningWidth", wintypes.DWORD),
        ("dmPanningHeight", wintypes.DWORD),
    ]


class DISPLAY_DEVICEW(ctypes.Structure):
    _fields_ = [
        ("cb", wintypes.DWORD),
        ("DeviceName", wintypes.WCHAR * 32),
        ("DeviceString", wintypes.WCHAR * 128),
        ("StateFlags", wintypes.DWORD),
        ("DeviceID", wintypes.WCHAR * 128),
        ("DeviceKey", wintypes.WCHAR * 128),
    ]


user32.EnumDisplayDevicesW.argtypes = [
    wintypes.LPCWSTR, wintypes.DWORD, ctypes.POINTER(DISPLAY_DEVICEW), wintypes.DWORD]
user32.EnumDisplayDevicesW.restype = wintypes.BOOL
user32.EnumDisplaySettingsW.argtypes = [
    wintypes.LPCWSTR, wintypes.DWORD, ctypes.POINTER(DEVMODEW)]
user32.EnumDisplaySettingsW.restype = wintypes.BOOL
user32.ChangeDisplaySettingsExW.argtypes = [
    wintypes.LPCWSTR, ctypes.POINTER(DEVMODEW), wintypes.HWND, wintypes.DWORD, wintypes.LPVOID]
user32.ChangeDisplaySettingsExW.restype = wintypes.LONG


# --- Helpers ---------------------------------------------------------------
def get_monitors():
    """Return a list of (device_name, description, is_primary) for active displays."""
    monitors = []
    i = 0
    while True:
        dd = DISPLAY_DEVICEW()
        dd.cb = ctypes.sizeof(dd)
        if not user32.EnumDisplayDevicesW(None, i, ctypes.byref(dd), 0):
            break
        if dd.StateFlags & DISPLAY_DEVICE_ATTACHED_TO_DESKTOP:
            monitors.append((dd.DeviceName, dd.DeviceString,
                             bool(dd.StateFlags & DISPLAY_DEVICE_PRIMARY_DEVICE)))
        i += 1
    return monitors


def get_current_mode(device_name):
    dm = DEVMODEW()
    dm.dmSize = ctypes.sizeof(dm)
    if not user32.EnumDisplaySettingsW(device_name, ENUM_CURRENT_SETTINGS, ctypes.byref(dm)):
        raise OSError(f"Could not read display settings for {device_name}")
    return dm


def rotate(device_name, angle, persist=True):
    dm = get_current_mode(device_name)
    new_orient = ANGLE_TO_DMDO[angle]

    # Switching between landscape and portrait requires swapping width/height.
    if (dm.dmDisplayOrientation + new_orient) % 2 == 1:
        dm.dmPelsWidth, dm.dmPelsHeight = dm.dmPelsHeight, dm.dmPelsWidth

    dm.dmDisplayOrientation = new_orient
    dm.dmFields = DM_DISPLAYORIENTATION | DM_PELSWIDTH | DM_PELSHEIGHT

    flags = CDS_UPDATEREGISTRY if persist else 0
    result = user32.ChangeDisplaySettingsExW(device_name, ctypes.byref(dm), None, flags, None)
    return result


# --- CLI -------------------------------------------------------------------
def main():
    if sys.platform != "win32":
        sys.exit("This script only works on Windows.")

    parser = argparse.ArgumentParser(description="Rotate a Windows display.")
    parser.add_argument("angle", nargs="?", type=int, choices=[0, 90, 180, 270],
                        help="Rotation angle in degrees")
    parser.add_argument("-m", "--monitor", type=int,
                        help="Monitor number from --list (default: primary)")
    parser.add_argument("-l", "--list", action="store_true",
                        help="List monitors and their current rotation")
    parser.add_argument("-t", "--temporary", action="store_true",
                        help="Don't save the change to the registry")
    args = parser.parse_args()

    monitors = get_monitors()
    if not monitors:
        sys.exit("No active displays found.")

    if args.list or args.angle is None:
        for idx, (name, desc, primary) in enumerate(monitors, 1):
            dm = get_current_mode(name)
            angle = DMDO_TO_ANGLE.get(dm.dmDisplayOrientation, "?")
            tag = " (primary)" if primary else ""
            print(f"{idx}: {name}  {desc}{tag}  "
                  f"{dm.dmPelsWidth}x{dm.dmPelsHeight}  rotation={angle}°")
        if args.angle is None:
            return

    if args.monitor is not None:
        if not 1 <= args.monitor <= len(monitors):
            sys.exit(f"Monitor must be between 1 and {len(monitors)}.")
        device = monitors[args.monitor - 1][0]
    else:
        device = next((m[0] for m in monitors if m[2]), monitors[0][0])

    result = rotate(device, args.angle, persist=not args.temporary)
    msg = DISP_CHANGE.get(result, f"Unknown error ({result})")
    if result == 0:
        print(f"Rotated {device} to {args.angle}°.")
    else:
        sys.exit(f"Failed to rotate {device}: {msg}")


if __name__ == "__main__":
    main()
