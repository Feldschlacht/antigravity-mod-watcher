@echo off
setlocal
set "WATCHER_PS1=%~dp0core\watcher.ps1"
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "Get-CimInstance Win32_Process -Filter \"Name='powershell.exe'\" | Where-Object { $_.ProcessId -ne $PID -and $_.CommandLine -like \"*$env:WATCHER_PS1*\" } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }"
echo.
echo [SUCCESS] Antigravity Mod Watcher stopped.
echo.
pause
