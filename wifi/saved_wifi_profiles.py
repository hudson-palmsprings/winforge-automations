"""List saved Windows Wi-Fi profiles and explain how to open Manage known networks."""

import os
import subprocess
from pathlib import Path

from output_colors import CYAN, RED, YELLOW, color


def main() -> int:
    if os.name != "nt":
        print(color("This script requires Windows.", RED))
        return 2

    try:
        netsh = Path(os.environ["SystemRoot"]) / "System32" / "netsh.exe"
        print(color("Saved Wi-Fi profiles:", CYAN), flush=True)
        listing = subprocess.run([netsh, "wlan", "show", "profiles"])
        if listing.returncode:
            print(color("Windows could not list saved Wi-Fi profiles. See the message above.", RED))
            return 1

        profile = input(color("Saved Wi-Fi profile name (usually the SSID): ", CYAN))
        if not profile.strip() or any(char in profile for char in '"*?'):
            print(color('Enter a profile name without double quotes or wildcards (* or ?).', YELLOW))
            return 2

        result = subprocess.run([netsh, "wlan", "show", "profile", f"name={profile}", "key=clear"])
        if result.returncode:
            print(color("Windows could not look up the profile. See the message above.", RED))
            return 1

        # os.startfile("ms-settings:network-wifisettings")
        print(color("Press Windows + R, type ms-settings:network-wifisettings, then press Enter.", CYAN))
        print(color("In Manage known networks, select your network, then select Show next to Wi-Fi network password.", CYAN))
    except (EOFError, KeyboardInterrupt):
        print(color("\nCanceled.", YELLOW))
        return 2
    except OSError as error:
        print(color(f"Could not run the Windows lookup: {error}", RED))
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())