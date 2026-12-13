@echo off
setlocal
cd /d "%~dp0"
set "WATCHER_PS1=%~dp0core\watcher.ps1"

powershell.exe -NoProfile -ExecutionPolicy Bypass -Command ^
  "$taskName = 'AntigravityModWatcher';" ^
  "$action = New-ScheduledTaskAction -Execute \"$env:WINDIR\System32\conhost.exe\" -Argument \"--headless powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `\"$env:WATCHER_PS1`\"\";" ^
  "$tLogon = New-ScheduledTaskTrigger -AtLogOn -User $env:USERNAME;" ^
  "$tRepeat = New-ScheduledTaskTrigger -Once -At (Get-Date).AddMinutes(1) -RepetitionInterval (New-TimeSpan -Minutes 5);" ^
  "$settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable -MultipleInstances IgnoreNew -ExecutionTimeLimit ([TimeSpan]::Zero);" ^
  "Unregister-ScheduledTask -TaskName 'AntigravityUnifiedWatcher' -Confirm:$false -ErrorAction SilentlyContinue;" ^
  "Register-ScheduledTask -TaskName $taskName -Action $action -Trigger @($tLogon, $tRepeat) -Settings $settings -Description 'Antigravity Mod Watcher (Auto-Recovery)' -Force | Out-Null;" ^
  "Get-CimInstance Win32_Process -Filter \"Name='powershell.exe'\" | Where-Object { $_.ProcessId -ne $PID -and ($_.CommandLine -like \"*$env:WATCHER_PS1*\" -or $_.CommandLine -like '*antigravity-mod-watcher*watcher.ps1*' -or $_.CommandLine -like '*antigravity-unified-watcher*watcher.ps1*') } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue };" ^
  "Start-ScheduledTask -TaskName $taskName"

echo.
echo [SUCCESS] Antigravity Mod Watcher registered in Task Scheduler and started.
echo.
pause
