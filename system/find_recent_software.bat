:: find_recent_software.bat - lists software installed after a cutoff date (same sources as
:: Control Panel "Programs and Features" + Store apps) and flags entries that look suspicious.
:: Usage  : find_recent_software.bat [yyyy-MM-dd]      (optional date overrides the default cutoff)
:: Config : default cutoff date and report folder are set right after the #PS_START line.
:: Note   : the batch part below extracts everything after #PS_START and runs it in PowerShell.
:: Tip    : run as Administrator to also list Store apps installed for all users.
@echo off
setlocal

if "%~1"=="/?" (
    echo Usage: %~nx0 [yyyy-MM-dd]
    echo Example: %~nx0
    echo Example: %~nx0 2026-10-01
    exit /b 0
)

set "FRS_CUTOFF=%~1"
set "TMPPS=%TEMP%\frsoft_%RANDOM%.ps1"

for /f "delims=:" %%n in ('findstr /n /b /c:"#PS_START" "%~f0"') do set "PSLINE=%%n"
more +%PSLINE% "%~f0" > "%TMPPS%"
:: PowerShell 7 leaks its module path into 5.1, breaking Get-AuthenticodeSignature.
set "PSModulePath="
powershell -NoProfile -ExecutionPolicy Bypass -File "%TMPPS%"
del /f /q "%TMPPS%" 2>nul
exit /b

#PS_START
# Set the default cutoff date and report folder here.
$cutoff    = [datetime]'2026-10-01'
$reportDir = Join-Path $env:USERPROFILE 'Downloads'

if ($env:FRS_CUTOFF) {
    try { $cutoff = [datetime]::ParseExact($env:FRS_CUTOFF, 'yyyy-MM-dd', $null) }
    catch {
        Write-Host "ERROR: Invalid date '$env:FRS_CUTOFF' (use yyyy-MM-dd)" -ForegroundColor Red
        exit 1
    }
}
$cutoffStr = $cutoff.ToString('yyyy-MM-dd')

$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
    [Security.Principal.WindowsBuiltInRole]::Administrator)

# Name patterns commonly seen in adware/PUPs and in tech-support-scam remote tools.
$pupRx    = 'toolbar|coupon|search ?(bar|protect|assist|manager)|optimi[sz]er|speed ?up|pc ?(cleaner|booster|fixer|accelerator)|driver ?(updater|booster|easy|support)|registry ?(clean|fix|repair)|web ?companion|wave ?browser|onelaunch|shift browser|miner|adblock ?(pro|plus)'
$remoteRx = 'anydesk|teamviewer|ultraviewer|rustdesk|screenconnect|connectwise|splashtop|logmein|supremo|ammyy|remote ?(utilities|pc|access|desktop manager)|vnc|atera|netsupport|action1|meshagent'
$publisherWhitelist = @('Microsoft Corporation', 'Microsoft Windows', 'CrowdStrike', 'Zscaler', 'Okta')

function Get-ExePath([string]$s) {
    if ([string]::IsNullOrWhiteSpace($s)) { return $null }
    $s = [Environment]::ExpandEnvironmentVariables($s.Trim())
    if ($s -match '^"([^"]+\.exe)"') { $p = $matches[1] }
    elseif ($s -match '^(.+?\.exe)') { $p = $matches[1] }
    else { return $null }
    if ($p -match '(?i)(^|\\)msiexec\.exe$') { return $null }
    try { if (Test-Path -LiteralPath $p -PathType Leaf) { return $p } } catch {}
    return $null
}

function Get-PathTime([string]$path) {
    if ([string]::IsNullOrWhiteSpace($path)) { return $null }
    try { if (Test-Path -LiteralPath $path) { return (Get-Item -LiteralPath $path -Force -ErrorAction Stop).CreationTime } } catch {}
    return $null
}

function Get-InstallDate($raw) {
    if (-not $raw) { return $null }
    $s = "$raw".Trim()
    foreach ($f in 'yyyyMMdd', 'yyyy-MM-dd', 'MM/dd/yyyy', 'M/d/yyyy', 'dd-MM-yyyy') {
        $d = [datetime]::MinValue
        if ([datetime]::TryParseExact($s, $f, [Globalization.CultureInfo]::InvariantCulture, 'None', [ref]$d)) { return $d }
    }
    return $null
}

function Set-Flags($r) {
    $f = New-Object System.Collections.Generic.List[string]
    $signatureValid = $false
    if (-not $r.Publisher) { $f.Add('NoPublisher') }
    if ($r.Hidden) { $f.Add('HiddenFromCP') }
    $paths = "$($r.InstallLocation) $($r.Exe) $($r.UninstallString)"
    if ($paths -match '(?i)\\(Temp|Downloads|Users\\Public|\$Recycle\.Bin)\\') { $f.Add('TempOrPublicPath') }
    elseif ($paths -match '(?i)\\AppData\\') { $f.Add('AppDataInstall') }
    if ($r.InstallLocation -and -not (Get-PathTime $r.InstallLocation)) { $f.Add('MissingFolder') }
    if ($r.Type -eq 'Win32') {
        if ($r.Exe) {
            $sig = Get-AuthenticodeSignature -LiteralPath $r.Exe -ErrorAction SilentlyContinue
            if ($sig -and $sig.SignerCertificate -and $sig.SignerCertificate.Subject -match 'CN=("[^"]+"|[^,]+)') {
                $r.Signer = $matches[1].Trim('"')
            }
            $st = if ($sig) { "$($sig.Status)" } else { 'Unknown' }
            $signatureValid = ($st -eq 'Valid')
            if ($st -ne 'Valid') { $f.Add("Sig:$st") }
        } elseif ("$($r.UninstallString)" -notmatch '(?i)msiexec') { $f.Add('NoExeFound') }
    } else {
        $signatureValid = ($r.SignatureKind -in 'Store', 'Developer', 'Enterprise')
        if ($r.SignatureKind -eq 'Developer') { $f.Add('Sideloaded') }
    }
    if ($r.Name -match "(?i)$pupRx") { $f.Add('PUP-Keyword') }
    if ($r.Name -match "(?i)$remoteRx") { $f.Add('RemoteAccessTool') }
    if ($r.Name -match '^[\{\[]?[0-9A-Fa-f-]{8,}' -or $r.Name -notmatch '[A-Za-z]{3}') { $f.Add('OddName') }
    $isWhitelisted = $false
    foreach ($trustedName in $publisherWhitelist) {
        if ($r.Publisher -and $r.Publisher.IndexOf($trustedName, [StringComparison]::OrdinalIgnoreCase) -ge 0) {
            $isWhitelisted = $true
            break
        }
        if ($signatureValid -and $r.Signer -and $r.Signer.IndexOf($trustedName, [StringComparison]::OrdinalIgnoreCase) -ge 0) {
            $isWhitelisted = $true
            break
        }
    }
    if ($isWhitelisted) {
        $f.Clear()
    }
    $r.Flags = $f -join ', '
}

$cpuInfo = @(Get-CimInstance Win32_Processor -ErrorAction SilentlyContinue | ForEach-Object { $_.Name.Trim() } | Where-Object { $_ }) -join '; '
$computerInfo = Get-CimInstance Win32_ComputerSystem -ErrorAction SilentlyContinue
$osInfo = Get-CimInstance Win32_OperatingSystem -ErrorAction SilentlyContinue
$ramText = if ($computerInfo.TotalPhysicalMemory) { '{0:N1} GB' -f ($computerInfo.TotalPhysicalMemory / 1GB) } else { 'Unavailable' }
$osText = if ($osInfo) {
    $installDate = if ($osInfo.InstallDate) { (Get-Date $osInfo.InstallDate -Format 'yyyy-MM-dd') } else { 'date unavailable' }
    "$($osInfo.Caption) $($osInfo.Version) (Build $($osInfo.BuildNumber), installed $installDate)"
} else { 'Unavailable' }

Write-Host ('=' * 60)
Write-Host " Scanning installed software on: " -NoNewline
Write-Host $env:COMPUTERNAME -ForegroundColor Magenta
Write-Host " CPU: " -NoNewline
Write-Host $(if ($cpuInfo) { $cpuInfo } else { 'Unavailable' }) -ForegroundColor Cyan
Write-Host " RAM: " -NoNewline
Write-Host $ramText -ForegroundColor Cyan
Write-Host " OS:  " -NoNewline
Write-Host $osText -ForegroundColor Cyan
Write-Host " Installed on/after: " -NoNewline
Write-Host $cutoffStr -ForegroundColor Yellow
if (-not $isAdmin) { Write-Host " (Not elevated: Store apps for other users are skipped)" -ForegroundColor DarkYellow }
Write-Host ('=' * 60)

# Uninstall keys = what Control Panel shows. HKEY_USERS covers every logged-on user.
$sources = @(
    @{ Path = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall';             Scope = 'Machine'; Arch = 'x64' },
    @{ Path = 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall'; Scope = 'Machine'; Arch = 'x86' }
)
foreach ($sid in @(Get-ChildItem Registry::HKEY_USERS -ErrorAction SilentlyContinue | Where-Object { $_.PSChildName -match '^S-1-5-21-[\d-]+$' })) {
    $user = try { (New-Object Security.Principal.SecurityIdentifier $sid.PSChildName).Translate([Security.Principal.NTAccount]).Value } catch { $sid.PSChildName }
    $sources += @{ Path = "Registry::HKEY_USERS\$($sid.PSChildName)\Software\Microsoft\Windows\CurrentVersion\Uninstall"; Scope = "User:$user"; Arch = '-' }
}

$recent  = New-Object System.Collections.Generic.List[object]
$undated = New-Object System.Collections.Generic.List[object]

foreach ($src in $sources) {
    foreach ($key in @(Get-ChildItem -LiteralPath $src.Path -ErrorAction SilentlyContinue)) {
        $p = Get-ItemProperty -LiteralPath $key.PSPath -ErrorAction SilentlyContinue
        if (-not $p -or [string]::IsNullOrWhiteSpace($p.DisplayName)) { continue }
        # Control Panel hides updates/patches that belong to a parent product.
        if ($p.ParentKeyName -or "$($p.ReleaseType)" -match 'Update|Hotfix') { continue }

        $exe = Get-ExePath $p.DisplayIcon
        if (-not $exe) { $exe = Get-ExePath $p.UninstallString }
        $loc = if ($p.InstallLocation) { [Environment]::ExpandEnvironmentVariables("$($p.InstallLocation)".Trim('"', ' ')) } else { '' }

        $date = Get-InstallDate $p.InstallDate; $dsrc = 'Registry'
        if (-not $date) { $date = Get-PathTime $loc; $dsrc = 'Folder' }
        if (-not $date -and $exe) { $date = Get-PathTime $exe; $dsrc = 'File' }

        $rec = [pscustomobject]@{
            Installed       = $date
            DateSource      = if ($date) { $dsrc } else { 'Unknown' }
            Name            = "$($p.DisplayName)".Trim()
            Version         = $p.DisplayVersion
            Publisher       = "$($p.Publisher)".Trim()
            SizeMB          = if ($p.EstimatedSize) { [math]::Round($p.EstimatedSize / 1024, 1) } else { $null }
            Type            = 'Win32'
            Scope           = $src.Scope
            Arch            = $src.Arch
            InstallLocation = $loc
            UninstallString = $p.UninstallString
            Exe             = $exe
            Signer          = ''
            SignatureKind   = ''
            Hidden          = ($p.SystemComponent -eq 1)
            RegistryKey     = $key.Name
            Flags           = ''
        }
        if (-not $date) { $undated.Add($rec) } elseif ($date -ge $cutoff) { $recent.Add($rec) }
    }
}

# Store / MSIX apps: folder creation time = install or last update time.
try {
    $appx = if ($isAdmin) { Get-AppxPackage -AllUsers -ErrorAction Stop } else { Get-AppxPackage -ErrorAction Stop }
} catch { $appx = @() }
foreach ($a in @($appx | Where-Object { $_.SignatureKind -ne 'System' -and -not $_.IsFramework })) {
    $date = Get-PathTime $a.InstallLocation
    $pub  = if ("$($a.Publisher)" -match 'CN=("[^"]+"|[^,]+)') { $matches[1].Trim('"') } else { "$($a.Publisher)" }
    $rec = [pscustomobject]@{
        Installed       = $date
        DateSource      = if ($date) { 'PkgFolder' } else { 'Unknown' }
        Name            = $a.Name
        Version         = "$($a.Version)"
        Publisher       = $pub
        SizeMB          = $null
        Type            = 'Store'
        Scope           = if ($isAdmin) { 'AllUsers' } else { "User:$env:USERNAME" }
        Arch            = "$($a.Architecture)"
        InstallLocation = $a.InstallLocation
        UninstallString = ''
        Exe             = ''
        Signer          = $pub
        SignatureKind   = "$($a.SignatureKind)"
        Hidden          = $false
        RegistryKey     = $a.PackageFullName
        Flags           = ''
    }
    if (-not $date) { $undated.Add($rec) } elseif ($date -ge $cutoff) { $recent.Add($rec) }
}

Write-Host ""
Write-Host "Checking signatures and heuristics..." -ForegroundColor DarkGray
foreach ($r in $recent)  { Set-Flags $r }
foreach ($r in $undated) { Set-Flags $r }

$recent  = @($recent | Sort-Object Installed)
$undated = @($undated | Sort-Object Name)
$flagged = @($recent | Where-Object { $_.Flags })
$flaggedUndated = @($undated | Where-Object { $_.Flags })

$tableCols = @(
    @{ L = 'Installed'; E = { $_.Installed.ToString('yyyy-MM-dd') }; Width = 10 },
    @{ L = 'Src';       E = { $_.DateSource }; Width = 10 },
    @{ L = 'Size(MB)';  E = { $_.SizeMB };    Width = 8 },
    @{ L = 'Name';      E = { $_.Name };      Width = 24 },
    @{ L = 'Version';   E = { $_.Version };   Width = 12 },
    @{ L = 'Publisher'; E = { $_.Publisher }; Width = 20 },
    @{ L = 'Type';      E = { $_.Type };      Width = 8 },
    @{ L = 'Scope';     E = { $_.Scope };     Width = 16 },
    @{ L = 'Flags';     E = { $_.Flags };     Width = 24 }
)
$detailCols = 'Name', 'Version', 'Publisher', 'Signer',
    @{ L = 'Installed'; E = { if ($_.Installed) { "$($_.Installed.ToString('yyyy-MM-dd HH:mm')) (from $($_.DateSource))" } else { 'Unknown' } } },
    @{ L = 'Size(MB)';  E = { $_.SizeMB } },
    'Type', 'Scope', 'Arch', 'InstallLocation', 'UninstallString', 'Exe', 'RegistryKey', 'Flags'

Write-Host ""
Write-Host "--- SOFTWARE INSTALLED ON/AFTER $cutoffStr ---" -ForegroundColor Green
if ($recent.Count -eq 0) { Write-Host "  (none)" }
else { $recent | Format-Table $tableCols -Wrap | Out-Host }
Write-Host "  Total recently installed: " -NoNewline -ForegroundColor Magenta
Write-Host $recent.Count -ForegroundColor Yellow

Write-Host ""
Write-Host "--- FLAGGED FOR REVIEW (recently installed) ---" -ForegroundColor Red
if ($flagged.Count -eq 0) { Write-Host "  (none)" }
else { $flagged | Format-List $detailCols | Out-Host }
Write-Host "  Total flagged: " -NoNewline -ForegroundColor Magenta
Write-Host $flagged.Count -ForegroundColor Yellow

Write-Host ""
Write-Host "--- FLAGGED WITH UNKNOWN INSTALL DATE (could not be dated) ---" -ForegroundColor DarkYellow
if ($flaggedUndated.Count -eq 0) { Write-Host "  (none)" }
else { $flaggedUndated | Format-Table Name, Version, Publisher, Type, Scope, Flags -AutoSize -Wrap | Out-Host }
Write-Host "  Total undated: " -NoNewline -ForegroundColor Magenta
Write-Host "$($undated.Count) (flagged: $($flaggedUndated.Count))" -ForegroundColor Yellow

Write-Host ""
Write-Host "Flag legend:" -ForegroundColor Cyan
Write-Host "  NoPublisher       - no publisher name (common for malware/PUPs)"
Write-Host "  HiddenFromCP      - SystemComponent=1, hidden from Control Panel list"
Write-Host "  TempOrPublicPath  - runs from Temp/Downloads/Public/Recycle Bin (high risk)"
Write-Host "  AppDataInstall    - per-user install in AppData (normal for some apps, also abused)"
Write-Host "  MissingFolder     - InstallLocation does not exist (leftover or tampered entry)"
Write-Host "  Sig:<status>      - main/uninstall exe not validly code-signed"
Write-Host "  NoExeFound        - no program/uninstaller exe could be located"
Write-Host "  Sideloaded        - Store app has a Developer signature kind"
Write-Host "  PUP-Keyword       - name matches common adware/PUP patterns"
Write-Host "  RemoteAccessTool  - remote-control tool (verify YOU installed it)"
Write-Host "  OddName           - GUID-like or meaningless display name"

while ($true) {
    Write-Host ""
    Write-Host "Next action? " -NoNewline -ForegroundColor Green
    $ans = Read-Host "[details / export / open / n]"
    if ($ans -match '^d(etails)?$') {
        Write-Host ""
        Write-Host "--- FULL DETAILS: ALL RECENTLY INSTALLED ---" -ForegroundColor Green
        $recent | Format-List $detailCols | Out-Host
    }
    elseif ($ans -match '^e(xport)?$') {
        $csv = Join-Path $reportDir ("software_report_{0}_{1}.csv" -f $env:COMPUTERNAME, (Get-Date -Format 'yyyyMMdd_HHmmss'))
        $rows = @($recent | Select-Object @{ L = 'Category'; E = { 'Recent' } }, *) +
                @($undated | Select-Object @{ L = 'Category'; E = { 'UnknownDate' } }, *)
        $rows | Export-Csv -LiteralPath $csv -NoTypeInformation -Encoding UTF8
        Write-Host "Report saved: " -NoNewline
        Write-Host $csv -ForegroundColor Cyan
    }
    elseif ($ans -match '^o(pen)?$') {
        Write-Host "Opening Settings > Installed apps (uninstall from there)..." -ForegroundColor Cyan
        Start-Process 'ms-settings:appsfeatures'
    }
    else { break }
}

Write-Host "All done." -ForegroundColor Cyan
