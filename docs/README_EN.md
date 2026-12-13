# Antigravity Mod Watcher

[日本語](../README.md)

A background watcher for Antigravity 2.x on Windows that monitors `app.asar` resets caused by official updates and automatically re-applies your installed mods in sequence.

- Download: [antigravity-mod-watcher-main.zip](https://github.com/Feldschlacht/antigravity-mod-watcher/archive/refs/heads/main.zip)

## Supported Mods
The watcher automatically detects whichever of the following mods are present in your environment and applies them in sequence:

1. **Japanese Localization Mod ([antigravity-ja](https://note.com/cozy_auklet6005/n/n31d619524bcc))**
   - Japanese localization mod by kimura. Auto-detected at the default path (`%LOCALAPPDATA%\antigravity-ja\patcher.js`).
2. **Quota HUD ([antigravity-quota-hud](https://github.com/Feldschlacht/antigravity-quota-hud))**
   - Auto-detected in the same parent folder as `antigravity-quota-hud` (or `antigravity-quota-hud-main`).
3. **Context HUD ([antigravity-context-hud](https://github.com/Feldschlacht/antigravity-context-hud))**
   - Auto-detected in the same parent folder as `antigravity-context-hud` (or `antigravity-context-hud-main`).

### Recommended Folder Layout
```text
<any-parent-folder>/
├── antigravity-mod-watcher/   (or -main)
├── antigravity-quota-hud/     (or -main)
└── antigravity-context-hud/   (or -main)
```

## Features
- **Task Scheduler Persistence & System Tray Icon**:
  - Runs in the background via Windows Task Scheduler (`AntigravityModWatcher`, at logon + 5-minute keep-alive check, no UAC required).
  - Shows a status dot in the system tray (green: all mods patched / yellow: waiting or patching / red: error) with a right-click menu to open `watcher.log` or exit.
- **Auto Re-Patch After Official Updates**:
  - If Antigravity launches unpatched right after an official update, the watcher automatically closes it, re-applies your mods, and relaunches Antigravity.
  - If you are actively working (Antigravity has been running for 2+ minutes), it does not force-close the app and waits quietly until you close it before re-applying mods.
- **No Node.js Required**:
  - Automatically falls back to `Antigravity.exe` (`ELECTRON_RUN_AS_NODE=1`) to run each mod's patcher even when Node.js is not installed.
- **Single-Instance & Cached Polling**:
  - Uses the `Local\AntigravityModWatcher` mutex to prevent duplicate instances and skips disk reads while `app.asar` size, timestamp, and mod versions remain unchanged.

## Usage
- **Register & Start**: Run `install-watcher.bat` (registers the Scheduled Task and starts immediately).
- **Unregister & Stop**: Run `uninstall-watcher.bat`.
- **Manual Start / Stop**: Run `start-watcher.bat` / `stop-watcher.bat`.

## Logs & Backups
- Runtime logs are written to `watcher.log` in the same folder (auto-rotated above 512 KB).
- When an unpatched vanilla `app.asar` is detected after an official update, a clean backup is automatically saved to the `backup/` folder.

## Acknowledgements
Safe Electron `app.asar` patching techniques and background watcher design were inspired by kimura's article on the Antigravity Japanese Localization Mod. Thank you.
- Reference: https://note.com/cozy_auklet6005/n/n31d619524bcc
