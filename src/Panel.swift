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

// Button with a hover label. macOS only shows normal tooltips for the frontmost app and this app
// is never active, so the panel draws its own, following the mouse position (see updateTip).
final class HoverButton: NSButton {
    var tip = ""
}

final class Panel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}


// Drop target laid over the mirror window while a file is being dragged towards it. scrcpy would
// handle the drop itself, but silently: this shows where to drop, what will happen, and then the
// script reports the result with notifications.
func isAPK(_ u: URL) -> Bool { u.pathExtension.lowercased() == "apk" }

final class DropView: NSView {
    var onDrop: (([URL]) -> Void)?
    let label = NSTextField(labelWithString: "")
    let icon = NSImageView()
    var hot = false { didSet { needsDisplay = true } }

    override init(frame: NSRect) {
        super.init(frame: frame)
        registerForDraggedTypes([.fileURL])
        label.font = .systemFont(ofSize: 15, weight: .semibold)
        label.textColor = .white
        label.alignment = .center
        label.maximumNumberOfLines = 3
        label.lineBreakMode = .byWordWrapping
        icon.contentTintColor = .white
        icon.symbolConfiguration = .init(pointSize: 44, weight: .regular)
        let st = NSStackView(views: [icon, label])
        st.orientation = .vertical
        st.spacing = 10
        st.translatesAutoresizingMaskIntoConstraints = false
        addSubview(st)
        NSLayoutConstraint.activate([
            st.centerXAnchor.constraint(equalTo: centerXAnchor),
            st.centerYAnchor.constraint(equalTo: centerYAnchor),
            st.widthAnchor.constraint(lessThanOrEqualTo: widthAnchor, constant: -40),
        ])
    }
    required init?(coder: NSCoder) { fatalError() }

    func describe(_ urls: [URL]) {
        let apks = urls.filter(isAPK).count, others = urls.count - apks
        switch (apks, others) {
        case (_, 0):
            label.stringValue = apks == 1 ? L("Drop to install this APK", "Bırak: bu APK telefona kurulsun")
                                          : L("Drop to install \(apks) APKs", "Bırak: \(apks) APK telefona kurulsun")
            icon.image = NSImage(systemSymbolName: "square.and.arrow.down.on.square.fill", accessibilityDescription: nil)
        case (0, _):
            label.stringValue = L("Drop to copy to the phone\n(Download folder)", "Bırak: telefona kopyalansın\n(İndirilenler klasörü)")
            icon.image = NSImage(systemSymbolName: "arrow.down.doc.fill", accessibilityDescription: nil)
        default:
            label.stringValue = L("Drop to install the APKs and copy the other files", "Bırak: APK'lar kurulsun, diğer dosyalar kopyalansın")
            icon.image = NSImage(systemSymbolName: "arrow.down.doc.fill", accessibilityDescription: nil)
        }
        icon.symbolConfiguration = .init(pointSize: 44, weight: .regular)
    }

    override func draw(_ dirtyRect: NSRect) {
        let r = bounds.insetBy(dx: 10, dy: 10)
        let path = NSBezierPath(roundedRect: r, xRadius: 16, yRadius: 16)
        (hot ? NSColor.controlAccentColor.withAlphaComponent(0.75) : NSColor.black.withAlphaComponent(0.55)).setFill()
        path.fill()
        NSColor.white.withAlphaComponent(hot ? 1 : 0.8).setStroke()
        path.lineWidth = 3
        path.setLineDash([10, 6], count: 2, phase: 0)
        path.stroke()
    }

    func urls(_ info: NSDraggingInfo) -> [URL] {
        (info.draggingPasteboard.readObjects(forClasses: [NSURL.self],
            options: [.urlReadingFileURLsOnly: true]) as? [URL]) ?? []
    }
    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation { hot = true; return .copy }
    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation { .copy }
    override func draggingExited(_ sender: NSDraggingInfo?) { hot = false }
    override func prepareForDragOperation(_ sender: NSDraggingInfo) -> Bool { true }
    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let u = urls(sender)
        hot = false
        if u.isEmpty { return false }
        onDrop?(u)
        return true
    }
}


// Transfer box over the bottom of the mirror window: what is being copied or installed, a progress
// bar and a cancel button. Reads the progress file the script writes (see transfer_files).
final class TransferView: NSView {
    let title = NSTextField(labelWithString: "")
    let detail = NSTextField(labelWithString: "")
    let bar = NSProgressIndicator()
    let cancel = NSButton()
    var onCancel: (() -> Void)?

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.cornerRadius = 12
        layer?.masksToBounds = true
        let fx = NSVisualEffectView(frame: bounds)
        fx.autoresizingMask = [.width, .height]
        fx.material = .hudWindow
        fx.state = .active
        fx.blendingMode = .behindWindow
        addSubview(fx)
        title.font = .systemFont(ofSize: 12, weight: .semibold)
        title.lineBreakMode = .byTruncatingMiddle
        title.setContentCompressionResistancePriority(.init(1), for: .horizontal)
        title.setContentHuggingPriority(.init(1), for: .horizontal)
        detail.font = .systemFont(ofSize: 11)
        detail.setContentCompressionResistancePriority(.init(1), for: .horizontal)
        detail.textColor = .secondaryLabelColor
        bar.isIndeterminate = false
        bar.minValue = 0
        bar.maxValue = 1
        bar.controlSize = .small
        bar.style = .bar
        cancel.bezelStyle = .regularSquare
        cancel.isBordered = false
        cancel.image = NSImage(systemSymbolName: "xmark.circle.fill", accessibilityDescription: L("Cancel", "İptal"))?
            .withSymbolConfiguration(.init(pointSize: 17, weight: .regular))
        cancel.contentTintColor = .secondaryLabelColor
        cancel.toolTip = L("Cancel", "İptal")
        cancel.target = self
        cancel.action = #selector(cancelTapped)
        let text = NSStackView(views: [title, bar, detail])
        text.orientation = .vertical
        text.alignment = .leading
        text.spacing = 4
        let row = NSStackView(views: [text, cancel])
        row.orientation = .horizontal
        row.spacing = 10
        row.edgeInsets = NSEdgeInsets(top: 10, left: 12, bottom: 10, right: 10)
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)
        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: leadingAnchor),
            row.trailingAnchor.constraint(equalTo: trailingAnchor),
            row.topAnchor.constraint(equalTo: topAnchor),
            row.bottomAnchor.constraint(equalTo: bottomAnchor),
            bar.widthAnchor.constraint(equalTo: text.widthAnchor),
            cancel.widthAnchor.constraint(equalToConstant: 24),
        ])
    }
    required init?(coder: NSCoder) { fatalError() }
    @objc func cancelTapped() { onCancel?() }

    func show(name: String, done: Int64, total: Int64, n: Int, count: Int, apk: Bool) {
        let prefix = apk ? L("Installing", "Yükleniyor") : L("Copying to phone", "Telefona kopyalanıyor")
        title.stringValue = count > 1 ? "\(prefix) (\(n)/\(count)): \(name)" : "\(prefix): \(name)"
        if total > 0 {
            bar.isIndeterminate = false
            bar.doubleValue = min(1, Double(done) / Double(total))
            let f = ByteCountFormatter()
            detail.stringValue = "\(f.string(fromByteCount: done)) / \(f.string(fromByteCount: total))  ·  \(Int(bar.doubleValue * 100))%"
        } else {
            bar.isIndeterminate = true
            bar.startAnimation(nil)
            detail.stringValue = apk ? L("Installing on the phone…", "Telefonda kuruluyor…") : ""
        }
    }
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
    let dropPanel = Panel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    let dropView = DropView(frame: .zero)
    var dragCount = NSPasteboard(name: .drag).changeCount   // drag pasteboard count while no button is down
    var dropShown = false
    let xferPanel = Panel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    let xferView = TransferView(frame: NSRect(x: 0, y: 0, width: 300, height: 66))
    var queue: [[URL]] = []
    var xferProc: Process?
    var xferProgress = ""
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
        add("rotate.left", L("Rotate screen left (like turning the device)", "Ekranı sola çevir (cihazı çevirmiş gibi)"),
            #selector(act(_:)), "rotate-left")
        add("rotate.right", L("Rotate screen right (like turning the device)", "Ekranı sağa çevir (cihazı çevirmiş gibi)"),
            #selector(act(_:)), "rotate-right")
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
        dropPanel.isOpaque = false
        dropPanel.backgroundColor = .clear
        dropPanel.hasShadow = false
        dropPanel.level = .floating
        dropPanel.hidesOnDeactivate = false
        dropPanel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .ignoresCycle]
        dropPanel.contentView = dropView
        xferPanel.isOpaque = false
        xferPanel.backgroundColor = .clear
        xferPanel.hasShadow = true
        xferPanel.level = .floating
        xferPanel.hidesOnDeactivate = false
        xferPanel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .ignoresCycle]
        xferPanel.contentView = xferView
        xferPanel.setContentSize(xferView.frame.size)
        xferView.onCancel = { [weak self] in self?.cancelTransfer() }
        dropView.onDrop = { [weak self] urls in self?.dropped(urls) }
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

    // Called every frame: show the label of the button under the mouse, or none. Reading the mouse
    // position is reliable where enter/exit events were not (moving from one button to the next,
    // the exit of the old one could arrive after the enter of the new one and hide its label).
    func updateTip() {
        let p = NSEvent.mouseLocation
        var hit: HoverButton?
        if panel.isVisible, panel.frame.contains(p) {
            for case let b as HoverButton in stack.arrangedSubviews {
                // 1 pt taller than the button, so the gaps between buttons keep the label
                let r = panel.convertToScreen(b.convert(b.bounds, to: nil)).insetBy(dx: -3, dy: -1)
                if r.contains(p) { hit = b; break }
            }
        }
        if let b = hit, !b.tip.isEmpty {
            if tipShownFor !== b || tipLabel.stringValue != b.tip { showTip(for: b) }
        } else if tipShownFor != nil {
            tipPanel.orderOut(nil)
            tipShownFor = nil
        }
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

    // A file drag is in progress when the left button is down and the drag pasteboard changed since the
    // last time no button was down (the pasteboard keeps its content after a drag, so the count is what
    // tells a new drag from an old one) and it holds files.
    func updateDrop() {
        let pb = NSPasteboard(name: .drag)
        guard NSEvent.pressedMouseButtons & 1 != 0 else {
            dragCount = pb.changeCount
            if dropShown { dropPanel.orderOut(nil); dropShown = false }
            return
        }
        guard pb.changeCount != dragCount, let r = lastFrame as CGRect?, !r.isNull else { return }
        let urls = (pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL]) ?? []
        let mainH = NSScreen.screens.first?.frame.height ?? 0
        // Mirror window content area (below the title bar) in AppKit coordinates
        let area = NSRect(x: r.minX, y: mainH - r.maxY, width: r.width, height: max(0, r.height - 32))
        let m = NSEvent.mouseLocation
        if urls.isEmpty || !panel.isVisible || !area.insetBy(dx: -4, dy: -4).contains(m) {
            if dropShown && !area.insetBy(dx: -30, dy: -30).contains(m) { dropPanel.orderOut(nil); dropShown = false }
            return
        }
        if !dropShown {
            dropView.describe(urls)
            dropPanel.setFrame(area, display: true)
            dropPanel.orderFrontRegardless()
            dropShown = true
        }
    }

    func dropped(_ urls: [URL]) {
        dropPanel.orderOut(nil)
        dropShown = false
        queue.append(urls)
        if xferProc == nil { startNext() }
    }

    func startNext() {
        guard !queue.isEmpty else { xferPanel.orderOut(nil); return }
        let urls = queue.removeFirst()
        xferProgress = NSTemporaryDirectory() + "mirrorbay-transfer-\(getpid()).txt"
        try? "".write(toFile: xferProgress, atomically: true, encoding: .utf8)
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/bash")
        p.arguments = [script, "--drop", serial, xferProgress] + urls.map { $0.path }
        p.standardOutput = FileHandle.nullDevice
        p.terminationHandler = { [weak self] _ in
            DispatchQueue.main.async {
                self?.xferProc = nil
                self?.startNext()
            }
        }
        xferProc = p
        try? p.run()
        let first = urls.first?.lastPathComponent ?? ""
        xferView.show(name: first, done: 0, total: 0, n: 1, count: urls.count, apk: urls.first.map(isAPK) ?? false)
        placeTransfer()
        xferPanel.orderFrontRegardless()
    }

    func cancelTransfer() {
        queue.removeAll()
        xferProc?.terminate()
    }

    // Called every 0.15 s with the other checks
    func updateTransfer() {
        guard xferProc != nil else { return }
        if let t = try? String(contentsOfFile: xferProgress, encoding: .utf8) {
            let f = t.trimmingCharacters(in: .whitespacesAndNewlines).components(separatedBy: "|")
            if f.count == 5, let d = Int64(f[1]), let tot = Int64(f[2]), let n = Int(f[3]), let c = Int(f[4]) {
                xferView.show(name: f[0], done: d, total: tot, n: n, count: c, apk: f[0].lowercased().hasSuffix(".apk"))
            }
        }
        placeTransfer()
    }

    // Bottom centre of the mirror window content
    func placeTransfer() {
        guard !lastFrame.isNull, panel.isVisible || windowID != nil else { return }
        let r = lastFrame
        let mainH = NSScreen.screens.first?.frame.height ?? 0
        let size = xferPanel.frame.size
        let w = min(max(220, r.width - 24), 320)
        if size.width != w { xferPanel.setContentSize(NSSize(width: w, height: size.height)) }
        let origin = NSPoint(x: (r.midX - w / 2).rounded(), y: (mainH - r.maxY + 14).rounded())
        if xferPanel.frame.origin != origin { xferPanel.setFrameOrigin(origin) }
    }

    func step() {
        steps += 1
        updateTip()
        updateDrop()
        if steps % 9 == 0 { tick(); updateTransfer(); return }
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
    // minimized window would get a Dock tile of its own, and macOS doesn't let us hide it. When the
    // window leaves the screen while it still exists, the Space did not change and the app is not
    // hidden, it was minimized: stop the mirror ("park" it). Clicking MirrorBay mirrors it again.
    let scrcpyApp = NSRunningApplication(processIdentifier: scrcpyPid)
    var lastSpaceChange: TimeInterval = 0
    var parked = false

    func windowExists(_ wid: CGWindowID) -> Bool {
        let l = CGWindowListCopyWindowInfo(.optionIncludingWindow, wid) as? [[String: Any]] ?? []
        return !l.isEmpty
    }

    func minimized(_ wid: CGWindowID) {
        let now = ProcessInfo.processInfo.systemUptime
        guard !parked, let app = scrcpyApp, !app.isHidden, !app.isTerminated,
              now - lastSpaceChange > 1.5, windowExists(wid) else { return }
        parked = true
        run("park")
    }

    func tick() {
        if kill(scrcpyPid, 0) != 0 { NSApp.terminate(nil) }
        guard let (wid, r) = scrcpyWindow() else {
            if let old = windowID { minimized(old) }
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
