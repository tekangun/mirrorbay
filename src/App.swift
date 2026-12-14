// MirrorBay: the app in the Dock. Device windows (scrcpy) run as background apps without Dock
// icons of their own; right-click MirrorBay in the Dock to pick devices, bring a window to the
// front or open a device's commands. Clicking the icon brings the mirror window forward (several:
// shows the same menu), or with nothing mirrored runs the usual flow (mirror / pick devices).
// The work is done by mirrorbay.sh in Contents/Resources.
import AppKit

let turkish: Bool = {
    if let l = ProcessInfo.processInfo.environment["MIRRORBAY_LANG"] { return l == "tr" }
    return Locale.preferredLanguages.first?.hasPrefix("tr") ?? false
}()
func L(_ en: String, _ tr: String) -> String { turkish ? tr : en }

let script = Bundle.main.path(forResource: "mirrorbay", ofType: "sh")!

struct Device {
    let serial, label, name, hw: String
    let pid: pid_t?   // scrcpy process while mirrored
    var isUSB: Bool { !(serial.contains(":") || serial.contains("_adb-tls-connect")) }
}

/// Runs mirrorbay.sh with arguments in the background; `done` gets its output on the main thread.
func run(_ args: [String], done: ((String) -> Void)? = nil) {
    DispatchQueue.global().async {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/bash")
        p.arguments = [script] + args
        let out = Pipe()
        p.standardOutput = out
        p.standardError = FileHandle.nullDevice
        guard (try? p.run()) != nil else { return }
        let data = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        let text = String(decoding: data, as: UTF8.self)
        if let done = done { DispatchQueue.main.async { done(text) } }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    var devices: [Device] = []
    var refreshing = false
    var flowRunning = false

    // The usual flow (mirror one device / ask which ones); never two of its dialogs at once
    func startFlow() {
        guard !flowRunning else { return }
        flowRunning = true
        run([]) { [weak self] _ in self?.flowRunning = false; self?.refresh() }
    }

    func applicationDidFinishLaunching(_ n: Notification) {
        buildMainMenu()
        refresh()
        // Look for wireless devices once, then keep the list fresh for the Dock menu
        run(["--scan"]) { [weak self] _ in self?.refresh() }
        Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in self?.refresh() }
        // Same as before: opening the app mirrors (one device) or asks which devices,
        // unless devices are already mirrored (e.g. MirrorBay was restarted)
        run(["--list"]) { [unowned self] text in
            let mirrored = text.split(separator: "\n").contains { $0.split(separator: "\t").count > 4 }
            if !mirrored { self.startFlow() }
        }
    }

    // Click on the Dock icon while running
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        let mirrored = devices.compactMap { $0.pid }
        if mirrored.count == 1 {
            bringToFront(mirrored[0])
        } else if mirrored.count > 1, let menu = applicationDockMenu(sender) {
            // macOS lets us hand the focus to one app only, so let the user pick the window
            menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
        } else {
            startFlow()
        }
        return false
    }

    // Device windows belong to other (background) processes. macOS only lets the active app pass
    // the focus on, so become active first, then hand it over.
    func bringToFront(_ pid: pid_t) {
        guard let target = NSRunningApplication(processIdentifier: pid) else { return }
        NSApp.activate(ignoringOtherApps: true)
        var tries = 0
        func handOver() {
            if !NSApp.isActive && tries < 10 {
                tries += 1
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { handOver() }
                return
            }
            if #available(macOS 14, *) {
                NSApp.yieldActivation(to: target)
                if target.activate(from: .current, options: [.activateAllWindows]) { return }
            }
            target.activate(options: [.activateAllWindows, .activateIgnoringOtherApps])
        }
        handOver()
    }

    // Closing MirrorBay closes the device windows it runs
    func applicationWillTerminate(_ n: Notification) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/bash")
        p.arguments = [script, "--stop-all"]
        try? p.run()
        p.waitUntilExit()
    }

    func refresh() {
        guard !refreshing else { return }
        refreshing = true
        run(["--list"]) { [weak self] text in
            guard let self = self else { return }
            self.refreshing = false
            self.devices = text.split(separator: "\n").compactMap { line in
                let f = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
                guard f.count >= 4 else { return nil }
                return Device(serial: f[0], label: f[1], name: f[2], hw: f[3],
                              pid: f.count > 4 ? pid_t(f[4]) : nil)
            }
        }
    }

    func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
        refresh()   // for next time; this menu uses the list from a few seconds ago
        let m = NSMenu()
        if devices.isEmpty {
            let i = NSMenuItem(title: L("No device connected", "Bağlı cihaz yok"), action: nil, keyEquivalent: "")
            i.isEnabled = false
            m.addItem(i)
        } else {
            let h = NSMenuItem(title: L("Devices", "Cihazlar"), action: nil, keyEquivalent: "")
            h.isEnabled = false
            m.addItem(h)
            for d in devices {
                let i = NSMenuItem(title: d.label, action: #selector(deviceClicked(_:)), keyEquivalent: "")
                i.target = self
                i.representedObject = d.serial
                i.state = d.pid != nil ? .on : .off
                i.image = NSImage(systemSymbolName: d.isUSB ? "cable.connector" : "wifi", accessibilityDescription: nil)
                m.addItem(i)
            }
            if devices.contains(where: { $0.pid == nil }) {
                m.addItem(item(L("Mirror All", "Hepsini Yansıt"), #selector(mirrorAll)))
            }
            m.addItem(.separator())
            let cmds = NSMenuItem(title: L("Device Commands", "Cihaz Komutları"), action: nil, keyEquivalent: "")
            let sub = NSMenu()
            for d in devices {
                let i = NSMenuItem(title: d.name, action: #selector(commandsClicked(_:)), keyEquivalent: "")
                i.target = self
                i.representedObject = d.serial
                sub.addItem(i)
            }
            cmds.submenu = sub
            m.addItem(cmds)
            let usb = devices.filter { $0.isUSB }
            if !usb.isEmpty {
                let w = NSMenuItem(title: L("Switch to Wireless", "Kablosuza Geçir"), action: nil, keyEquivalent: "")
                let ws = NSMenu()
                for d in usb {
                    let i = NSMenuItem(title: d.name, action: #selector(wifiClicked(_:)), keyEquivalent: "")
                    i.target = self
                    i.representedObject = d.serial
                    ws.addItem(i)
                }
                w.submenu = ws
                m.addItem(w)
            }
        }
        m.addItem(item(L("Pair a New Device Wirelessly…", "Yeni Cihazı Kablosuz Eşleştir…"), #selector(pair)))
        m.addItem(item(L("Refresh Device List", "Cihaz Listesini Yenile"), #selector(rescan)))
        return m
    }

    func item(_ title: String, _ sel: Selector) -> NSMenuItem {
        let i = NSMenuItem(title: title, action: sel, keyEquivalent: "")
        i.target = self
        return i
    }

    // Not mirrored: start it. Mirrored: bring its window to the front (it has no Dock icon to click).
    @objc func deviceClicked(_ i: NSMenuItem) {
        guard let s = i.representedObject as? String, let d = devices.first(where: { $0.serial == s }) else { return }
        if let pid = d.pid {
            bringToFront(pid)
        } else {
            run(["--mirror", s]) { [weak self] _ in self?.refresh() }
        }
    }
    @objc func mirrorAll() { run(["--all"]) { [weak self] _ in self?.refresh() } }
    @objc func commandsClicked(_ i: NSMenuItem) {
        if let s = i.representedObject as? String { run(["--commands", s]) }
    }
    @objc func wifiClicked(_ i: NSMenuItem) {
        if let s = i.representedObject as? String { run(["--to-wifi", s]) { [weak self] _ in self?.refresh() } }
    }
    @objc func pair() { run(["--pair"]) { [weak self] _ in self?.refresh() } }
    @objc func rescan() { run(["--scan"]) { [weak self] _ in self?.refresh() } }

    func buildMainMenu() {
        let main = NSMenu()
        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(NSMenuItem(title: L("Quit MirrorBay", "MirrorBay'den Çık"),
                                   action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        appItem.submenu = appMenu
        main.addItem(appItem)
        NSApp.mainMenu = main
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.regular)
let delegate = AppDelegate()
app.delegate = delegate
app.run()
