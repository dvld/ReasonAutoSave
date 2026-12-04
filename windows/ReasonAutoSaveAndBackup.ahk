#Requires AutoHotkey v2.0
#SingleInstance Force

; ==============================================================================
; ADMINISTRATOR ELEVATION
; ==============================================================================
; Reason Studios places an exclusive byte-range lock on open .reason files.
; Creating a Volume Shadow Copy (VSS) snapshot via PowerShell requires
; Administrator privileges, so this block automatically relaunches the script
; elevated if it wasn't started as an admin.
if not A_IsAdmin {
    try {
        if A_IsCompiled
            Run('*RunAs "' A_ScriptFullPath '"')
        else
            Run('*RunAs "' A_AhkPath '" "' A_ScriptFullPath '"')
    }
    ExitApp()
}

; ==============================================================================
; CONFIGURATION SETTINGS
; ==============================================================================
IniPath := A_ScriptDir "\settings.ini"

defaultProjects     := EnvGet("USERPROFILE") "\Music\Reason Studios\Projects"
ProjectRootFolder   := IniRead(IniPath, "Settings", "ProjectRootFolder", defaultProjects)
BackupSubfolderName := IniRead(IniPath, "Settings", "BackupSubfolderName", "_Reason_AutoBackups")
SaveIntervalSeconds := Integer(IniRead(IniPath, "Settings", "SaveIntervalSeconds", 180))            ; Auto-save frequency in seconds (180 = 3 minutes)
MaxBackupsPerSong   := Integer(IniRead(IniPath, "Settings", "MaxBackupsPerSong", 20))               ; Maximum rolling backups to retain per project
ShowTooltip         := (IniRead(IniPath, "Settings", "ShowTooltip", "1") = "1")                     ; Set to false to disable status notifications
TooltipType         := IniRead(IniPath, "Settings", "TooltipType", "Gui")                           ; Options: "Gui" (color-coded banner), "TrayTip" (Windows toast), "ToolTip" (classic)
BannerPosition      := IniRead(IniPath, "Settings", "BannerPosition", "BottomRight")                ; Options: "TopCenter", "TopLeft", "TopRight", "BottomLeft", "BottomRight", "Center"
BannerDurationMs    := IniRead(IniPath, "Settings", "BannerDurationMs", 3000)                       ; How long the banner/tooltip stays visible in milliseconds (3000 = 3s)

; Create a default settings.ini if one doesn't exist yet
if !FileExist(IniPath) {
    IniWrite(SaveIntervalSeconds, IniPath, "Settings", "SaveIntervalSeconds")
    IniWrite(MaxBackupsPerSong, IniPath, "Settings", "MaxBackupsPerSong")
    IniWrite(ProjectRootFolder, IniPath, "Settings", "ProjectRootFolder")
    IniWrite(BackupSubfolderName, IniPath, "Settings", "BackupSubfolderName")
    IniWrite(ShowTooltip ? "1" : "0", IniPath, "Settings", "ShowTooltip")
    IniWrite(TooltipType, IniPath, "Settings", "TooltipType")
    IniWrite(BannerPosition, IniPath, "Settings", "BannerPosition")
    IniWrite(BannerDurationMs, IniPath, "Settings", "BannerDurationMs")
}

; ==============================================================================
; SYSTEM TRAY MENU
; ==============================================================================
A_IconTip := "Reason Auto-Save & Backup"
Tray := A_TrayMenu
Tray.Delete() ; Clear default AutoHotkey menu items
Tray.Add("Settings...", (*) => ShowSettingsGui())
Tray.Add("Open Settings File (settings.ini)", (*) => Run('notepad.exe "' IniPath '"'))
Tray.Add("Open Projects Folder", (*) => Run('explorer.exe "' ProjectRootFolder '"'))
Tray.Add() ; Separator line
Tray.Add("Reload Script", (*) => Reload())
Tray.Add("Exit", (*) => ExitApp())
Tray.Default := "Settings..." ; Double-clicking the tray icon opens Settings

; ==============================================================================
; GLOBAL STATE & TIMER INITIALIZATION
; ==============================================================================
global ManualPaused := false       ; Tracks manual pause state (toggled via Ctrl+Alt+P)
global IsRecording := false       ; Tracks active recording state via transport hotkeys

; Start the recurring background timer for the auto-save routine
SetTimer(AutoSaveAndBackup, SaveIntervalSeconds * 1000)

; ==============================================================================
; HOTKEYS & RECORDING TRANSPORT DETECTION
; ==============================================================================

; Global Hotkey (Ctrl+Alt+P): Manually pause or resume auto-saving at any time
^!p:: {
    global ManualPaused
    ManualPaused := !ManualPaused
    if ShowTooltip {
        if ManualPaused
            ShowStatusTip("Reason Auto-Save: PAUSED (Manual)", "warn")
        else
            ShowStatusTip("Reason Auto-Save: RESUMED", "success")
    }
}

; Context-sensitive hotkeys: Active only when Reason is the focused window
#HotIf WinActive("ahk_exe Reason.exe")

; Detect Reason's standard Record shortcuts (Numpad * or Ctrl+Enter)
; Using "~" lets the keypress pass through to Reason normally while pausing auto-save
~NumpadMult::
~^Enter:: {
    global IsRecording
    IsRecording := true
    if ShowTooltip
        ShowStatusTip("Reason Auto-Save: Paused (Recording)", "warn")
}

; Detect Stop/Play shortcuts (Spacebar or Numpad 0) to resume auto-save after recording
~Space::
~Numpad0:: {
    global IsRecording
    if IsRecording {
        IsRecording := false
        if ShowTooltip
            ShowStatusTip("Reason Auto-Save: Resumed", "success")
    }
}
#HotIf

; ==============================================================================
; MAIN AUTO-SAVE & BACKUP ROUTINE
; ==============================================================================
; Triggered every SaveIntervalSeconds. Verifies that Reason is active and idle,
; sends Ctrl+S to save the project, waits for disk write completion, and triggers
; a timestamped VSS backup.
AutoSaveAndBackup() {
    global ManualPaused, IsRecording

    ; 1. Abort if auto-save is manually paused or if Reason is currently recording
    if (ManualPaused || IsRecording)
        return

    ; 2. Abort if Reason is not the currently active window
    if !WinActive("ahk_exe Reason.exe")
        return

    ; 3. Abort if the user is actively clicking/dragging or typed/moved within 1.5s
    if GetKeyState("LButton", "P") || GetKeyState("RButton", "P") || (A_TimeIdlePhysical < 1500)
        return

    ; 4. Ensure an actual saved .reason project is open (ignores unsaved "Song 1" templates)
    winTitle := WinGetTitle("A")
    if !InStr(winTitle, ".reason")
        return

    ; 5. Clean the window title to extract the exact filename (e.g., "*MyTrack.reason (Rack)" -> "MyTrack.reason")
    songName := RegExReplace(winTitle, "\s*\((Rack|Mixer)\)$", "")
    songName := RegExReplace(songName, "^\*+", "")
    songName := Trim(songName)

    ; 6. Locate the file on disk and record its last-modified timestamp before saving
    songPath := FindSongPath(songName)
    oldModTime := (songPath != "" && FileExist(songPath)) ? FileGetTime(songPath, "M") : ""

    ; 7. Trigger Reason's native Save command
    Send("^s")

    ; 8. Poll up to 5 seconds (25 x 200ms) for the file's modified timestamp to update
    if (songPath != "" && FileExist(songPath)) {
        loop 25 {
            Sleep(200)
            newModTime := FileGetTime(songPath, "M")
            if (newModTime != oldModTime) {
                Sleep(200) ; Brief buffer so Reason finishes flushing all write streams
                CreateVersionedBackup(songPath, songName)
                break
            }
        }
    } else if ShowTooltip {
        ; Project was saved via Ctrl+S, but lives outside ProjectRootFolder
        ShowStatusTip("Reason Auto-Saved (Outside Projects Folder): " songName, "warn")
    }
}

; ==============================================================================
; HELPER FUNCTIONS
; ==============================================================================

; Searches ProjectRootFolder (and all nested subfolders) for the matching .reason file.
; If duplicate filenames exist in different subfolders, returns the most recently modified one.
FindSongPath(songName) {
    bestMatch := ""
    latestTime := 0

    if DirExist(ProjectRootFolder) {
        loop files, ProjectRootFolder "\" songName, "FR" {
            if (A_LoopFileTimeModified > latestTime) {
                latestTime := A_LoopFileTimeModified
                bestMatch := A_LoopFileFullPath
            }
        }
    }
    return bestMatch
}

; Creates the _Reason_AutoBackups folder next to the active project file, copies
; the locked .reason file with a timestamp, and prunes older backups beyond MaxBackupsPerSong.
CreateVersionedBackup(songPath, songName) {
    SplitPath(songPath, &fileName, &fileDir, &fileExt, &nameNoExt)
    nameNoExt := RegExReplace(nameNoExt, '[\\/:*?"<>|]', "")
    backupDir := fileDir "\" BackupSubfolderName

    if !DirExist(backupDir)
        DirCreate(backupDir)

    timestamp := FormatTime(, "yyyy-MM-dd_HH-mm-ss")
    backupFile := backupDir "\" nameNoExt "_" timestamp "." fileExt

    try {
        CopyLockedFile(songPath, backupFile)
        CleanupOldBackups(backupDir, nameNoExt, fileExt)
        if ShowTooltip
            ShowStatusTip("Reason Auto-Saved & Backed Up: " songName, "success")
    } catch as err {
        if ShowTooltip
            ShowStatusTip("Backup Failed: " err.Message, "error")
    }
}

; Bypasses Reason's exclusive file lock by creating a temporary, silent Volume Shadow
; Copy (VSS) snapshot of the drive via PowerShell, copying the file out of the snapshot,
; and immediately deleting the temporary snapshot.
CopyLockedFile(srcPath, dstPath) {
    driveLetter := SubStr(srcPath, 1, 3) ; e.g., "C:\"
    relPath := SubStr(srcPath, 4)        ; e.g., "Users\...\MySong.reason"

    psScript := Format(
        "$s = (Get-WmiObject -List Win32_ShadowCopy).Create('{1}', 'ClientAccessible'); " .
        "if ($s.ReturnValue -ne 0) { exit $s.ReturnValue }; " .
        "$vss = Get-WmiObject Win32_ShadowCopy | Where-Object { $_.ID -eq $s.ShadowID }; " .
        "$src = Join-Path ($vss.DeviceObject + '\') '{2}'; " .
        "Copy-Item -LiteralPath $src -Destination '{3}' -Force; " .
        "$vss.Delete()",
        StrReplace(driveLetter, "'", "''"),
        StrReplace(relPath, "'", "''"),
        StrReplace(dstPath, "'", "''")
    )

    cmd := 'powershell -NoProfile -ExecutionPolicy Bypass -Command "' psScript '"'
    exitCode := RunWait(cmd, , "Hide")

    if (exitCode != 0 || !FileExist(dstPath))
        throw Error("VSS copy failed (Exit Code " exitCode ")")
}

; Sorts existing timestamped backups alphabetically (oldest to newest) and deletes
; the oldest files whenever the total count exceeds MaxBackupsPerSong.
CleanupOldBackups(backupDir, nameNoExt, fileExt) {
    files := []
    loop files, backupDir "\" nameNoExt "_*." fileExt {
        files.Push(A_LoopFileFullPath)
    }

    if (files.Length > MaxBackupsPerSong) {
        ; Bubble sort paths chronologically (yyyy-MM-dd_HH-mm-ss sorts naturally)
        loop files.Length - 1 {
            i := A_Index
            loop files.Length - i {
                j := A_Index
                if (StrCompare(files[j], files[j + 1]) > 0) {
                    temp := files[j]
                    files[j] := files[j + 1]
                    files[j + 1] := temp
                }
            }
        }

        deleteCount := files.Length - MaxBackupsPerSong
        loop deleteCount {
            try FileDelete(files[A_Index])
        }
    }
}

; Displays a status notification using TooltipType ("Gui", "TrayTip", or "ToolTip")
ShowStatusTip(msg, status := "success") {
    global TooltipType, BannerPosition, BannerDurationMs
    static banner := ""

    ; Destroy any existing custom banner before showing a new notification
    if IsObject(banner) {
        try banner.Destroy()
        banner := ""
    }

    switch StrLower(TooltipType) {
        case "gui":
            ; 1. Map status level to background and foreground hex colors
            switch StrLower(status) {
                case "error":
                    bgColor := "2E1414"   ; Deep dark red background
                    fgColor := "FF6B6B"   ; Bright coral-red text
                case "warn":
                    bgColor := "2B2412"   ; Deep dark amber background
                    fgColor := "FFD54F"   ; Warm gold/yellow text
                default:
                    bgColor := "14281D"   ; Deep dark emerald background
                    fgColor := "00FF88"   ; Bright mint-green text
            }

            ; 2. Create borderless, click-through, non-focus-stealing banner
            banner := Gui("+AlwaysOnTop -Caption +ToolWindow +E0x20")
            banner.BackColor := bgColor
            banner.SetFont("s13 Bold c" fgColor, "Segoe UI")
            banner.MarginX := 24
            banner.MarginY := 14
            banner.Add("Text", , msg)

            ; 3. Measure banner dimensions off-screen so corner positions align cleanly
            banner.Show("NoActivate AutoSize Hide")
            banner.GetPos(, , &w, &h)

            pad := 30 ; Margin from screen edges in pixels
            switch StrLower(BannerPosition) {
                case "topleft":
                    posOpt := Format("x{1} y{2}", pad, pad)
                case "topright":
                    posOpt := Format("x{1} y{2}", A_ScreenWidth - w - pad, pad)
                case "topcenter":
                    posOpt := Format("x{1} y{2}", (A_ScreenWidth - w) // 2, pad + 10)
                case "bottomleft":
                    posOpt := Format("x{1} y{2}", pad, A_ScreenHeight - h - pad - 40)
                case "center":
                    posOpt := "Center"
                default: ; "BottomRight"
                    posOpt := Format("x{1} y{2}", A_ScreenWidth - w - pad, A_ScreenHeight - h - pad - 40)
            }

            banner.Show("NoActivate " posOpt)
            SetTimer(() => (IsObject(banner) ? banner.Destroy() : ""), -Abs(BannerDurationMs))

        case "traytip":
            ; Map status level to native Windows toast icon and title
            ; Icon flags: 1 = Info, 2 = Warning, 3 = Error; +16 = Mute Windows' built-in toast sound (handled above)
            switch StrLower(status) {
                case "error":
                    iconFlag := 3
                    toastTitle := "Reason Auto-Save — Error"
                case "warn":
                    iconFlag := 2
                    toastTitle := "Reason Auto-Save — Notice"
                default:
                    iconFlag := 1
                    toastTitle := "Reason Auto-Save"
            }
            TrayTip(msg, toastTitle, iconFlag | 16)

        default:
            ; Classic small AutoHotkey tooltip in the bottom-right corner
            ToolTip(msg, A_ScreenWidth - 380, A_ScreenHeight - 90)
            SetTimer(() => ToolTip(), -Abs(BannerDurationMs))
    }
}

ShowSettingsGui() {
    global IniPath, ProjectRootFolder, BackupSubfolderName, SaveIntervalSeconds
    global MaxBackupsPerSong, ShowTooltip, TooltipType, BannerPosition, BannerDurationMs

    g := Gui("+AlwaysOnTop", "Reason Auto-Save Settings")
    g.SetFont("s9", "Segoe UI")

    ; Projects Folder
    g.Add("Text", "xm y12", "Reason Projects Folder:")
    edtFolder := g.Add("Edit", "xm y+4 w300 ReadOnly", ProjectRootFolder)
    btnBrowse := g.Add("Button", "x+6 yp-1 w70", "Browse...")
    btnBrowse.OnEvent("Click", (*) => (
        selected := DirSelect("*" edtFolder.Value, 3, "Select Reason Projects Folder"),
        selected != "" ? edtFolder.Value := selected : ""
    ))

    ; Backup Subfolder
    g.Add("Text", "xm y+12", "Backup Subfolder Name:")
    edtSubfolder := g.Add("Edit", "xm y+4 w376", BackupSubfolderName)

    ; Save Interval & Max Backups
    g.Add("Text", "xm y+12 w180", "Save Interval (seconds):")
    g.Add("Text", "x+16 yp w180", "Max Backups per Song:")
    edtInterval := g.Add("Edit", "xm y+4 w180 Number", SaveIntervalSeconds)
    edtMaxBackups := g.Add("Edit", "x+16 yp w180 Number", MaxBackupsPerSong)

    ; Notification Style
    g.Add("Text", "xm y+12 w180", "Notification Style:")
    g.Add("Text", "x+16 yp w180", "Banner Position (Gui only):")
    styles := ["Gui", "TrayTip", "ToolTip", "Disabled"]
    currentStyle := !ShowTooltip ? 4 : (TooltipType = "TrayTip" ? 2 : (TooltipType = "ToolTip" ? 3 : 1))
    ddlStyle := g.Add("DropDownList", "xm y+4 w180 Choose" currentStyle, styles)

    positions := ["BottomRight", "BottomLeft", "TopRight", "TopLeft", "TopCenter", "Center"]
    currentPos := 1
    for idx, pos in positions {
        if (pos = BannerPosition)
            currentPos := idx
    }
    ddlPos := g.Add("DropDownList", "x+16 yp w180 Choose" currentPos, positions)

    ; Banner Duration
    g.Add("Text", "xm y+12", "Notification Duration (ms):")
    edtDuration := g.Add("Edit", "xm y+4 w180 Number", BannerDurationMs)

    ; Save & Cancel Buttons
    btnSave := g.Add("Button", "xm y+18 w180 Default", "Save && Apply")
    btnCancel := g.Add("Button", "x+16 yp w180", "Cancel")

    btnSave.OnEvent("Click", (*) => SaveAndReload())
    btnCancel.OnEvent("Click", (*) => g.Destroy())

    SaveAndReload() {
        newInterval := Integer(edtInterval.Value)
        newMax := Integer(edtMaxBackups.Value)
        newDur := Integer(edtDuration.Value)

        if (newInterval < 10 || newMax < 1) {
            MsgBox("Save interval must be at least 10 seconds and max backups at least 1.", "Invalid Input", "Icon!")
            return
        }

        chosenStyle := ddlStyle.Text
        IniWrite(edtFolder.Value, IniPath, "Settings", "ProjectRootFolder")
        IniWrite(edtSubfolder.Value, IniPath, "Settings", "BackupSubfolderName")
        IniWrite(newInterval, IniPath, "Settings", "SaveIntervalSeconds")
        IniWrite(newMax, IniPath, "Settings", "MaxBackupsPerSong")
        IniWrite(chosenStyle = "Disabled" ? "0" : "1", IniPath, "Settings", "ShowTooltip")
        IniWrite(chosenStyle = "Disabled" ? "Gui" : chosenStyle, IniPath, "Settings", "TooltipType")
        IniWrite(ddlPos.Text, IniPath, "Settings", "BannerPosition")
        IniWrite(newDur, IniPath, "Settings", "BannerDurationMs")

        g.Destroy()
        Reload()
    }

    g.Show()
}
