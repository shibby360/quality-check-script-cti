@echo off
setlocal

:: check if updater needs updating
:: normalizes crlf and lf line-endings
set "RESULT="
for /f "delims=" %%R in ('powershell -NoProfile -ExecutionPolicy Bypass -Command "$w = ((Invoke-WebRequest 'https://github.com/shibby360/quality-check-script-cti/raw/refs/heads/main/updater.bat' -UseBasicParsing).Content -replace '\r', ''); $l = ((Get-Content -Raw '%~dp0updater.bat') -replace '\r', ''); $hw = [BitConverter]::ToString([Security.Cryptography.SHA256]::Create().ComputeHash([Text.Encoding]::UTF8.GetBytes($w))); $hl = [BitConverter]::ToString([Security.Cryptography.SHA256]::Create().ComputeHash([Text.Encoding]::UTF8.GetBytes($l))); if ($hw -eq $hl) { 'keepgoing' } else { 'alarm' }"') do set "RESULT=%%R"

if "%RESULT%"=="alarm" (
   curl.exe -o updater.bat "https://raw.githubusercontent.com/shibby360/quality-check-script-cti/refs/heads/main/updater.bat"
   echo The updater was updated and needs to be re-run. Run updater.bat first then come back here to activation.bat.
   pause
   exit /b
)

:: Check if already running as Administrator
net session >nul 2>&1
if %errorlevel% neq 0 (
    echo Requesting administrator privileges...
    powershell -NoProfile -ExecutionPolicy Bypass -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
    exit /b
)

:: --- Admin-required commands start here ---
cd /d "%~dp0"
echo Running with administrator privileges.
powershell.exe -executionpolicy bypass -file ./LaptopTest.ps1

echo Review the PDF and make any necessary changes, then send it to printer.
echo Run cleanup.bat right before putting the computer away, don't make any changes after running it.
pause
