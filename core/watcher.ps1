# Antigravity Mod Watcher - watcher.ps1 (Tray Icon + Auto-Recovery Edition)
$ErrorActionPreference = "Continue"

$asar = Join-Path $env:LOCALAPPDATA "Programs\antigravity\resources\app.asar"
$exe = Join-Path $env:LOCALAPPDATA "Programs\antigravity\Antigravity.exe"

$coreDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$watcherRoot = Split-Path -Parent $coreDir
$parentDir = Split-Path -Parent $watcherRoot
$logFile = Join-Path $watcherRoot "watcher.log"
$backupDir = Join-Path $watcherRoot "backup"

function Resolve-SiblingPatcher([string[]]$folderNames) {
    foreach ($name in $folderNames) {
        $candidate = Join-Path $parentDir "$name\core\patcher.js"
        if (Test-Path $candidate) { return $candidate }
    }
    return (Join-Path $parentDir "$($folderNames[0])\core\patcher.js")
}

$jaPatcher = Join-Path $env:LOCALAPPDATA "antigravity-ja\patcher.js"
$hudPatcher = Resolve-SiblingPatcher @("antigravity-quota-hud", "antigravity-quota-hud-main")
$ctxPatcher = Resolve-SiblingPatcher @("antigravity-context-hud", "antigravity-context-hud-main", "antigravity-context-bar", "antigravity-context-bar-main")

$isJa = [System.Globalization.CultureInfo]::CurrentUICulture.Name.StartsWith("ja")
$tr = if ($isJa) {
    @{
        starting = "起動中..."
        openLog = "ログを開く (watcher.log)"
        exitWatcher = "ウォッチャーを終了"
        trayException = "監視例外を捕捉"
        asarMissing = "app.asar 未検出"
        updaterWait = "公式アプデ待機中"
        allPatched = "全Mod適用済み"
        asarRetry = "app.asar 読込リトライ中"
        errMax = "適用エラー (3回失敗)"
        autoRestarting = "自動再起動してMod適用中"
        waitClose = "AG終了待機中 (更新あり)"
        waitLock = "app.asar ロック待機中"
        applying = "Mod 適用中..."
        errPrefix = "適用エラー"
        watchError = "監視エラー"
    }
} else {
    @{
        starting = "Starting..."
        openLog = "Open log (watcher.log)"
        exitWatcher = "Exit Watcher"
        trayException = "Watcher exception caught"
        asarMissing = "app.asar not found"
        updaterWait = "Waiting for official update"
        allPatched = "All mods patched"
        asarRetry = "Retrying app.asar read"
        errMax = "Patch error (failed 3x)"
        autoRestarting = "Auto-restarting to apply mods"
        waitClose = "Waiting for AG to close"
        waitLock = "Waiting for app.asar lock"
        applying = "Applying mods..."
        errPrefix = "Patch error"
        watchError = "Watcher error"
    }
}

function Log-Message([string]$msg) {
    $time = (Get-Date).ToString("yyyy-MM-dd HH:mm:ss")
    $line = "[$time] $msg"
    try {
        if ((Test-Path $logFile) -and (Get-Item $logFile -ErrorAction SilentlyContinue).Length -gt 512KB) {
            Move-Item -Path $logFile -Destination "$logFile.old" -Force -ErrorAction SilentlyContinue
        }
        Add-Content -Path $logFile -Value $line -Encoding UTF8 -ErrorAction SilentlyContinue
    } catch {}
}

$mutexCreated = $false
$watcherMutex = $null
try {
    $watcherMutex = New-Object System.Threading.Mutex($true, "Local\AntigravityModWatcher", [ref]$mutexCreated)
} catch {
    Log-Message "Mutex initialization warning: $($_.Exception.Message)"
    $mutexCreated = $true
}

if (-not $mutexCreated) {
    exit 0
}

Log-Message "Antigravity Mod Watcher started (PID=$PID). Monitoring: $asar"

function Get-ExpectedJaMarker {
    $base = "Antigravity UI Japanese Localization Mod"
    try {
        if (Test-Path $jaPatcher) {
            $m = Select-String -Path $jaPatcher -Pattern 'const VERSION = "([^"]+)"' | Select-Object -First 1
            if ($m -and $m.Matches.Count -gt 0) {
                return "$base v$($m.Matches[0].Groups[1].Value)"
            }
        }
    } catch {}
    return $base
}

function Get-ExpectedModMarker([string]$patcherPath, [string]$basePrefix) {
    try {
        if (Test-Path $patcherPath) {
            $m = Select-String -Path $patcherPath -Pattern 'const VERSION = "([^"]+)"' | Select-Object -First 1
            if ($m -and $m.Matches.Count -gt 0) {
                return "$basePrefix v$($m.Matches[0].Groups[1].Value)=="
            }
        }
    } catch {}
    return $basePrefix
}

function Invoke-ElectronNodePatcher([string]$patcherPath, [string[]]$extraArgs = @()) {
    $env:ELECTRON_RUN_AS_NODE = "1"
    try {
        $argList = @('"{0}"' -f $patcherPath) + $extraArgs
        $proc = Start-Process -FilePath $exe -ArgumentList $argList -Wait -PassThru -WindowStyle Hidden
        return $proc.ExitCode
    } catch {
        return -1
    } finally {
        Remove-Item Env:\ELECTRON_RUN_AS_NODE -ErrorAction SilentlyContinue
    }
}

function Invoke-JaPatcher {
    return (Invoke-ElectronNodePatcher $jaPatcher)
}

function Invoke-NodePatcher([string]$patcherPath, [string[]]$extraArgs = @()) {
    $nodeCmd = Get-Command "node.exe" -ErrorAction SilentlyContinue
    if ($nodeCmd) {
        try {
            $argList = @('"{0}"' -f $patcherPath) + $extraArgs
            $proc = Start-Process -FilePath $nodeCmd.Source -ArgumentList $argList -Wait -PassThru -WindowStyle Hidden
            if ($proc.ExitCode -eq 0) {
                return 0
            }
        } catch {}
    }
    return (Invoke-ElectronNodePatcher $patcherPath $extraArgs)
}

function Test-UpdaterRunning {
    try {
        return [bool](Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.Path -like "*antigravity-updater*" -or $_.ProcessName -like "*antigravity-updater*" })
    } catch {
        return $false
    }
}

function Get-GuiAppProcesses {
    $result = @()
    try {
        $wmiProcs = Get-CimInstance Win32_Process -Filter "Name='Antigravity.exe'" -ErrorAction SilentlyContinue
        foreach ($p in $wmiProcs) {
            $cmd = [string]$p.CommandLine
            if ($cmd -notlike "*sidecar_sdk*" -and $cmd -notlike "*patcher.js*") {
                $gp = Get-Process -Id $p.ProcessId -ErrorAction SilentlyContinue
                if ($gp) {
                    $result += $gp
                }
            }
        }
    } catch {}
    return $result
}

function Test-AsarWritable {
    try {
        $f = [System.IO.File]::Open($asar, "Open", "ReadWrite", "None")
        $f.Close()
        return $true
    } catch {
        return $false
    }
}

function Start-GuiApp {
    Log-Message "Auto-relaunching Antigravity.exe..."
    $launchCmd = '"{0}"' -f $exe
    try {
        (New-Object -ComObject WScript.Shell).Run($launchCmd, 1, $false)
    } catch {
        Start-Process -FilePath $exe -ErrorAction SilentlyContinue
    }
}

function Read-AsarInspection([string]$jaMarker, [string]$hudMarker, [string]$ctxMarker) {
    $needJa = Test-Path $jaPatcher
    $needHud = Test-Path $hudPatcher
    $needCtx = Test-Path $ctxPatcher

    $stream = [System.IO.File]::Open($asar, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::ReadWrite)
    try {
        $enc = [System.Text.Encoding]::GetEncoding(28591)
        $reader = New-Object System.IO.StreamReader($stream, $enc)
        $sample = $reader.ReadToEnd()
        $reader.Close()
    } finally {
        $stream.Close()
    }

    $hasJaAny = $sample.Contains("Antigravity UI Japanese Localization Mod")
    $hasJa = if ($needJa) { $sample.Contains($jaMarker) } else { $true }
    $hasHud = if ($needHud) { $sample.Contains($hudMarker) } else { $true }
    $hasCtx = if ($needCtx) { $sample.Contains($ctxMarker) } else { $true }

    return @{
        NeedJa = $needJa
        NeedHud = $needHud
        NeedCtx = $needCtx
        HasJaAny = $hasJaAny
        HasJa = $hasJa
        HasHud = $hasHud
        HasCtx = $hasCtx
        HasRawHud = $sample.Contains("// ==Antigravity Quota HUD Mod")
        HasRawCtx = ($sample.Contains("// ==Antigravity Context HUD") -or $sample.Contains("// ==Antigravity Context Bar Mod"))
        AllPatched = ($hasJa -and $hasHud -and $hasCtx)
    }
}

# --- タスクトレイアイコン初期化 ---
$script:trayEnabled = $false
$script:notifyIcon = $null
$script:trayIcons = @{}
$script:statusMenuItem = $null
$script:lastTraySig = ""

function New-DotIcon([System.Drawing.Color]$fillColor) {
    $size = 32
    $bmp = New-Object System.Drawing.Bitmap $size, $size
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $g.Clear([System.Drawing.Color]::Transparent)
    $bgBrush = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(230, 24, 24, 27))
    $g.FillEllipse($bgBrush, 2, 2, 28, 28)
    $dotBrush = New-Object System.Drawing.SolidBrush $fillColor
    $g.FillEllipse($dotBrush, 6, 6, 20, 20)
    $ringPen = New-Object System.Drawing.Pen ([System.Drawing.Color]::FromArgb(210, 255, 255, 255), 2)
    $g.DrawEllipse($ringPen, 2, 2, 27, 27)
    $ringPen.Dispose()
    $dotBrush.Dispose()
    $bgBrush.Dispose()
    $g.Dispose()
    $hIcon = $bmp.GetHicon()
    $icon = [System.Drawing.Icon]::FromHandle($hIcon)
    $cloned = $icon.Clone()
    $icon.Dispose()
    $bmp.Dispose()
    return $cloned
}

function Set-TrayStatus([string]$state, [string]$summaryText) {
    if (-not $script:trayEnabled -or -not $script:notifyIcon) { return }
    $timeStr = (Get-Date).ToString("HH:mm")
    $fullTip = "AG Watcher: $summaryText ($timeStr)"
    if ($fullTip.Length -gt 63) {
        $fullTip = $fullTip.Substring(0, 63)
    }
    $sig = "$state|$fullTip"
    if ($sig -eq $script:lastTraySig) { return }
    $script:lastTraySig = $sig
    try {
        if ($script:trayIcons.ContainsKey($state)) {
            $script:notifyIcon.Icon = $script:trayIcons[$state]
        }
        $script:notifyIcon.Text = $fullTip
        if ($script:statusMenuItem) {
            $script:statusMenuItem.Text = "$summaryText ($timeStr / PID:$PID)"
        }
    } catch {}
}

try {
    # 高DPI環境 (150%等) で右クリックメニューがぼやけるのを防ぐため Per-Monitor V2 DPI 対応を有効化
    try {
        Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public static class AgWatcherDpi {
    [DllImport("user32.dll")]
    public static extern bool SetProcessDpiAwarenessContext(IntPtr dpiFlag);
    [DllImport("user32.dll")]
    public static extern bool SetProcessDPIAware();
}
"@ -ErrorAction SilentlyContinue
        if (-not [AgWatcherDpi]::SetProcessDpiAwarenessContext([IntPtr](-4))) {
            [void][AgWatcherDpi]::SetProcessDPIAware()
        }
    } catch {}

    Add-Type -AssemblyName System.Windows.Forms
    Add-Type -AssemblyName System.Drawing
    [System.Windows.Forms.Application]::EnableVisualStyles()
    [System.Windows.Forms.Application]::SetUnhandledExceptionMode([System.Windows.Forms.UnhandledExceptionMode]::CatchException)
    [System.Windows.Forms.Application]::add_ThreadException({
        param($sender, $eventArgs)
        try {
            $ex = $eventArgs.Exception
            $detail = if ($ex) { "$($ex.GetType().FullName): $($ex.Message) | $($ex.StackTrace)" } else { "Unknown ThreadException" }
            Log-Message "WinForms ThreadException caught: $detail"
            Set-TrayStatus "error" $tr.trayException
        } catch {}
    })
    [System.AppDomain]::CurrentDomain.add_UnhandledException({
        param($sender, $eventArgs)
        try {
            Log-Message "AppDomain UnhandledException (IsTerminating=$($eventArgs.IsTerminating)): $($eventArgs.ExceptionObject)"
        } catch {}
    })

    $script:trayIcons["ok"] = New-DotIcon ([System.Drawing.Color]::FromArgb(255, 74, 222, 128))
    $script:trayIcons["wait"] = New-DotIcon ([System.Drawing.Color]::FromArgb(255, 250, 204, 21))
    $script:trayIcons["error"] = New-DotIcon ([System.Drawing.Color]::FromArgb(255, 248, 113, 113))

    $script:notifyIcon = New-Object System.Windows.Forms.NotifyIcon
    $script:notifyIcon.Icon = $script:trayIcons["wait"]
    $script:notifyIcon.Text = "AG Watcher: $($tr.starting)"
    $script:notifyIcon.Visible = $true

    $menu = New-Object System.Windows.Forms.ContextMenuStrip
    $script:statusMenuItem = New-Object System.Windows.Forms.ToolStripMenuItem "AG Mod Watcher (PID:$PID)"
    $script:statusMenuItem.Enabled = $false
    [void]$menu.Items.Add($script:statusMenuItem)
    [void]$menu.Items.Add((New-Object System.Windows.Forms.ToolStripSeparator))

    $logItem = New-Object System.Windows.Forms.ToolStripMenuItem $tr.openLog
    $logItem.Add_Click({
        try {
            if (Test-Path $logFile) {
                Start-Process -FilePath "notepad.exe" -ArgumentList @($logFile)
            }
        } catch {}
    })
    [void]$menu.Items.Add($logItem)

    [void]$menu.Items.Add((New-Object System.Windows.Forms.ToolStripSeparator))

    $exitItem = New-Object System.Windows.Forms.ToolStripMenuItem $tr.exitWatcher
    $exitItem.Add_Click({
        try {
            Log-Message "Watcher exited via tray menu (PID=$PID)."
            if ($script:pollTimer) { $script:pollTimer.Stop() }
            if ($script:notifyIcon) {
                $script:notifyIcon.Visible = $false
                $script:notifyIcon.Dispose()
            }
            [System.Windows.Forms.Application]::Exit()
        } catch {
            Log-Message "Tray exit handler exception: $($_.Exception.Message)"
        }
    })
    [void]$menu.Items.Add($exitItem)

    $script:notifyIcon.ContextMenuStrip = $menu
    $script:trayEnabled = $true
} catch {
    Log-Message "Tray icon initialization skipped: $($_.Exception.Message)"
    $script:trayEnabled = $false
}

$script:okStamp = ""
$script:checkedStamp = ""
$script:cachedInspect = $null
$script:failStamp = ""
$script:failCount = 0
$script:consecutiveFailCount = 0
$script:autoRestartStamp = ""
$script:lastAutoRestartAt = [DateTime]::MinValue
$script:noticeKey = ""
$script:recentUpdaterAt = [DateTime]::MinValue
$script:isTickRunning = $false

function Write-Notice([string]$stampKey, [string]$msg) {
    $k = "$stampKey|$msg"
    if ($k -ne $script:noticeKey) {
        Log-Message $msg
        $script:noticeKey = $k
    }
}

function Add-Failure([string]$stampKey) {
    if ($stampKey -ne $script:failStamp) {
        $script:failStamp = $stampKey
        $script:failCount = 0
    }
    $script:failCount++
}

function Invoke-WatcherTick {
    $nextIntervalMs = 3000
    try {
        if (-not (Test-Path $asar)) {
            Set-TrayStatus "wait" $tr.asarMissing
            return $nextIntervalMs
        }

        $hudPatcher = Resolve-SiblingPatcher @("antigravity-quota-hud", "antigravity-quota-hud-main")
        $ctxPatcher = Resolve-SiblingPatcher @("antigravity-context-hud", "antigravity-context-hud-main", "antigravity-context-bar", "antigravity-context-bar-main")
        $item = Get-Item $asar -ErrorAction Stop
        $jaMarker = Get-ExpectedJaMarker
        $hudMarker = Get-ExpectedModMarker $hudPatcher "// ==Antigravity Quota HUD Mod"
        $ctxMarker = Get-ExpectedModMarker $ctxPatcher "// ==Antigravity Context HUD"
        $stamp = "$($item.Length)-$($item.LastWriteTimeUtc.Ticks)-$jaMarker-$hudMarker-$ctxMarker"

        if (Test-UpdaterRunning) {
            $script:recentUpdaterAt = Get-Date
            Write-Notice $stamp "Updater is running; waiting..."
            Set-TrayStatus "wait" $tr.updaterWait
            return 500
        }

        if ($stamp -eq $script:okStamp) {
            Set-TrayStatus "ok" $tr.allPatched
            return $nextIntervalMs
        }

        if ($stamp -ne $script:checkedStamp -or -not $script:cachedInspect) {
            try {
                $script:cachedInspect = Read-AsarInspection $jaMarker $hudMarker $ctxMarker
                $script:checkedStamp = $stamp
            } catch {
                Set-TrayStatus "wait" $tr.asarRetry
                return 1000
            }
        }

        if ($script:cachedInspect.AllPatched) {
            $script:okStamp = $stamp
            $script:failStamp = ""
            $script:failCount = 0
            $script:noticeKey = ""
            Set-TrayStatus "ok" $tr.allPatched
            return $nextIntervalMs
        }

        if (($stamp -eq $script:failStamp -and $script:failCount -ge 3) -or $script:consecutiveFailCount -ge 3) {
            Write-Notice $stamp "Patch failed 3 times consecutively (failCount=$($script:failCount), consecutive=$($script:consecutiveFailCount)); stopping auto-patch to prevent loop."
            Set-TrayStatus "error" $tr.errMax
            return $nextIntervalMs
        }

        $shouldRelaunch = $false
        $guiProcs = @(Get-GuiAppProcesses)
        if ($guiProcs.Count -gt 0) {
            $cutoff = (Get-Date).AddMinutes(-2)
            $olderProcs = @($guiProcs | Where-Object {
                try {
                    $_.StartTime -le $cutoff
                } catch {
                    $true
                }
            })
            $isRecentLaunch = ($olderProcs.Count -eq 0) -or ($script:recentUpdaterAt -gt (Get-Date).AddMinutes(-3))
            $inCooldown = ($script:lastAutoRestartAt -gt (Get-Date).AddMinutes(-10))
            $alreadyAutoTried = ($script:autoRestartStamp -eq $stamp) -or $inCooldown -or ($script:consecutiveFailCount -ge 1) -or ($stamp -eq $script:failStamp -and $script:failCount -ge 1)

            if ($isRecentLaunch -and -not $alreadyAutoTried) {
                $script:autoRestartStamp = $stamp
                $script:lastAutoRestartAt = Get-Date
                $shouldRelaunch = $true
                Set-TrayStatus "wait" $tr.autoRestarting
                Log-Message "Unpatched Antigravity detected right after update/launch (HasJa: $($script:cachedInspect.HasJa), HasHud: $($script:cachedInspect.HasHud), HasCtx: $($script:cachedInspect.HasCtx)). Closing app to apply mods and auto-restart..."

                foreach ($gp in $guiProcs) {
                    try { [void]$gp.CloseMainWindow() } catch {}
                }
                for ($w = 0; $w -lt 30; $w++) {
                    if (@(Get-GuiAppProcesses).Count -eq 0) { break }
                    Start-Sleep -Milliseconds 500
                }
                foreach ($gp in @(Get-GuiAppProcesses)) {
                    try { Stop-Process -Id $gp.Id -Force -ErrorAction SilentlyContinue } catch {}
                }
            } else {
                Write-Notice $stamp "Patch needed (HasJa: $($script:cachedInspect.HasJa) [$jaMarker], HasHud: $($script:cachedInspect.HasHud), HasCtx: $($script:cachedInspect.HasCtx)), waiting for Antigravity to close..."
                Set-TrayStatus "wait" $tr.waitClose
                return 1000
            }
        }

        $ready = $false
        for ($i = 0; $i -lt 60; $i++) {
            if (-not (Test-UpdaterRunning) -and (@(Get-GuiAppProcesses).Count -eq 0) -and (Test-AsarWritable)) {
                $ready = $true
                break
            }
            Start-Sleep -Milliseconds 500
        }

        if (-not $ready) {
            Log-Message "app.asar is locked or busy; will retry."
            Set-TrayStatus "wait" $tr.waitLock
            if ($shouldRelaunch) {
                Start-GuiApp
            }
            return 1000
        }

        Set-TrayStatus "wait" $tr.applying
        Log-Message "Change detected (Length: $($item.Length), HasJa: $($script:cachedInspect.HasJa) [$jaMarker], HasHud: $($script:cachedInspect.HasHud), HasCtx: $($script:cachedInspect.HasCtx)). Preparing serial patch..."

        if (-not $script:cachedInspect.HasJaAny -and -not $script:cachedInspect.HasRawHud -and -not $script:cachedInspect.HasRawCtx) {
            try {
                if (-not (Test-Path $backupDir)) {
                    New-Item -ItemType Directory -Path $backupDir -Force | Out-Null
                }
                $vInfo = [System.Diagnostics.FileVersionInfo]::GetVersionInfo($exe).ProductVersion
                $verTag = if ($vInfo) { "v$vInfo" } else { (Get-Date).ToString("yyyyMMdd_HHmmss") }
                $verBackup = Join-Path $backupDir "app.asar.original_$verTag"
                if (-not (Test-Path $verBackup)) {
                    Copy-Item -Path $asar -Destination $verBackup -Force
                    Log-Message "Auto-backed up fresh vanilla original: $verBackup"
                }
            } catch {
                Log-Message "Backup warning: $($_.Exception.Message)"
            }
        }

        $allStepsOk = $true

        if ($script:cachedInspect.NeedJa -and -not $script:cachedInspect.HasJa) {
            Log-Message "Applying Japanese Localization Mod ($jaMarker)..."
            $jaCode = Invoke-JaPatcher
            if ($jaCode -eq 0) {
                Log-Message "Japanese Mod successfully applied."
            } else {
                Log-Message "Japanese Mod patch returned exit code: $jaCode"
                $allStepsOk = $false
            }
        }

        if ($script:cachedInspect.NeedHud -and -not $script:cachedInspect.HasHud) {
            Log-Message "Applying Antigravity Quota HUD..."
            $hudCode = Invoke-NodePatcher $hudPatcher
            if ($hudCode -eq 0) {
                Log-Message "Antigravity Quota HUD successfully applied."
            } else {
                Log-Message "Antigravity Quota HUD patch returned exit code: $hudCode"
                $allStepsOk = $false
            }
        }

        if ($script:cachedInspect.NeedCtx -and -not $script:cachedInspect.HasCtx) {
            Log-Message "Applying Antigravity Context HUD..."
            $ctxCode = Invoke-NodePatcher $ctxPatcher
            if ($ctxCode -eq 0) {
                Log-Message "Antigravity Context HUD successfully applied."
            } else {
                Log-Message "Antigravity Context HUD patch returned exit code: $ctxCode"
                $allStepsOk = $false
            }
        }

        $script:checkedStamp = ""
        $script:cachedInspect = $null
        $verified = $false
        $postInspect = $null
        try {
            $postInspect = Read-AsarInspection $jaMarker $hudMarker $ctxMarker
            if ($allStepsOk -and $postInspect.AllPatched) {
                $verified = $true
            }
        } catch {
            $verified = $false
        }

        if ($verified) {
            $updatedItem = Get-Item $asar -ErrorAction SilentlyContinue
            if ($updatedItem) {
                $newStamp = "$($updatedItem.Length)-$($updatedItem.LastWriteTimeUtc.Ticks)-$jaMarker-$hudMarker-$ctxMarker"
                $script:okStamp = $newStamp
                $script:checkedStamp = $newStamp
                $script:cachedInspect = $postInspect
            }
            $script:failStamp = ""
            $script:failCount = 0
            $script:consecutiveFailCount = 0
            $script:noticeKey = ""
            Set-TrayStatus "ok" $tr.allPatched
            Log-Message "Serial patching completed successfully."
        } else {
            Add-Failure $stamp
            $script:consecutiveFailCount++
            Set-TrayStatus "error" "$($tr.errPrefix) ($($script:failCount)/3)"
            Log-Message "Serial patching had errors (attempt $($script:failCount)/3, consecutive $($script:consecutiveFailCount)/3; HasJa=$($postInspect.HasJa), HasHud=$($postInspect.HasHud), HasCtx=$($postInspect.HasCtx))."
        }

        if ($shouldRelaunch) {
            Start-GuiApp
        }
    } catch {
        Log-Message "Watcher loop exception: $($_.Exception.Message)"
        Set-TrayStatus "error" $tr.watchError
        return 2000
    }
    return $nextIntervalMs
}

if ($script:trayEnabled) {
    $script:pollTimer = New-Object System.Windows.Forms.Timer
    $script:pollTimer.Interval = 500
    $script:pollTimer.Add_Tick({
        if ($script:isTickRunning) { return }
        $script:isTickRunning = $true
        try {
            $script:pollTimer.Stop()
            $rawNext = @(Invoke-WatcherTick)
            $nextMs = 3000
            if ($rawNext.Count -gt 0) {
                try { $nextMs = [int]$rawNext[-1] } catch { $nextMs = 3000 }
            }
            if ($nextMs -lt 500) { $nextMs = 500 }
            $script:pollTimer.Interval = $nextMs
            $script:pollTimer.Start()
        } catch {
            Log-Message "Poll timer tick exception: $($_.Exception.GetType().FullName): $($_.Exception.Message)"
            try {
                $script:pollTimer.Interval = 3000
                $script:pollTimer.Start()
            } catch {}
        } finally {
            $script:isTickRunning = $false
        }
    })
    $script:pollTimer.Start()
    try {
        [System.Windows.Forms.Application]::Run()
    } finally {
        if ($script:notifyIcon) {
            $script:notifyIcon.Visible = $false
            $script:notifyIcon.Dispose()
        }
        foreach ($ic in $script:trayIcons.Values) {
            try { $ic.Dispose() } catch {}
        }
    }
} else {
    while ($true) {
        $ms = Invoke-WatcherTick
        Start-Sleep -Milliseconds $ms
    }
}
