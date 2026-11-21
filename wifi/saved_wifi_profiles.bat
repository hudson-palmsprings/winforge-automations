@echo off
setlocal
powershell.exe -NoProfile -Command ^
	"function Show-Message($text, $color, [switch]$Prompt) {" ^
	"    $options = @{ NoNewline = $Prompt.IsPresent };" ^
	"    if (-not [Console]::IsOutputRedirected -and -not (Test-Path Env:NO_COLOR)) { $options.ForegroundColor = $color };" ^
	"    Write-Host $text @options" ^
	"};" ^
	"try {" ^
	"    $netsh = Join-Path $env:SystemRoot 'System32\netsh.exe';" ^
	"    Show-Message 'Saved Wi-Fi profiles:' Cyan;" ^
	"    & $netsh wlan show profiles;" ^
	"    if ($LASTEXITCODE -ne 0) { Show-Message 'Windows could not list saved Wi-Fi profiles. See the message above.' Red; exit 1 };" ^
	"    Show-Message 'Saved Wi-Fi profile name (usually the SSID): ' Cyan -Prompt;" ^
	"    $profile = [Console]::ReadLine();" ^
	"    if ($null -eq $profile) { Show-Message ([Environment]::NewLine + 'Canceled.') Yellow; exit 2 };" ^
	"    if ([string]::IsNullOrWhiteSpace($profile) -or $profile -match '[\x22*?]') { Show-Message 'Enter a profile name without double quotes or wildcards (* or ?).' Yellow; exit 2 };" ^
	"    & $netsh wlan show profile ('name=' + $profile) key=clear;" ^
	"    if ($LASTEXITCODE -ne 0) { Show-Message 'Windows could not look up the profile. See the message above.' Red; exit 1 };" ^
	"    Show-Message 'Press Windows + R, type ms-settings:network-wifisettings, then press Enter.' Cyan;" ^
	"    Show-Message 'In Manage known networks, select your network, then select Show next to Wi-Fi network password.' Cyan;" ^
	"    exit 0" ^
	"} catch { Show-Message ('Could not run the Windows lookup: ' + $_.Exception.Message) Red; exit 1 }"
exit /b %ERRORLEVEL%