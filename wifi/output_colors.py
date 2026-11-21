"""Console colors for the Wi-Fi scripts."""

import os
import sys


CYAN = 96
MAGENTA = 95
GREEN = 92
YELLOW = 93
RED = 91


def color(text: str, code: int) -> str:
    if not sys.stdout.isatty() or "NO_COLOR" in os.environ:
        return text

    if os.name == "nt":
        import ctypes
        import msvcrt
        from ctypes import wintypes

        handle = wintypes.HANDLE(msvcrt.get_osfhandle(sys.stdout.fileno()))
        mode = wintypes.DWORD()
        kernel = ctypes.windll.kernel32
        if not kernel.GetConsoleMode(handle, ctypes.byref(mode)):
            return text
        if not mode.value & 4 and not kernel.SetConsoleMode(handle, mode.value | 4):
            return text

    return f"\x1b[{code}m{text}\x1b[0m"