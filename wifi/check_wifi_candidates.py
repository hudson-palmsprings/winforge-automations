"""List visible Wi-Fi networks and connect using a saved Windows profile."""

import os
import re
import subprocess
import time
from pathlib import Path

from output_colors import CYAN, GREEN, MAGENTA, RED, YELLOW, color


SSID_LINE = re.compile(r"^[ \t]*SSID[ \t]+[0-9]+[ \t]*: (.*)$", re.MULTILINE)
LOCATION_SETTINGS = "ms-settings:privacy-location"
CONNECTION_TIMEOUT = 15


def list_networks(netsh: Path) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        [netsh, "wlan", "show", "networks"],
        capture_output=True,
        encoding="oem",
        errors="replace",
    )


def needs_location(result: subprocess.CompletedProcess[str]) -> bool:
    details = f"{result.stdout}\n{result.stderr}".casefold()
    return result.returncode != 0 and (
        LOCATION_SETTINGS in details or "need location permission" in details
    )


def connected_to(netsh: Path, ssid: str) -> bool | None:
    result = subprocess.run(
        [netsh, "wlan", "show", "interfaces"],
        capture_output=True,
        encoding="oem",
        errors="replace",
        timeout=3,
    )
    if result.returncode:
        return None

    connected = False
    for line in result.stdout.splitlines():
        field, separator, value = line.partition(":")
        if not separator:
            continue
        field = field.strip().casefold()
        if field == "name":
            connected = False
        elif field == "state":
            connected = value.strip().casefold() == "connected"
        elif field == "ssid" and connected and value.removeprefix(" ") == ssid:
            return True
    return False


def main() -> int:
    if os.name != "nt":
        print(color("This script requires Windows.", RED))
        return 2

    opened_location_settings = False
    try:
        netsh = Path(os.environ["SystemRoot"]) / "System32" / "netsh.exe"
        result = list_networks(netsh)
        if needs_location(result):
            print(color("Windows blocked the Wi-Fi lookup because it needs location permission.", YELLOW))
            if input(color("Open Location settings and retry? [y/N]: ", YELLOW)).strip().lower() not in {"y", "yes"}:
                return 2
            print(color("Opening Windows Location settings. The script will not change your settings.", CYAN))
            os.startfile(LOCATION_SETTINGS)
            opened_location_settings = True
            print(color("Note the original settings, then turn on Location services and allow desktop apps if shown.", YELLOW))
            input(color("Return here and press Enter to retry: ", CYAN))
            result = list_networks(netsh)

        if result.returncode:
            details = f"{result.stdout}\n{result.stderr}".casefold()
            if needs_location(result):
                print(color("Windows still denies location access. Check Location settings or contact your administrator.", RED))
            elif "requires elevation" in details:
                print(color("Windows requires an administrator terminal for this Wi-Fi lookup.", RED))
            else:
                print(color(f"Windows could not list Wi-Fi networks (netsh exit code {result.returncode}). Check that Wi-Fi is on.", RED))
            return 2

        networks = dict.fromkeys(name for name in SSID_LINE.findall(result.stdout) if name)
        if networks:
            print(color("Available Wi-Fi networks:", CYAN))
            for name in networks:
                print(color(f"  {name!r}", MAGENTA))
        else:
            print(color("No visible Wi-Fi networks found.", YELLOW))

        ssid = input(color("Wi-Fi name (SSID): ", CYAN))
        if not ssid.strip():
            print(color("Enter a Wi-Fi name to check.", YELLOW))
            return 2

        if ssid in networks:
            print(color(f"Wi-Fi network {ssid!r} found", GREEN))
            if connected_to(netsh, ssid):
                print(color(f"Already connected to {ssid!r}. No new connection was attempted.", GREEN))
                return 0
            if input(color("Connecting may interrupt your current Wi-Fi. Continue? [y/N]: ", YELLOW)).strip().lower() not in {"y", "yes"}:
                print(color("No connection attempted.", YELLOW))
                return 2
            print(color(f"Requesting a connection to {ssid!r} using its saved Windows profile.", CYAN), flush=True)
            connection = subprocess.run([netsh, "wlan", "connect", f"name={ssid}", f"ssid={ssid}"])
            if connection.returncode:
                print(color("Windows could not start the connection. In the taskbar Wi-Fi menu, select the network and choose Connect.", RED))
                return 2
            print(color("Connection requested. Waiting for Windows to report the connection.", CYAN), flush=True)
            deadline = time.monotonic() + CONNECTION_TIMEOUT
            while time.monotonic() < deadline:
                status = connected_to(netsh, ssid)
                if status is True:
                    print(color(f"Windows reports that you are connected to {ssid!r}.", GREEN))
                    return 0
                if status is None:
                    break
                time.sleep(1)
            print(color("Could not confirm the connection. Check the Windows Wi-Fi menu for the current status.", YELLOW))
            return 2

        print(color(f"Wi-Fi network {ssid!r} not available", YELLOW))
        return 1
    except (EOFError, KeyboardInterrupt):
        print(color("\nCheck canceled.", YELLOW))
        return 2
    except subprocess.TimeoutExpired:
        print(color("Windows did not provide Wi-Fi connection status in time. Check the taskbar Wi-Fi menu.", YELLOW))
        return 2
    except OSError as error:
        print(color(f"Could not complete the Windows Wi-Fi operation: {error}", RED))
        return 2

    finally:
        if opened_location_settings:
            print(color("Restore any Location settings you changed. If Location services was off, turn it off again now.", YELLOW))


if __name__ == "__main__":
    raise SystemExit(main())