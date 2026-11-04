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

## License

Personal, non-commercial use only under the [WinForge Personal Non-Commercial License](LICENSE). Commercial use and redistribution are prohibited.

## Requirements

Run the batch files from CMD or PowerShell. Scripts with embedded PowerShell require Windows PowerShell available as `powershell.exe`.
