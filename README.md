# winforge-automations

A Windows automation toolkit for tracking files and installed software, plus system and productivity tasks.

## Scripts

### `files/find_recent_files.bat`
Lists files created or modified after its configured cutoff date in a Downloads subfolder. Supports excluding a relative subfolder and copying or moving results while preserving their folder structure.

```bat
files\find_recent_files.bat <folder_name>
files\find_recent_files.bat <folder_name> --exclude <sub\path>
```

The cutoff date and Downloads root are configured near the top of the embedded PowerShell section.

### `files/find_duplicate_files.bat`
Recursively finds files with identical contents using SHA-256. It lists duplicate file paths; names of files or folders do not determine matches. The script does not move or delete files.

```bat
files\find_duplicate_files.bat <folder_name>
```

### `system/find_recent_software.bat`
Lists recently installed Windows desktop and Store apps, shows undated entries with review flags, and can export a CSV report or open Installed apps settings. The default cutoff date and report folder are configurable in the embedded PowerShell section; an optional date overrides the default.

```bat
system\find_recent_software.bat
system\find_recent_software.bat 2026-10-01
```

Run as Administrator to include Store apps for all users. Review flags are heuristic indicators, not proof that software is malicious.

### `system/show_windows_license_key.bat`
Displays the registry backup product key and the OEM product key embedded in firmware when available; the registry command is not echoed. The registry value may be generic, and some devices have no firmware-embedded key.

```bat
system\show_windows_license_key.bat
```

### `apps/backup_vscode_chat_history.bat`
Backs up VS Code and GitHub Copilot chat history (`globalStorage`, `workspaceStorage`, `settings.json`, `chatLanguageModels.json`) from `%APPDATA%\Code\User` into a `VScode chat history backup` folder for migration to another laptop. It detects and confirms the Windows username, or lets you type it, and asks before overwriting an existing backup. Original files are only read and never modified.

```bat
apps\backup_vscode_chat_history.bat
apps\backup_vscode_chat_history.bat D:\Backups
```

Close VS Code before running so all chat sessions are saved and no files are locked. To restore, close VS Code on the new laptop and copy the backup folder's contents into `%APPDATA%\Code\User`. Workspace chats are tied to workspace folder paths, so use the same folder paths on the new laptop.

### `wifi/check_wifi_candidates.py`
Lists visible Wi-Fi networks and asks Windows to connect to the entered SSID using a saved profile with the same name. The script asks before switching and waits for Windows to report that the target SSID is connected. Switching networks on the same adapter can interrupt your existing connection. The script does not read or test passwords. If the profile is missing or has a different name, connect through the Windows taskbar Wi-Fi menu.

```powershell
py .\wifi\check_wifi_candidates.py
```

Run in an interactive Windows terminal. The name must match exactly, including case and spaces. Hidden networks may not appear. If Windows requires location access, the script can open Location settings so you can grant access and retry. It does not change those settings for you.

### `wifi/saved_wifi_profiles.py`
Lists saved Wi-Fi profiles and asks for a profile name (usually the SSID). The selected profile's native Windows output can include its plaintext password, so avoid logging the output or running during screen sharing. The script also shows how to open **Manage known networks** manually with **Win+R** and `ms-settings:network-wifisettings`. It does not open Settings automatically.

```powershell
py .\wifi\saved_wifi_profiles.py
```

Both Python Wi-Fi scripts use colors in supported interactive terminals. Set `NO_COLOR` to disable them; redirected output is always plain text.

### `wifi/saved_wifi_profiles.bat`
Provides the same single-profile workflow from CMD or PowerShell using Windows PowerShell and `netsh`, without Python. The selected profile's output can include its plaintext password. Set `NO_COLOR` to disable script colors.

```bat
.\wifi\saved_wifi_profiles.bat
```

## License

Personal, non-commercial use only under the [WinForge Personal Non-Commercial License](LICENSE). Commercial use and redistribution are prohibited.

## Requirements

Run the batch files from CMD or PowerShell. Scripts with embedded PowerShell require Windows PowerShell available as `powershell.exe`.
