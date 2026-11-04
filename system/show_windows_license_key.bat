:: Displays the registry backup product key and the OEM key embedded in firmware, when available.
:: The registry value may be a generic key; some devices have no firmware-embedded OEM key.
@echo off
setlocal

if /i "%~1"=="/?" (
    echo Usage: %~nx0
    echo Displays product keys available in the registry and firmware.
    exit /b 0
)

if not "%~1"=="" (
    echo Usage: %~nx0
    exit /b 1
)

set "REG_KEY=HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\SoftwareProtectionPlatform"
set "PRODUCT_KEY="
set "OEM_KEY="

for /f "tokens=3" %%K in ('reg query "%REG_KEY%" /v BackupProductKeyDefault 2^>nul') do set "PRODUCT_KEY=%%K"
for /f "delims=" %%K in ('powershell.exe -NoProfile -Command "(Get-CimInstance -ClassName SoftwareLicensingService).OA3xOriginalProductKey" 2^>nul') do set "OEM_KEY=%%K"

echo.
if defined PRODUCT_KEY (
    echo Registry backup product key: %PRODUCT_KEY%
) else (
    echo No registry backup product key was found.
)
if defined OEM_KEY (
    echo OEM firmware product key: %OEM_KEY%
) else (
    echo No OEM product key was found in firmware.
)

if not defined PRODUCT_KEY if not defined OEM_KEY (
    exit /b 1
)
