// mirrorbay-panel: a strip of command buttons that sticks to the side of a scrcpy window.
// Usage: mirrorbay-panel <scrcpy-pid> <serial> <mirrorbay.sh path> <phone-screen-off 0|1>
// Quits by itself when the scrcpy process ends.
import AppKit

// English or Turkish, following the macOS language (override: MIRRORBAY_LANG=en|tr)
let turkish: Bool = {
    if let l = ProcessInfo.processInfo.environment["MIRRORBAY_LANG"] { return l == "tr" }
    return Locale.preferredLanguages.first?.hasPrefix("tr") ?? false
}()
func L(_ en: String, _ tr: String) -> String { turkish ? tr : en }

let args = CommandLine.arguments
if args.count < 5 || pid_t(args[1]) == nil {
    FileHandle.standardError.write("usage: mirrorbay-panel <pid> <serial> <script> <0|1>\n".data(using: .utf8)!)
    exit(2)
}
let scrcpyPid: pid_t = pid_t(args[1])!
let serial = args[2]
let script = args[3]
var screenOff = args[4] == "1"

func run(_ action: String) {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/bin/bash")
    p.arguments = [script, "--action", serial, action]
    p.standardOutput = FileHandle.nullDevice
    try? p.run()
}

// Button that reports mouse enter/exit even though this app is never active
// (macOS only shows normal tooltips for the frontmost app, so we draw our own)
final class HoverButton: NSButton {
    var tip = ""
    var onHover: ((HoverButton, Bool) -> Void)?
    private var area: NSTrackingArea?
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let a = area { removeTrackingArea(a) }
        let a = NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                               owner: self, userInfo: nil)
        addTrackingArea(a); area = a
    }
    override func mouseEntered(with event: NSEvent) { onHover?(self, true) }
    override func mouseExited(with event: NSEvent) { onHover?(self, false) }
}

final class Panel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

final class Controller: NSObject {
    let panel: Panel
    let stack = NSStackView()
    var screenBtn: HoverButton!
    var recBtn: HoverButton!
    let tipPanel = Panel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    let tipLabel = NSTextField(labelWithString: "")
    var tipShownFor: HoverButton?
    var panelOnRight = true
    var recording = false
    let w: CGFloat = 38

    override init() {
        panel = Panel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        super.init()
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .ignoresCycle]

        let fx = NSVisualEffectView()
        fx.material = .hudWindow
        fx.state = .active
        fx.blendingMode = .behindWindow
        fx.wantsLayer = true
        fx.layer?.cornerRadius = 10
        fx.layer?.masksToBounds = true

        stack.orientation = .vertical
        stack.spacing = 2
        stack.edgeInsets = NSEdgeInsets(top: 6, left: 3, bottom: 6, right: 3)

        screenBtn = add("", "", #selector(toggleScreen))
        updateScreenBtn()
        add("lock.fill", L("Lock device", "Cihazı kilitle"), #selector(act(_:)), "lock")
        sep()
        add("camera.fill", L("Screenshot (Desktop + clipboard)", "Ekran görüntüsü (Masaüstü + pano)"), #selector(act(_:)), "screenshot")
        recBtn = add("record.circle", L("Start screen recording", "Ekran kaydını başlat"), #selector(toggleRec))
        sep()
        add("house.fill", L("Home", "Ana ekran"), #selector(act(_:)), "home")
        add("chevron.backward", L("Back", "Geri"), #selector(act(_:)), "back")
        add("square.on.square", L("Recent apps", "Son uygulamalar"), #selector(act(_:)), "recents")
        add("bell.fill", L("Notifications", "Bildirimler"), #selector(act(_:)), "notifications")
        sep()
        add("speaker.wave.3.fill", L("Volume up", "Sesi aç"), #selector(act(_:)), "volup")
        add("speaker.wave.1.fill", L("Volume down", "Sesi kıs"), #selector(act(_:)), "voldown")
        sep()
        add("ellipsis.circle", L("More commands…", "Diğer komutlar…"), #selector(act(_:)), "menu")

        fx.addSubview(stack)
        stack.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: fx.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: fx.trailingAnchor),
            stack.topAnchor.constraint(equalTo: fx.topAnchor),
            stack.bottomAnchor.constraint(equalTo: fx.bottomAnchor),
        ])
        panel.contentView = fx
        let h = stack.fittingSize.height
        panel.setContentSize(NSSize(width: w, height: h))

        setupTip()
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.lastSpaceChange = ProcessInfo.processInfo.systemUptime
        }
        // 60 Hz: while the mirror window is being dragged (mouse down, or it moved a moment ago) the panel
        // follows it every frame so it stays stuck to the side; otherwise a full check every 0.15 s is enough.
        let t = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] _ in self?.step() }
        RunLoop.main.add(t, forMode: .common)
        tick()
    }

    func setupTip() {
        tipPanel.isOpaque = false
        tipPanel.backgroundColor = .clear
        tipPanel.hasShadow = true
        tipPanel.ignoresMouseEvents = true
        tipPanel.level = .popUpMenu
        tipPanel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .ignoresCycle]
        let fx = NSVisualEffectView()
        fx.material = .toolTip
        fx.state = .active
        fx.wantsLayer = true
        fx.layer?.cornerRadius = 6
        fx.layer?.masksToBounds = true
        tipLabel.font = .systemFont(ofSize: 12)
        tipLabel.textColor = .labelColor
        tipLabel.translatesAutoresizingMaskIntoConstraints = false
        fx.addSubview(tipLabel)
        NSLayoutConstraint.activate([
            tipLabel.leadingAnchor.constraint(equalTo: fx.leadingAnchor, constant: 8),
            tipLabel.trailingAnchor.constraint(equalTo: fx.trailingAnchor, constant: -8),
            tipLabel.topAnchor.constraint(equalTo: fx.topAnchor, constant: 4),
            tipLabel.bottomAnchor.constraint(equalTo: fx.bottomAnchor, constant: -4),
        ])
        tipPanel.contentView = fx
    }

    func hover(_ b: HoverButton, _ inside: Bool) {
        guard inside, !b.tip.isEmpty else {
            if tipShownFor === b || !inside { tipPanel.orderOut(nil); tipShownFor = nil }
            return
        }
        showTip(for: b)
    }

    func showTip(for b: HoverButton) {
        tipLabel.stringValue = b.tip
        let size = tipPanel.contentView!.fittingSize
        tipPanel.setContentSize(size)
        // Button frame in screen coordinates; tip goes on the side away from the mirror window
        let r = panel.convertToScreen(b.convert(b.bounds, to: nil))
        let x = panelOnRight ? panel.frame.maxX + 6 : panel.frame.minX - size.width - 6
        tipPanel.setFrameOrigin(NSPoint(x: x.rounded(), y: (r.midY - size.height / 2).rounded()))
        tipPanel.orderFrontRegardless()
        tipShownFor = b
    }

    @discardableResult
    func add(_ symbol: String, _ tip: String, _ sel: Selector, _ id: String = "") -> HoverButton {
        let b = HoverButton()
        b.bezelStyle = .regularSquare
        b.isBordered = false
        b.imagePosition = .imageOnly
        b.image = NSImage(systemSymbolName: symbol, accessibilityDescription: tip)?
            .withSymbolConfiguration(.init(pointSize: 14, weight: .regular))
        b.contentTintColor = .labelColor
        b.tip = tip
        b.setAccessibilityLabel(tip)
        b.onHover = { [weak self] btn, inside in self?.hover(btn, inside) }
        b.identifier = NSUserInterfaceItemIdentifier(id)
        b.target = self
        b.action = sel
        b.translatesAutoresizingMaskIntoConstraints = false
        b.widthAnchor.constraint(equalToConstant: 32).isActive = true
        b.heightAnchor.constraint(equalToConstant: 28).isActive = true
        stack.addArrangedSubview(b)
        return b
    }

    func sep() {
        let v = NSBox()
        v.boxType = .separator
        v.translatesAutoresizingMaskIntoConstraints = false
        v.widthAnchor.constraint(equalToConstant: 24).isActive = true
        stack.addArrangedSubview(v)
    }

    func updateScreenBtn() {
        let sym = screenOff ? "iphone.slash" : "iphone"
        screenBtn.image = NSImage(systemSymbolName: sym, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 15, weight: .regular))
        screenBtn.tip = screenOff
            ? L("Phone screen is off (mirroring continues). Click to turn it on",
                "Telefon ekranı kapalı (yansıtma sürüyor). Tıkla: telefon ekranını aç")
            : L("Phone screen is on. Click to turn it off and keep mirroring",
                "Telefon ekranı açık. Tıkla: kapat, yansıtma sürsün")
        screenBtn.contentTintColor = screenOff ? .systemTeal : .labelColor
    }

    @objc func act(_ b: NSButton) { run(b.identifier?.rawValue ?? "") }

    @objc func toggleScreen() {
        // The mirror restarts; this panel quits and a new one opens
        screenBtn.isEnabled = false
        run(screenOff ? "screen-on" : "screen-off")
    }

    @objc func toggleRec() {
        recording.toggle()
        recBtn.image = NSImage(systemSymbolName: recording ? "stop.circle.fill" : "record.circle",
                               accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 14, weight: .regular))
        recBtn.contentTintColor = recording ? .systemRed : .labelColor
        recBtn.tip = recording ? L("Stop and save screen recording", "Ekran kaydını durdur ve kaydet")
                                   : L("Start screen recording", "Ekran kaydını başlat")
        if tipShownFor === recBtn { showTip(for: recBtn) }
        run("record")
    }

    func scrcpyWindow() -> (id: CGWindowID, frame: CGRect)? {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
                as? [[String: Any]] else { return nil }
        for w in list where (w[kCGWindowOwnerPID as String] as? pid_t) == scrcpyPid
                         && (w[kCGWindowLayer as String] as? Int) == 0 {
            if let d = w[kCGWindowBounds as String] as? NSDictionary,
               let r = CGRect(dictionaryRepresentation: d),
               let id = w[kCGWindowNumber as String] as? CGWindowID, r.width > 50 {
                return (id, r)
            }
        }
        return nil
    }

    var windowID: CGWindowID?
    var lastFrame = CGRect.null
    var lastMove: TimeInterval = 0
    var steps = 0

    func step() {
        steps += 1
        if steps % 9 == 0 { tick(); return }
        let fast = NSEvent.pressedMouseButtons != 0 || ProcessInfo.processInfo.systemUptime - lastMove < 0.5
        if fast, let wid = windowID, let r = frame(of: wid) { place(r) }
    }

    // Frame of one window by id: much cheaper than listing every window, so it can run every frame
    func frame(of wid: CGWindowID) -> CGRect? {
        guard let list = CGWindowListCopyWindowInfo(.optionIncludingWindow, wid) as? [[String: Any]],
              let d = list.first?[kCGWindowBounds as String] as? NSDictionary else { return nil }
        return CGRect(dictionaryRepresentation: d)
    }

    // Minimize goes into MirrorBay instead of the Dock: the mirror runs as a background app, so a
    // minimized window would get a Dock tile of its own. When the window leaves the screen while
    // it still exists, the Space did not change and the app is not hidden, it was minimized:
    // restore it without activating (LaunchServices "reopen", SDL deminiaturizes) and hide the app.
    // Clicking MirrorBay in the Dock shows it again.
    let scrcpyApp = NSRunningApplication(processIdentifier: scrcpyPid)
    var lastSpaceChange: TimeInterval = 0
    var busyUntil: TimeInterval = 0

    func windowExists(_ wid: CGWindowID) -> Bool {
        let l = CGWindowListCopyWindowInfo(.optionIncludingWindow, wid) as? [[String: Any]] ?? []
        return !l.isEmpty
    }

    func minimizedIntoMirrorBay(_ wid: CGWindowID) {
        let now = ProcessInfo.processInfo.systemUptime
        guard let app = scrcpyApp, let url = app.bundleURL, !app.isHidden, !app.isTerminated,
              now > busyUntil, now - lastSpaceChange > 1.5, windowExists(wid) else { return }
        busyUntil = now + 2
        let cfg = NSWorkspace.OpenConfiguration()
        cfg.activates = false
        NSWorkspace.shared.openApplication(at: url, configuration: cfg) { _, _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { app.hide() }
        }
    }

    func tick() {
        if kill(scrcpyPid, 0) != 0 { NSApp.terminate(nil) }
        guard let (wid, r) = scrcpyWindow() else {
            if let old = windowID { minimizedIntoMirrorBay(old) }
            windowID = nil; panel.orderOut(nil); tipPanel.orderOut(nil); return
        }
        windowID = wid
        place(r)
        // Float while the mirror (or this panel) is frontmost; otherwise sit right above the mirror window only
        let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
        if front == scrcpyPid || front == getpid() {
            if panel.level != .floating { panel.level = .floating }
            if !panel.isVisible { panel.orderFrontRegardless() }
        } else {
            if panel.level != .normal { panel.level = .normal }
            panel.order(.above, relativeTo: Int(wid))
        }
    }

    // Put the panel next to the mirror window frame r (CG coordinates)
    func place(_ r: CGRect) {
        if r != lastFrame { lastFrame = r; lastMove = ProcessInfo.processInfo.systemUptime }
        // CG coordinates start top-left; AppKit bottom-left (relative to the main screen height)
        let mainH = NSScreen.screens.first?.frame.height ?? 0
        let size = panel.frame.size
        let top = mainH - r.minY
        var x = r.maxX + 6
        let scr = NSScreen.screens.first { $0.frame.contains(NSPoint(x: r.midX, y: mainH - r.midY)) } ?? NSScreen.main
        panelOnRight = true
        if let s = scr, x + size.width > s.visibleFrame.maxX { x = r.minX - size.width - 6; panelOnRight = false }
        // Start just below the title bar
        let y = top - 32 - size.height
        let origin = NSPoint(x: x.rounded(), y: y.rounded())
        if panel.frame.origin != origin {
            panel.setFrameOrigin(origin)
            if let b = tipShownFor { showTip(for: b) }
        }
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let controller = Controller()
app.run()
