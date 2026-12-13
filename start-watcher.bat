@echo off
setlocal
cd /d "%~dp0"
set "CONHOST=%WINDIR%\System32\conhost.exe"
set "PSEXE=%WINDIR%\System32\WindowsPowerShell\v1.0\powershell.exe"
set "WATCHER_PS1=%~dp0core\watcher.ps1"

powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "Get-CimInstance Win32_Process -Filter \"Name='powershell.exe'\" | Where-Object { $_.ProcessId -ne $PID -and $_.CommandLine -like \"*$env:WATCHER_PS1*\" } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }"
start "" "%CONHOST%" --headless "%PSEXE%" -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "%WATCHER_PS1%"
echo.
echo [SUCCESS] Antigravity Mod Watcher started.
echo.
pause
