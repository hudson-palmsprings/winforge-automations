:: find_duplicate_files.bat - finds files with identical content in a Downloads subfolder.
:: Usage  : find_duplicate_files.bat <folder_name>
:: Config : Downloads root is set right after the #PS_START line.
:: Note   : files are compared by SHA256 hash; matching names or folder names are irrelevant.
@echo off
setlocal

if "%~1"=="" (
    echo Usage: %~nx0 ^<folder_name^>
    echo Example: %~nx0 MyFolder
    exit /b 1
)

set "FDF_FOLDER=%~1"
set "TMPPS=%TEMP%\frdup_%RANDOM%.ps1"

for /f "delims=:" %%n in ('findstr /n /b /c:"#PS_START" "%~f0"') do set "PSLINE=%%n"
more +%PSLINE% "%~f0" > "%TMPPS%"
powershell -NoProfile -ExecutionPolicy Bypass -File "%TMPPS%"
del /f /q "%TMPPS%" 2>nul
exit /b

#PS_START
$FolderName = $env:FDF_FOLDER
$dlRoot = Join-Path $env:USERPROFILE 'Downloads'
$base = Join-Path $dlRoot $FolderName

if (-not (Test-Path -LiteralPath $base -PathType Container)) {
    Write-Host "ERROR: Folder not found: $base" -ForegroundColor Red
    exit 1
}
$base = (Resolve-Path -LiteralPath $base).Path.TrimEnd('\')

Write-Host ('=' * 60)
Write-Host " Folder : " -NoNewline
Write-Host $base -ForegroundColor Magenta
Write-Host " Comparing file contents with SHA256..." -ForegroundColor Cyan
Write-Host ('=' * 60)

$scanErrors = @()
$files = @(Get-ChildItem -LiteralPath $base -Recurse -File -ErrorAction SilentlyContinue -ErrorVariable +scanErrors)
$records = New-Object System.Collections.Generic.List[object]
$hashFailures = 0
$index = 0

foreach ($file in $files) {
    $index++
    Write-Progress -Activity 'Hashing files' -Status "$index of $($files.Count)" -PercentComplete (($index * 100) / $files.Count)
    try {
        $algorithm = [System.Security.Cryptography.SHA256]::Create()
        try {
            $stream = [System.IO.File]::OpenRead($file.FullName)
            try { $hash = [BitConverter]::ToString($algorithm.ComputeHash($stream)).Replace('-', '') }
            finally { $stream.Dispose() }
        } finally { $algorithm.Dispose() }
        $records.Add([pscustomobject]@{ Hash = $hash; FullName = $file.FullName; Length = $file.Length })
    } catch {
        $hashFailures++
        Write-Host "Could not hash $($file.FullName): $($_.Exception.Message)" -ForegroundColor Yellow
    }
}
Write-Progress -Activity 'Hashing files' -Completed

$duplicateGroups = @($records |
    Group-Object -Property Hash |
    Where-Object { $_.Count -gt 1 } |
    Sort-Object { $_.Group[0].Length } -Descending)

Write-Host " Files scanned: $($files.Count)"
Write-Host " Duplicate groups: $($duplicateGroups.Count)" -ForegroundColor Yellow

if ($duplicateGroups.Count -eq 0) {
    Write-Host "No duplicate files found." -ForegroundColor Green
} else {
    $groupNumber = 0
    foreach ($group in $duplicateGroups) {
        $groupNumber++
        $size = $group.Group[0].Length
        Write-Host ""
        Write-Host "--- DUPLICATE GROUP $groupNumber ($($group.Count) files, $size bytes each) ---" -ForegroundColor Green
        foreach ($record in ($group.Group | Sort-Object FullName)) {
            Write-Host "  $($record.FullName)"
        }
    }
    $extraCopies = ($duplicateGroups | ForEach-Object { $_.Count - 1 } | Measure-Object -Sum).Sum
    Write-Host ""
    Write-Host " Redundant copies: $extraCopies" -ForegroundColor Yellow
}

if ($hashFailures -gt 0) {
    Write-Host " Files that could not be hashed: $hashFailures" -ForegroundColor Yellow
}
if ($scanErrors.Count -gt 0) {
    Write-Host " File or folder scan errors: $($scanErrors.Count)" -ForegroundColor Yellow
}
