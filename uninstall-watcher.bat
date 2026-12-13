@echo off
setlocal
set "WATCHER_PS1=%~dp0core\watcher.ps1"
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command ^
  "$sc = Join-Path ([Environment]::GetFolderPath('Startup')) 'AntigravityUnifiedWatcher.lnk'; if (Test-Path $sc) { Remove-Item $sc -Force };" ^
  "Unregister-ScheduledTask -TaskName 'AntigravityModWatcher' -Confirm:$false -ErrorAction SilentlyContinue;" ^
  "Unregister-ScheduledTask -TaskName 'AntigravityUnifiedWatcher' -Confirm:$false -ErrorAction SilentlyContinue;" ^
  "Get-CimInstance Win32_Process -Filter \"Name='powershell.exe'\" | Where-Object { $_.ProcessId -ne $PID -and ($_.CommandLine -like \"*$env:WATCHER_PS1*\" -or $_.CommandLine -like '*antigravity-mod-watcher*watcher.ps1*' -or $_.CommandLine -like '*antigravity-unified-watcher*watcher.ps1*') } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }"
echo.
echo [SUCCESS] Antigravity Mod Watcher uninstalled and stopped.
echo.
pause
