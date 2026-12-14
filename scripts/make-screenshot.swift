// Draws docs/screenshot.jpg: an illustration of a mirror window with the side panel.
// Everything is drawn, nothing is captured from a real device, so the picture holds no personal data.
//   swiftc -O scripts/make-screenshot.swift -o build/make-screenshot && build/make-screenshot docs/screenshot.jpg
import AppKit

let scale: CGFloat = 2
let canvas = NSSize(width: 760, height: 800)

// Mirror window: title bar + phone screen (20:9)
let titleH: CGFloat = 32
let phone = NSSize(width: 320, height: 711)
let win = NSRect(x: 92, y: 44, width: phone.width, height: titleH + phone.height)
let screen = NSRect(x: win.minX, y: win.minY + titleH, width: phone.width, height: phone.height)

// Side panel, same layout as src/Panel.swift
let panelW: CGFloat = 38
let panel = NSRect(x: win.maxX + 8, y: win.minY + 90, width: panelW, height: 352)

func symbol(_ name: String, _ size: CGFloat, _ color: NSColor, weight: NSFont.Weight = .regular) -> NSImage? {
    let cfg = NSImage.SymbolConfiguration(pointSize: size, weight: weight)
        .applying(NSImage.SymbolConfiguration(paletteColors: [color]))
    return NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(cfg)
}

func drawSymbol(_ name: String, _ size: CGFloat, _ color: NSColor, center: NSPoint, weight: NSFont.Weight = .regular) {
    guard let img = symbol(name, size, color, weight: weight) else { return }
    let s = img.size
    img.draw(in: NSRect(x: center.x - s.width / 2, y: center.y - s.height / 2, width: s.width, height: s.height))
}

func text(_ s: String, _ font: NSFont, _ color: NSColor, at p: NSPoint, align: NSTextAlignment = .left, width: CGFloat = 0) {
    let para = NSMutableParagraphStyle(); para.alignment = align
    let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color, .paragraphStyle: para]
    let str = NSAttributedString(string: s, attributes: attrs)
    if width > 0 {
        str.draw(in: NSRect(x: p.x, y: p.y, width: width, height: str.size().height + 2))
    } else {
        str.draw(at: p)
    }
}

func shadowed(_ blur: CGFloat, _ dy: CGFloat, _ alpha: CGFloat, _ body: () -> Void) {
    NSGraphicsContext.saveGraphicsState()
    let sh = NSShadow()
    sh.shadowBlurRadius = blur
    sh.shadowOffset = NSSize(width: 0, height: -dy)   // flipped context
    sh.shadowColor = NSColor.black.withAlphaComponent(alpha)
    sh.set()
    body()
    NSGraphicsContext.restoreGraphicsState()
}

func rgb(_ r: Int, _ g: Int, _ b: Int) -> NSColor {
    NSColor(srgbRed: CGFloat(r) / 255, green: CGFloat(g) / 255, blue: CGFloat(b) / 255, alpha: 1)
}

let image = NSImage(size: canvas, flipped: true) { _ in
    // Desktop
    NSGradient(colors: [rgb(38, 52, 92), rgb(86, 62, 120), rgb(160, 96, 120)])!
        .draw(in: NSRect(origin: .zero, size: canvas), angle: 60)

    // Window body with shadow
    let winPath = NSBezierPath(roundedRect: win, xRadius: 11, yRadius: 11)
    shadowed(30, 14, 0.45) { rgb(30, 30, 32).setFill(); winPath.fill() }

    NSGraphicsContext.saveGraphicsState()
    winPath.addClip()

    // Title bar
    rgb(44, 44, 46).setFill()
    NSRect(x: win.minX, y: win.minY, width: win.width, height: titleH).fill()
    for (i, c) in [rgb(255, 95, 87), rgb(254, 188, 46), rgb(40, 200, 64)].enumerated() {
        c.setFill()
        NSBezierPath(ovalIn: NSRect(x: win.minX + 13 + CGFloat(i) * 20, y: win.minY + 10, width: 12, height: 12)).fill()
    }
    text("Pixel 9 — USB", .systemFont(ofSize: 13, weight: .semibold), NSColor(white: 0.85, alpha: 1),
         at: NSPoint(x: win.minX, y: win.minY + 8), align: .center, width: win.width)

    // Phone wallpaper
    NSGradient(colors: [rgb(24, 92, 110), rgb(46, 64, 140), rgb(110, 60, 140)])!.draw(in: screen, angle: -70)
    NSColor.white.withAlphaComponent(0.08).setFill()
    NSBezierPath(ovalIn: NSRect(x: screen.minX - 80, y: screen.minY + 380, width: 300, height: 300)).fill()
    NSBezierPath(ovalIn: NSRect(x: screen.minX + 170, y: screen.minY + 120, width: 240, height: 240)).fill()

    // Status bar
    let white = NSColor.white
    text("9:41", .systemFont(ofSize: 12, weight: .semibold), white, at: NSPoint(x: screen.minX + 18, y: screen.minY + 9))
    drawSymbol("wifi", 11, white, center: NSPoint(x: screen.maxX - 52, y: screen.minY + 17), weight: .semibold)
    drawSymbol("battery.75percent", 12, white, center: NSPoint(x: screen.maxX - 26, y: screen.minY + 17))

    // Clock widget
    text("9:41", .systemFont(ofSize: 64, weight: .light), white,
         at: NSPoint(x: screen.minX, y: screen.minY + 70), align: .center, width: screen.width)
    text("Monday, 14 December", .systemFont(ofSize: 14, weight: .medium), white.withAlphaComponent(0.85),
         at: NSPoint(x: screen.minX, y: screen.minY + 152), align: .center, width: screen.width)

    // App grid
    let apps: [(String, String, NSColor)] = [
        ("Phone", "phone.fill", rgb(52, 199, 89)), ("Messages", "message.fill", rgb(10, 132, 255)),
        ("Camera", "camera.fill", rgb(99, 99, 102)), ("Photos", "photo.fill", rgb(255, 149, 0)),
        ("Maps", "map.fill", rgb(48, 176, 199)), ("Music", "music.note", rgb(255, 55, 95)),
        ("Mail", "envelope.fill", rgb(0, 122, 255)), ("Settings", "gearshape.fill", rgb(142, 142, 147)),
    ]
    let icon: CGFloat = 52, cols = 4
    let gap = (screen.width - CGFloat(cols) * icon) / CGFloat(cols + 1)
    for (i, a) in apps.enumerated() {
        let col = i % cols, row = i / cols
        let r = NSRect(x: screen.minX + gap + CGFloat(col) * (icon + gap),
                       y: screen.minY + 380 + CGFloat(row) * 92, width: icon, height: icon)
        shadowed(6, 2, 0.25) { a.2.setFill(); NSBezierPath(roundedRect: r, xRadius: 15, yRadius: 15).fill() }
        drawSymbol(a.1, 22, white, center: NSPoint(x: r.midX, y: r.midY))
        text(a.0, .systemFont(ofSize: 11, weight: .medium), white,
             at: NSPoint(x: r.minX - 14, y: r.maxY + 5), align: .center, width: icon + 28)
    }

    // Search bar
    let search = NSRect(x: screen.minX + 22, y: screen.maxY - 92, width: screen.width - 44, height: 44)
    NSColor.white.withAlphaComponent(0.22).setFill()
    NSBezierPath(roundedRect: search, xRadius: 22, yRadius: 22).fill()
    drawSymbol("magnifyingglass", 15, white, center: NSPoint(x: search.minX + 26, y: search.midY), weight: .semibold)
    text("Search", .systemFont(ofSize: 14), white.withAlphaComponent(0.85), at: NSPoint(x: search.minX + 44, y: search.minY + 13))

    // Gesture bar
    white.withAlphaComponent(0.9).setFill()
    NSBezierPath(roundedRect: NSRect(x: screen.midX - 50, y: screen.maxY - 18, width: 100, height: 5),
                 xRadius: 2.5, yRadius: 2.5).fill()
    NSGraphicsContext.restoreGraphicsState()

    // Side panel
    let panelPath = NSBezierPath(roundedRect: panel, xRadius: 10, yRadius: 10)
    shadowed(14, 6, 0.4) { rgb(40, 40, 44).withAlphaComponent(0.94).setFill(); panelPath.fill() }
    NSColor.white.withAlphaComponent(0.12).setStroke()
    panelPath.lineWidth = 0.5
    panelPath.stroke()

    let label = NSColor(white: 0.92, alpha: 1)
    let items: [(String, CGFloat, NSColor)?] = [
        ("iphone.slash", 15, .systemTeal), ("lock.fill", 14, label), nil,
        ("camera.fill", 14, label), ("record.circle", 14, label), nil,
        ("house.fill", 14, label), ("chevron.backward", 14, label), ("square.on.square", 14, label), ("bell.fill", 14, label), nil,
        ("speaker.wave.3.fill", 14, label), ("speaker.wave.1.fill", 14, label), nil,
        ("ellipsis.circle", 14, label),
    ]
    var y = panel.minY + 6
    var cameraY: CGFloat = 0
    for item in items {
        if let (name, size, color) = item {
            if name == "camera.fill" {
                cameraY = y + 14
                // hover highlight
                NSColor.white.withAlphaComponent(0.14).setFill()
                NSBezierPath(roundedRect: NSRect(x: panel.minX + 4, y: y + 1, width: panelW - 8, height: 26),
                             xRadius: 6, yRadius: 6).fill()
            }
            drawSymbol(name, size, color, center: NSPoint(x: panel.midX, y: y + 14))
            y += 28 + 2
        } else {
            NSColor.white.withAlphaComponent(0.18).setFill()
            NSRect(x: panel.midX - 12, y: y, width: 24, height: 1).fill()
            y += 1 + 2
        }
    }

    // Hover label next to the screenshot button
    let tip = "Screenshot (Desktop + clipboard)"
    let tipFont = NSFont.systemFont(ofSize: 12)
    let tw = (tip as NSString).size(withAttributes: [.font: tipFont]).width
    let tipRect = NSRect(x: panel.maxX + 6, y: cameraY - 11, width: tw + 16, height: 22)
    shadowed(8, 3, 0.35) {
        rgb(58, 58, 62).setFill()
        NSBezierPath(roundedRect: tipRect, xRadius: 6, yRadius: 6).fill()
    }
    text(tip, tipFont, NSColor(white: 0.95, alpha: 1), at: NSPoint(x: tipRect.minX + 8, y: tipRect.minY + 4))

    return true
}

let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "screenshot.jpg"
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(canvas.width * scale), pixelsHigh: Int(canvas.height * scale),
                           bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                           colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
rep.size = canvas
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
image.draw(in: NSRect(origin: .zero, size: canvas))
NSGraphicsContext.restoreGraphicsState()
let data = out.hasSuffix(".png")
    ? rep.representation(using: .png, properties: [:])!
    : rep.representation(using: .jpeg, properties: [.compressionFactor: 0.85])!
try! data.write(to: URL(fileURLWithPath: out))
