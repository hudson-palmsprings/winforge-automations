:: find_recent_files.bat - lists files created/modified after a cutoff date in a
:: Downloads subfolder, then optionally moves/copies them (keeping relative folders).
:: Usage  : find_recent_files.bat <folder_name> [--exclude <sub\path>]
:: Config : cutoff date and Downloads root are set right after the #PS_START line.
:: Note   : the batch part below extracts everything after #PS_START and runs it in PowerShell.
@echo off
setlocal

if "%~1"=="" (
    echo Usage: %~nx0 ^<folder_name^> [--exclude ^<sub\path^>]
    echo Example: %~nx0 MyFolder
    echo Example: %~nx0 MyFolder --exclude abc\xyz
    exit /b 1
)

set "FRF_FOLDER=%~1"
set "FRF_EXCLUDE="

if /i "%~2"=="--exclude" (set "FRF_EXCLUDE=%~3") else (set "FRF_EXCLUDE=%~2")
set "TMPPS=%TEMP%\frfiles_%RANDOM%.ps1"

for /f "delims=:" %%n in ('findstr /n /b /c:"#PS_START" "%~f0"') do set "PSLINE=%%n"
more +%PSLINE% "%~f0" > "%TMPPS%"
powershell -NoProfile -ExecutionPolicy Bypass -File "%TMPPS%"
del /f /q "%TMPPS%" 2>nul
exit /b

#PS_START
# Set the date and base folder path here.
$cutoff = [datetime]'2026-07-18'
$dlRoot = Join-Path $env:USERPROFILE 'Downloads'
$base   = Join-Path $dlRoot $env:FRF_FOLDER

# Args come via env vars: PowerShell -File would misparse "--exclude" as a parameter name.
$FolderName = $env:FRF_FOLDER
$cutoffStr  = $cutoff.ToString('yyyy-MM-dd')

if (-not (Test-Path $base)) {
    Write-Host "ERROR: Folder not found: $base" -ForegroundColor Red
    exit 1
}
$base = (Resolve-Path $base).Path.TrimEnd('\')

$excludes = New-Object System.Collections.Generic.List[string]

function Add-Exclude([string]$p) {
    if ([string]::IsNullOrWhiteSpace($p)) { return }
    $p = $p.Trim()
    $rel = $p.Replace('/', '\').Trim('\')
    $full = Join-Path $base $rel
    if ($rel -and (Test-Path -LiteralPath $full -PathType Container)) {
        Write-Host "Excluding folder $p from the search...." -ForegroundColor Yellow
        $excludes.Add((Resolve-Path -LiteralPath $full).Path.TrimEnd('\') + '\')
    } else {
        Write-Host "Folder $p not found. Continuing search...." -ForegroundColor Yellow
    }
}

function Test-Excluded([string]$path) {
    foreach ($ex in $excludes) {
        if ($path.StartsWith($ex, [System.StringComparison]::OrdinalIgnoreCase)) { return $true }
    }
    return $false
}

Add-Exclude $env:FRF_EXCLUDE

while ($true) {

Write-Host ('=' * 60)
Write-Host " Folder : " -NoNewline
Write-Host $base -ForegroundColor Magenta
Write-Host " Files changed after: " -NoNewline
Write-Host $cutoffStr -ForegroundColor Yellow
foreach ($ex in $excludes) { Write-Host " Excluded: $($ex.TrimEnd('\'))" }
Write-Host ('=' * 60)

$all = @(Get-ChildItem -Path $base -Recurse -File | Where-Object { -not (Test-Excluded $_.FullName) })

$newFiles = @($all |
    Where-Object { $_.CreationTime -gt $cutoff } |
    Sort-Object CreationTime)

$modFiles = @($all |
    Where-Object { $_.LastWriteTime -gt $cutoff -and $_.CreationTime -le $cutoff } |
    Sort-Object LastWriteTime)

Write-Host ""
Write-Host "--- NEW FILES (created after $cutoffStr) ---" -ForegroundColor Green
if ($newFiles.Count -eq 0) { Write-Host "  (none)" }
else {
    $newFiles | Format-Table @{L='Created';      E={$_.CreationTime.ToString('yyyy-MM-dd HH:mm:ss')}},
                              @{L='Size (bytes)'; E={$_.Length}},
                              FullName -AutoSize
}
Write-Host "  Total new files: " -NoNewline -ForegroundColor Magenta
Write-Host $newFiles.Count -ForegroundColor Yellow

Write-Host ""
Write-Host "--- MODIFIED FILES (last write after $cutoffStr, not newly created) ---" -ForegroundColor Green
if ($modFiles.Count -eq 0) { Write-Host "  (none)" }
else {
    $modFiles | Format-Table @{L='Modified';     E={$_.LastWriteTime.ToString('yyyy-MM-dd HH:mm:ss')}},
                              @{L='Size (bytes)'; E={$_.Length}},
                              FullName -AutoSize
}
Write-Host "  Total modified files: " -NoNewline -ForegroundColor Magenta
Write-Host $modFiles.Count -ForegroundColor Yellow

$allFiles = $newFiles + $modFiles

if ($allFiles.Count -eq 0) {
    Write-Host ""
    Write-Host "No files found matching the criteria." -ForegroundColor Magenta
    exit 0
}

Write-Host ""
Write-Host "What to do with $($allFiles.Count) listed file(s)? " -NoNewline -ForegroundColor Green
$ans = Read-Host "[move / copy / exclude / n]"
if ($ans -match '^e(xclude)?$') {
    $exPath = Read-Host "Enter folder path to exclude (relative to $FolderName, e.g. folder1\folder2\folder3)"
    Add-Exclude $exPath
    Write-Host ""
    continue
}
break
}

if ($ans -notmatch '^(m(ove)?|c(opy)?)$') {
    Write-Host "No action taken."
    exit 0
}
$op = if ($ans -match '^[Mm]') { 'move' } else { 'copy' }

$destName = Read-Host "Enter destination folder name (will be created under Downloads if new)"
if ([string]::IsNullOrWhiteSpace($destName)) {
    Write-Host "No folder name provided. Aborting." -ForegroundColor Red
    exit 1
}

$destPath = Join-Path $dlRoot $destName

if (Test-Path $destPath) {
    Write-Host "Using existing folder: $destPath" -ForegroundColor Yellow
} else {
    Write-Host "Creating folder: $destPath ..." -ForegroundColor Cyan
    New-Item -ItemType Directory -Path $destPath | Out-Null
    Write-Host "Folder created." -ForegroundColor Cyan
}

Write-Host ""
$verb   = if ($op -eq 'move') { 'Moving'   } else { 'Copying'   }
$action = if ($op -eq 'move') { 'moved'    } else { 'copied'    }
$cmd    = if ($op -eq 'move') { 'Move-Item' } else { 'Copy-Item' }

$done = 0
foreach ($file in $allFiles) {
    $relPath   = $file.FullName.Substring($base.Length).TrimStart('\')
    $target    = Join-Path $destPath $relPath
    $targetDir = Split-Path $target -Parent
    if (-not (Test-Path -LiteralPath $targetDir)) {
        New-Item -ItemType Directory -Path $targetDir -Force | Out-Null
    }
    if (Test-Path -LiteralPath $target) {
        Write-Host ""
        $choice = Read-Host "  '$relPath' already exists in '$destName'. [s]kip / [r]eplace"
        if ($choice -match '^[Rr]') {
            Write-Host "  $verb $($file.FullName) into $targetDir ... " -NoNewline
            & $cmd -Path $file.FullName -Destination $target -Force
            Write-Host "DONE (replaced)" -ForegroundColor Green
            $done++
        } else {
            Write-Host "  Skipping: $($file.FullName)" -ForegroundColor Yellow
        }
    } else {
        Write-Host "$verb $($file.FullName) into $targetDir ... " -NoNewline
        & $cmd -Path $file.FullName -Destination $target
        Write-Host "DONE" -ForegroundColor Green
        $done++
    }
}

Write-Host ""
Write-Host "  Total files $action : $done / $($allFiles.Count)" -ForegroundColor Cyan
Write-Host "All done." -ForegroundColor Cyan
