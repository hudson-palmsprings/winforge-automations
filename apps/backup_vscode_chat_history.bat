:: backup_vscode_chat_history.bat - backs up VS Code and GitHub Copilot chat history
:: (globalStorage, workspaceStorage, settings.json, chatLanguageModels.json) for migration.
:: Usage  : backup_vscode_chat_history.bat [destination_parent_folder]
:: Note   : source files are only read; the backup goes to "<destination>\VScode chat history backup"
::          (default destination is the current directory).
@echo off
echo "%WIN_USER%"| findstr /r /c:"[*?<>|:]" >nul && goto bad_user
echo "%DEST%" already exists.
echo To migrate: close VS Code on the new laptop, then copy the contents of this
echo   Copying folder "%~1" ...
echo   Copying file "%~1" ...
setlocal
if "%~1"=="" (set "VCH_DEST_PARENT=%CD%") else (set "VCH_DEST_PARENT=%~f1")
set "TMPPS=%TEMP%\vchbackup_%RANDOM%.ps1"
for /f "delims=:" %%n in ('findstr /n /b /c:"#PS_START" "%~f0"') do set "PSLINE=%%n"
more +%PSLINE% "%~f0" > "%TMPPS%"
powershell -NoProfile -ExecutionPolicy Bypass -File "%TMPPS%"
set "RESULT=%ERRORLEVEL%"
del /f /q "%TMPPS%" 2>nul
exit /b %RESULT%

#PS_START
$backupName = 'VScode chat history backup'
$codeFolder = 'Code'
$codeExe = 'Code.exe'
$backupDirs = @('globalStorage', 'workspaceStorage')
$backupFiles = @('settings.json', 'chatLanguageModels.json')
$usersRoot = Split-Path -Parent $env:USERPROFILE
$destParent = $env:VCH_DEST_PARENT

Write-Host ('=' * 60)
Write-Host ' Preparing to migrate VS Code && GitHub Copilot chat history' -ForegroundColor Cyan
Write-Host ('=' * 60)
Write-Host ''
Write-Host 'Preparing to take backups...' -ForegroundColor Cyan
Write-Host ''

$winUser = $null
if ($env:USERNAME -and (Test-Path -LiteralPath (Join-Path $usersRoot $env:USERNAME) -PathType Container)) {
    $winUser = $env:USERNAME
}
if (-not $winUser -and $env:USERPROFILE -and (Test-Path -LiteralPath $env:USERPROFILE -PathType Container)) {
    $winUser = Split-Path -Leaf $env:USERPROFILE
}
if (-not $winUser) {
    $currentPath = (Get-Location).Path.TrimEnd('\')
    $rootPrefix = $usersRoot.TrimEnd('\') + '\'
    if ($currentPath.StartsWith($rootPrefix, [StringComparison]::OrdinalIgnoreCase)) {
        $winUser = $currentPath.Substring($rootPrefix.Length).Split('\')[0]
    }
}

while ($true) {
    if ($winUser) {
        Write-Host 'Detected Windows username: ' -NoNewline
        Write-Host $winUser -ForegroundColor Magenta
        Write-Host ' Profile folder: ' -NoNewline
        Write-Host (Join-Path $usersRoot $winUser) -ForegroundColor Magenta
        Write-Host ''
        Write-Host '  [Y] Yes, that is my username' -ForegroundColor Green
        Write-Host '  [N] No' -ForegroundColor Yellow
        Write-Host '  [M] I want to manually type my username' -ForegroundColor Yellow
        $answer = (Read-Host 'Is this the right username? (Y/N/M)').Trim()
        if ($answer -match '^(?i:y|yes)$') { break }
        if ($answer -match '^(?i:n|no|m)$') { $winUser = $null }
        else {
            Write-Host 'Please type Y, N or M.' -ForegroundColor Yellow
            continue
        }
    }

    if (-not $winUser) {
        $winUser = (Read-Host "Enter your Windows username (folder name under $usersRoot)").Trim()
    }
    if ($winUser -notmatch '^[^\\/:*?"<>|.][^\\/:*?"<>|]*$' -or $winUser -match '\.\.') {
        Write-Host "ERROR: Invalid username '$winUser'." -ForegroundColor Red
        $winUser = $null
        continue
    }
    if (-not (Test-Path -LiteralPath (Join-Path $usersRoot $winUser) -PathType Container)) {
        Write-Host "ERROR: User folder not found: $(Join-Path $usersRoot $winUser)" -ForegroundColor Red
        $winUser = $null
        continue
    }
    break
}

$srcAppData = Join-Path (Join-Path $usersRoot $winUser) 'AppData\Roaming'
if ($winUser -ieq $env:USERNAME -and $env:APPDATA) { $srcAppData = $env:APPDATA }
$source = Join-Path (Join-Path $srcAppData $codeFolder) 'User'
if (-not (Test-Path -LiteralPath $source -PathType Container)) {
    Write-Host "ERROR: VS Code user data folder not found: $source" -ForegroundColor Red
    exit 1
}

$destination = Join-Path $destParent $backupName
Write-Host ''
Write-Host ' Source      : ' -NoNewline
Write-Host $source -ForegroundColor Magenta
Write-Host ' Destination : ' -NoNewline
Write-Host $destination -ForegroundColor Magenta
Write-Host ''

if (Get-Process -Name ([IO.Path]::GetFileNameWithoutExtension($codeExe)) -ErrorAction SilentlyContinue) {
    Write-Host 'WARNING: VS Code is running. Close all VS Code windows so every chat session' -ForegroundColor Yellow
    Write-Host '         is saved to disk and no files are locked.' -ForegroundColor Yellow
    $answer = (Read-Host 'Press C to continue anyway or A to abort').Trim()
    if ($answer -notmatch '^(?i:c|continue)$') {
        Write-Host 'Aborted. Nothing was changed.' -ForegroundColor Yellow
        exit 0
    }
}

if (Test-Path -LiteralPath $destination) {
    Write-Host "'$destination' already exists." -ForegroundColor Yellow
    $answer = (Read-Host 'Press O to overwrite or A to abort').Trim()
    if ($answer -notmatch '^(?i:o|overwrite)$') {
        Write-Host 'Aborted. Nothing was changed.' -ForegroundColor Yellow
        exit 0
    }
    try { Remove-Item -LiteralPath $destination -Recurse -Force -ErrorAction Stop }
    catch {
        Write-Host "ERROR: Could not remove the existing backup folder: $($_.Exception.Message)" -ForegroundColor Red
        exit 1
    }
}

try {
    if (-not (Test-Path -LiteralPath $destParent -PathType Container)) {
        New-Item -ItemType Directory -Path $destParent -Force -ErrorAction Stop | Out-Null
    }
    New-Item -ItemType Directory -Path $destination -ErrorAction Stop | Out-Null
} catch {
    Write-Host "ERROR: Could not create backup folder: $($_.Exception.Message)" -ForegroundColor Red
    exit 1
}

Write-Host ''
Write-Host 'Copying files (originals are not modified)...' -ForegroundColor Cyan
$copyErrors = 0
foreach ($directory in $backupDirs) {
    $dirSource = Join-Path $source $directory
    if (-not (Test-Path -LiteralPath $dirSource -PathType Container)) {
        Write-Host "  Skipped folder '$directory' - not found in source." -ForegroundColor Yellow
        continue
    }
    Write-Host "  Copying folder '$directory' ..." -ForegroundColor Cyan
    & robocopy.exe $dirSource (Join-Path $destination $directory) /E /COPY:DAT /DCOPY:T /XJ /R:2 /W:1 /NP /NFL /NDL /NJH /NJS
    if ($LASTEXITCODE -ge 8) {
        Write-Host "  FAILED: '$directory' (robocopy exit code $LASTEXITCODE)" -ForegroundColor Red
        $copyErrors++
    }
}
foreach ($file in $backupFiles) {
    if (-not (Test-Path -LiteralPath (Join-Path $source $file) -PathType Leaf)) {
        Write-Host "  Skipped file '$file' - not found in source." -ForegroundColor Yellow
        continue
    }
    Write-Host "  Copying file '$file' ..." -ForegroundColor Cyan
    & robocopy.exe $source $destination $file /COPY:DAT /R:2 /W:1 /NP /NFL /NDL /NJH /NJS
    if ($LASTEXITCODE -ge 8) {
        Write-Host "  FAILED: '$file' (robocopy exit code $LASTEXITCODE)" -ForegroundColor Red
        $copyErrors++
    }
}

Write-Host ''
if ($copyErrors -gt 0) {
    Write-Host "Backup finished with $copyErrors error(s). Review the messages above." -ForegroundColor Red
    exit 1
}
Write-Host ('=' * 60)
Write-Host " Backup complete: '$destination'" -ForegroundColor Green
Write-Host ('=' * 60)
Write-Host "To migrate: close VS Code on the new laptop, then copy the contents of this folder into '%APPDATA%\$codeFolder\User' there." -ForegroundColor Cyan
Write-Host 'Workspace chats are tied to workspace folder paths, so open the same folder paths on the new laptop.' -ForegroundColor Yellow
exit 0
