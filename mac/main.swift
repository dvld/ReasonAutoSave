import Cocoa
import UserNotifications

// MARK: - Configuration Model (Mirrors all 8 Windows settings.ini keys)
struct AppSettings: Codable {
    var ProjectRootFolder: String
    var BackupSubfolderName: String
    var SaveIntervalSeconds: Int
    var MaxBackupsPerSong: Int
    var ShowTooltip: Bool
    var TooltipType: String       // "Gui", "TrayTip", "Disabled"
    var BannerPosition: String    // "BottomRight", "BottomLeft", "TopRight", "TopLeft", "TopCenter", "Center"
    var BannerDurationMs: Int

    static func defaultSettings() -> AppSettings {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        return AppSettings(
            ProjectRootFolder: "\(home)/Music/Reason Studios/Projects",
            BackupSubfolderName: "_Reason_AutoBackups",
            SaveIntervalSeconds: 180,
            MaxBackupsPerSong: 20,
            ShowTooltip: true,
            TooltipType: "Gui",
            BannerPosition: "BottomRight",
            BannerDurationMs: 3000
        )
    }
}

class ConfigManager {
    static let shared = ConfigManager()
    let configURL: URL
    var settings: AppSettings

    init() {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = appSupport.appendingPathComponent("ReasonAutoSave", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        configURL = dir.appendingPathComponent("settings.json")

        if let data = try? Data(contentsOf: configURL),
           let loaded = try? JSONDecoder().decode(AppSettings.self, from: data) {
            settings = loaded
        } else {
            settings = AppSettings.defaultSettings()
            save()
        }
    }

    func save() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(settings) {
            try? data.write(to: configURL)
        }
    }
}

// MARK: - Floating Color-Coded Banner Window
class BannerController {
    static var currentWindow: NSWindow?

    static func show(message: String, color: NSColor) {
        let cfg = ConfigManager.shared.settings
        guard cfg.ShowTooltip, cfg.TooltipType != "Disabled" else { return }

        if cfg.TooltipType == "TrayTip" {
            let content = UNMutableNotificationContent()
            content.title = "Reason Auto-Save"
            content.body = message
            let req = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
            UNUserNotificationCenter.current().add(req)
            return
        }

        DispatchQueue.main.async {
            currentWindow?.close()
            guard let screen = NSScreen.main else { return }
            let width: CGFloat = 320
            let height: CGFloat = 46
            let pad: CGFloat = 24
            let frame = screen.visibleFrame

            var x = frame.maxX - width - pad
            var y = frame.minY + pad

            switch cfg.BannerPosition {
            case "BottomLeft":
                x = frame.minX + pad; y = frame.minY + pad
            case "TopRight":
                x = frame.maxX - width - pad; y = frame.maxY - height - pad
            case "TopLeft":
                x = frame.minX + pad; y = frame.maxY - height - pad
            case "TopCenter":
                x = frame.midX - (width / 2); y = frame.maxY - height - pad
            case "Center":
                x = frame.midX - (width / 2); y = frame.midY - (height / 2)
            default: // BottomRight
                break
            }

            let win = NSWindow(
                contentRect: NSRect(x: x, y: y, width: width, height: height),
                styleMask: [.borderless],
                backing: .buffered,
                defer: false
            )
            win.level = .floating
            win.isOpaque = false
            win.backgroundColor = .clear
            win.ignoresMouseEvents = true

            let box = NSView(frame: NSRect(x: 0, y: 0, width: width, height: height))
            box.wantsLayer = true
            box.layer?.backgroundColor = color.withAlphaComponent(0.92).cgColor
            box.layer?.cornerRadius = 10

            let label = NSTextField(labelWithString: message)
            label.font = NSFont.systemFont(ofSize: 13, weight: .semibold)
            label.textColor = .white
            label.alignment = .center
            label.frame = NSRect(x: 12, y: 13, width: width - 24, height: 20)
            box.addSubview(label)

            win.contentView = box
            win.orderFrontRegardless()
            currentWindow = win

            let delay = Double(cfg.BannerDurationMs) / 1000.0
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                if currentWindow == win {
                    win.close()
                    currentWindow = nil
                }
            }
        }
    }
}

// MARK: - Settings GUI Window
class SettingsWindowController: NSWindowController {
    let folderField = NSTextField()
    let subfolderField = NSTextField()
    let intervalField = NSTextField()
    let maxBackupsField = NSTextField()
    let stylePopup = NSPopUpButton()
    let posPopup = NSPopUpButton()
    let durationField = NSTextField()

    convenience init() {
        let win = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 460, height: 350),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        win.title = "Reason Auto-Save Settings"
        win.center()
        self.init(window: win)
        setupUI()
    }

    func setupUI() {
        guard let content = window?.contentView else { return }
        let cfg = ConfigManager.shared.settings

        func addLabel(_ text: String, y: CGFloat) {
            let lbl = NSTextField(labelWithString: text)
            lbl.frame = NSRect(x: 20, y: y, width: 180, height: 20)
            content.addSubview(lbl)
        }

        addLabel("Reason Projects Folder:", y: 300)
        folderField.stringValue = cfg.ProjectRootFolder
        folderField.frame = NSRect(x: 200, y: 298, width: 165, height: 24)
        content.addSubview(folderField)

        let browseBtn = NSButton(title: "Browse...", target: self, action: #selector(browseFolder))
        browseBtn.frame = NSRect(x: 370, y: 295, width: 75, height: 28)
        content.addSubview(browseBtn)

        addLabel("Backup Subfolder Name:", y: 260)
        subfolderField.stringValue = cfg.BackupSubfolderName
        subfolderField.frame = NSRect(x: 200, y: 258, width: 240, height: 24)
        content.addSubview(subfolderField)

        addLabel("Save Interval (seconds):", y: 220)
        intervalField.stringValue = "\(cfg.SaveIntervalSeconds)"
        intervalField.frame = NSRect(x: 200, y: 218, width: 240, height: 24)
        content.addSubview(intervalField)

        addLabel("Max Backups per Song:", y: 180)
        maxBackupsField.stringValue = "\(cfg.MaxBackupsPerSong)"
        maxBackupsField.frame = NSRect(x: 200, y: 178, width: 240, height: 24)
        content.addSubview(maxBackupsField)

        addLabel("Notification Style:", y: 140)
        stylePopup.addItems(withTitles: ["Gui", "TrayTip", "Disabled"])
        stylePopup.selectItem(withTitle: cfg.ShowTooltip ? cfg.TooltipType : "Disabled")
        stylePopup.frame = NSRect(x: 200, y: 137, width: 240, height: 26)
        content.addSubview(stylePopup)

        addLabel("Banner Position:", y: 100)
        posPopup.addItems(withTitles: ["BottomRight", "BottomLeft", "TopRight", "TopLeft", "TopCenter", "Center"])
        posPopup.selectItem(withTitle: cfg.BannerPosition)
        posPopup.frame = NSRect(x: 200, y: 97, width: 240, height: 26)
        content.addSubview(posPopup)

        addLabel("Banner Duration (ms):", y: 60)
        durationField.stringValue = "\(cfg.BannerDurationMs)"
        durationField.frame = NSRect(x: 200, y: 58, width: 240, height: 24)
        content.addSubview(durationField)

        let saveBtn = NSButton(title: "Save & Apply", target: self, action: #selector(saveAndApply))
        saveBtn.bezelStyle = .rounded
        saveBtn.keyEquivalent = "\r"
        saveBtn.frame = NSRect(x: 320, y: 15, width: 120, height: 32)
        content.addSubview(saveBtn)
    }

    @objc func browseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url {
            folderField.stringValue = url.path
        }
    }

    @objc func saveAndApply() {
        guard let interval = Int(intervalField.stringValue), interval >= 10,
              let maxB = Int(maxBackupsField.stringValue), maxB >= 1,
              let dur = Int(durationField.stringValue), dur >= 500 else {
            let alert = NSAlert()
            alert.messageText = "Invalid Settings"
            alert.informativeText = "Interval must be >= 10s, Max Backups >= 1, and Duration >= 500ms."
            alert.runModal()
            return
        }

        let style = stylePopup.titleOfSelectedItem ?? "Gui"
        ConfigManager.shared.settings = AppSettings(
            ProjectRootFolder: folderField.stringValue,
            BackupSubfolderName: subfolderField.stringValue,
            SaveIntervalSeconds: interval,
            MaxBackupsPerSong: maxB,
            ShowTooltip: style != "Disabled",
            TooltipType: style == "Disabled" ? "Gui" : style,
            BannerPosition: posPopup.titleOfSelectedItem ?? "BottomRight",
            BannerDurationMs: dur
        )
        ConfigManager.shared.save()
        NotificationCenter.default.post(name: NSNotification.Name("ReloadAutoSaveTimer"), object: nil)
        BannerController.show(message: "Settings Saved & Applied", color: .systemBlue)
        window?.close()
    }
}

// MARK: - Main Application Delegate
class AppDelegate: NSObject, NSApplicationDelegate {
    var statusItem: NSStatusItem!
    var timer: Timer?
    var isPaused = false
    var isRecording = false
    var settingsWindow: SettingsWindowController?
    var pauseMenuItem: NSMenuItem!
    func applicationDidFinishLaunching(_ notification: Notification) {
        checkAccessibilityPermissions()
        setupMenuBar()
        setupGlobalHotkeys()
        startTimer()
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(startTimer),
            name: NSNotification.Name("ReloadAutoSaveTimer"),
            object: nil
        )
    }
    func checkAccessibilityPermissions() {
        let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(opts)
    }
    func setupMenuBar() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.title = "💾"
        let menu = NSMenu()
        pauseMenuItem = NSMenuItem(title: "Pause Auto-Save (⌃⌥P)", action: #selector(togglePause), keyEquivalent: "")
        menu.addItem(pauseMenuItem)
        menu.addItem(NSMenuItem.separator())
        menu.addItem(NSMenuItem(title: "Settings...", action: #selector(openSettings), keyEquivalent: ","))
        menu.addItem(NSMenuItem(title: "Open Settings File (settings.json)", action: #selector(openConfigFile), keyEquivalent: ""))
        menu.addItem(NSMenuItem(title: "Open Projects Folder", action: #selector(openProjectsFolder), keyEquivalent: ""))
        menu.addItem(NSMenuItem.separator())
        menu.addItem(NSMenuItem(title: "Save & Backup Now", action: #selector(runAutoSaveNow), keyEquivalent: "s"))
        menu.addItem(NSMenuItem.separator())
        menu.addItem(NSMenuItem(title: "Quit Reason Auto-Save", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        statusItem.menu = menu
    }
    func setupGlobalHotkeys() {
        // Global monitor for Control + Option + P (pause toggle) and NumPad * / Ctrl+Enter (recording)
        NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self = self else { return }
            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            // Control + Option + P (keyCode 35)
            if flags == [.control, .option] && event.keyCode == 35 {
                self.togglePause()
            }
            // Reason Record shortcut: Command + Return (keyCode 36) or Numpad * (keyCode 67)
            if self.isReasonFrontmost() {
                if (flags == [.command] && event.keyCode == 36) || event.keyCode == 67 {
                self.isRecording.toggle()
                let msg = self.isRecording ? "Recording: Auto-Save Paused" : "Recording Stopped: Auto-Save Resumed"
                BannerController.show(message: msg, color: self.isRecording ? .systemOrange : .systemGreen)
                } else if event.keyCode == 49 && self.isRecording { // Spacebar stops recording
                self.isRecording = false
                BannerController.show(message: "Auto-Save Resumed", color: .systemGreen)
                }
            }
        }
    }
    @objc func togglePause() {
        isPaused.toggle()
        pauseMenuItem.title = isPaused ? "Resume Auto-Save (⌃⌥P)" : "Pause Auto-Save (⌃⌥P)"
        statusItem.button?.title = isPaused ? "⏸️" : "💾"
        BannerController.show(
            message: isPaused ? "Auto-Save Paused" : "Auto-Save Resumed",
            color: isPaused ? .systemOrange : .systemGreen
        )
    }
    @objc func openSettings() {
        NSApp.activate(ignoringOtherApps: true)
        if settingsWindow == nil {
            settingsWindow = SettingsWindowController()
        }
        settingsWindow?.showWindow(nil)
    }
    @objc func openConfigFile() {
        NSWorkspace.shared.open(ConfigManager.shared.configURL)
    }
        @objc func openProjectsFolder() {
        let url = URL(fileURLWithPath: ConfigManager.shared.settings.ProjectRootFolder)
        NSWorkspace.shared.open(url)
    }
    @objc func startTimer() {
        timer?.invalidate()
        let interval = TimeInterval(ConfigManager.shared.settings.SaveIntervalSeconds)
        timer = Timer.scheduledTimer(timeInterval: interval, target: self, selector: #selector(runAutoSaveNow), userInfo: nil, repeats: true)
    }
    func isReasonFrontmost() -> Bool {
        guard let front = NSWorkspace.shared.frontmostApplication else { return false }
        return front.bundleIdentifier?.contains("reasonstudios") == true || front.localizedName?.contains("Reason") == true
    }
    @objc func runAutoSaveNow() {
        guard !isPaused, !isRecording, isReasonFrontmost() else { return }
        // Send Command + S to Reason
        let src = CGEventSource(stateID: .hidSystemState)
        let keyDown = CGEvent(keyboardEventSource: src, virtualKey: 0x01, keyDown: true) // 'S'
        keyDown?.flags = .maskCommand
        let keyUp = CGEvent(keyboardEventSource: src, virtualKey: 0x01, keyDown: false)
        keyUp?.flags = .maskCommand
        keyDown?.post(tap: .cghidEventTap)
        keyUp?.post(tap: .cghidEventTap)
        // Wait 1.5s for Reason to finish saving, then clone the most recently modified .reason file
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            self.backupMostRecentProject()
        }
    }
    func backupMostRecentProject() {
        let cfg = ConfigManager.shared.settings
        let fm = FileManager.default
        let rootURL = URL(fileURLWithPath: cfg.ProjectRootFolder)
        guard let enumerator = fm.enumerator(at: rootURL, includingPropertiesForKeys: [.contentModificationDateKey], options: [.skipsHiddenFiles]) else { return }
        var latestFile: URL?
        var latestDate = Date.distantPast
        for case let fileURL as URL in enumerator {
            if fileURL.path.contains(cfg.BackupSubfolderName) { continue }
            if fileURL.pathExtension.lowercased() == "reason" {
                if let vals = try? fileURL.resourceValues(forKeys: [.contentModificationDateKey]),
                let modDate = vals.contentModificationDate, modDate > latestDate {
                    latestDate = modDate
                    latestFile = fileURL
                }
            }
        }
        guard let songURL = latestFile else { return }
        let songDir = songURL.deletingLastPathComponent()
        let backupDir = songDir.appendingPathComponent(cfg.BackupSubfolderName, isDirectory: true)
        try? fm.createDirectory(at: backupDir, withIntermediateDirectories: true)
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd_HH-mm-ss"
        let baseName = songURL.deletingPathExtension().lastPathComponent
        let backupName = "(baseName)_(formatter.string(from: Date())).reason"
        let destURL = backupDir.appendingPathComponent(backupName)
        do {
            try fm.copyItem(at: songURL, to: destURL)
            pruneOldBackups(in: backupDir, baseName: baseName, maxKeep: cfg.MaxBackupsPerSong)
            BannerController.show(message: "Saved & Backed Up: (baseName)", color: .systemGreen)
        } catch {
            BannerController.show(message: "Backup Failed: (error.localizedDescription)", color: .systemRed)
        }
    }
    func pruneOldBackups(in dir: URL, baseName: String, maxKeep: Int) {
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.creationDateKey], options: [.skipsHiddenFiles]) else { return }
        let matching = files.filter { $0.lastPathComponent.hasPrefix(baseName + "_") && $0.pathExtension == "reason" }
        .sorted {
            let d1 = (try? $0.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? Date.distantPast
            let d2 = (try? $1.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? Date.distantPast
            return d1 > d2
        }
        if matching.count > maxKeep {
            for oldFile in matching.dropFirst(maxKeep) {
                try? fm.removeItem(at: oldFile)
            }
        }
    }
}
let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()