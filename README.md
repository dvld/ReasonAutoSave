# Reason Auto-Save & Backup

A lightweight, cross-platform utility for **Reason Studios (Reason 13 & 14)** that adds automatic project saving and rolling timestamped backups on **Windows** and **macOS**—packaged as standalone installers with zero external runtime dependencies for end users.

---

## Features

* **Automated Saving & Rolling Backups:** Periodically triggers save (`Ctrl+S` / `Cmd+S`) while Reason is active and clones the active `.reason` project file into a dedicated `_Reason_AutoBackups` subfolder alongside your song.
* **Safe File Copying:** Uses Windows Volume Shadow Copy (`esentutl.exe`) on Windows and APFS cloning on macOS to back up open project files without file-locking errors.
* **Smart Recording & Focus Detection:** Only saves when Reason is the active window and automatically pauses while recording (`*` / `Ctrl+Enter` / `Cmd+Return` / transport active) so audio or MIDI takes are never interrupted.
* **Manual Pause Hotkey:** Toggle auto-save on or off anytime using **`Ctrl + Alt + P`** (Windows) or **`Control + Option + P`** (macOS).
* **Customizable Notifications:** Choose between floating color-coded HUD banners (6 screen positions), native OS notifications, classic tooltips, or silent mode.
* **Live Settings GUI:** Edit your Projects folder, save interval, max backup retention count, and notification style directly from the Windows System Tray or macOS Menu Bar—no reinstall required.
* **Automatic Startup:** Registers a Windows Task Scheduler logon task (with highest privileges and battery tolerance) or a macOS `LaunchAgent` during installation.

---

## Installation

### Windows (`ReasonAutoSave_Setup.exe`)

1. Download and run **`ReasonAutoSave_Setup.exe`**.
2. Accept the administrator prompt (required to register the background logon task).
3. Follow the setup wizard to select your **Reason Projects folder**, **save interval**, **backup count**, and **notification preferences**.
4. Once installed, manage settings anytime by right-clicking or double-clicking the **Reason Auto-Save** icon in the Windows System Tray.

### macOS (`ReasonAutoSave_Installer.pkg`)

1. Download and run **`ReasonAutoSave_Installer.pkg`** *(if downloaded from the internet, Right-Click > Open on first launch)*.
2. Follow the guided prompts to choose your **Reason Projects folder**, **save interval**, **backup count**, and **notification style**.
3. When prompted on first launch, grant **ReasonAutoSave** permission in **System Settings > Privacy & Security > Accessibility** so it can send `Cmd+S` to Reason and listen for `Control+Option+P`.
4. Access settings anytime from the `💾` icon in the top macOS Menu Bar.

---

## Configuration

Settings can be updated via the built-in **Settings...** window or by editing the configuration file directly:

* **Windows:** `C:\Program Files\ReasonAutoSave\settings.ini`
* **macOS:** `~/Library/Application Support/ReasonAutoSave/settings.json`

| Setting | Default | Description |
| :--- | :--- | :--- |
| `ProjectRootFolder` | `~/Music/Reason Studios/Projects` | Root directory scanned for active `.reason` project files (supports nested subfolders). |
| `BackupSubfolderName` | `_Reason_AutoBackups` | Subfolder created inside each song's directory to store rolling backups. |
| `SaveIntervalSeconds` | `180` | Time in seconds between auto-save cycles. |
| `MaxBackupsPerSong` | `20` | Maximum number of timestamped backups kept per song before rotating out the oldest. |
| `ShowTooltip` | `true` / `1` | Enables or disables on-screen status alerts. |
| `TooltipType` | `Gui` | Notification style: `Gui` (color-coded banner), `TrayTip` (OS toast), or `ToolTip` (Windows only). |
| `BannerPosition` | `BottomRight` | Screen corner/position for `Gui` banners (`BottomRight`, `BottomLeft`, `TopRight`, `TopLeft`, `TopCenter`, `Center`). |
| `BannerDurationMs` | `3000` | Display duration in milliseconds for `Gui` banners. |

---

## Keyboard Shortcuts

| Action | Windows | macOS |
| :--- | :--- | :--- |
| **Pause / Resume Auto-Save** | `Ctrl + Alt + P` | `Control + Option + P` |

---

## Building from Source

### Windows

**Requirements:** [AutoHotkey v2.0+](https://autohotkey.com) (with `Ahk2Exe`) and [Inno Setup 6/7+](https://jrsoftware.org).

1. Open **Ahk2Exe**, select `ReasonAutoSave.ahk` as the source, choose the **AutoHotkey v2 (64-bit)** base binary, and compile to `ReasonAutoSave.exe`.
2. Place `ReasonAutoSave.exe` and `ReasonAutoSaveInstaller.iss` in the same folder.
3. Open `ReasonAutoSaveInstaller.iss` in **Inno Setup Compiler** and press **`Ctrl + F9`** to generate `Output\ReasonAutoSave_Setup.exe`.

### macOS

**Requirements:** macOS with Xcode Command Line Tools (`xcode-select --install`).

1. Navigate to the macOS source directory containing `main.swift` and `pkg_scripts/postinstall`.
2. Make the postinstall script executable and compile the `.app` and `.pkg`:

```bash
chmod +x pkg_scripts/postinstall
mkdir -p build/ReasonAutoSave.app/Contents/MacOS build/ReasonAutoSave.app/Contents/Resources
swiftc main.swift -o build/ReasonAutoSave.app/Contents/MacOS/ReasonAutoSave
pkgbuild --root build --install-location /Applications --scripts pkg_scripts --identifier com.reasonautosave.pkg --version 1.0 ReasonAutoSave_Installer.pkg
```

---

## Uninstalling

* **Windows:** Open **Settings > Apps > Installed apps**, select **Reason Auto-Save & Backup**, and click **Uninstall**. This stops the background process, deletes the scheduled task, and removes the installation folder while leaving your `.reason` projects and backups untouched.
* **macOS:** Unload the LaunchAgent and remove the app:

```bash
launchctl bootout gui/\$(id -u) ~/Library/LaunchAgents/com.reasonautosave.agent.plist
rm -rf /Applications/ReasonAutoSave.app ~/Library/LaunchAgents/com.reasonautosave.agent.plist
```
