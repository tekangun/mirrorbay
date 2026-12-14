// Renders MirrorBay's 1024×1024 app icon to the PNG path given as the first argument.
// Used by install.sh (iconutil turns it into AppIcon.icns).
import AppKit

let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "icon.png"
let size: CGFloat = 1024
let img = NSImage(size: NSSize(width: size, height: size))
img.lockFocus()

// Rounded square with a teal → indigo gradient
let inset: CGFloat = 100
let rect = NSRect(x: inset, y: inset, width: size - 2 * inset, height: size - 2 * inset)
let bg = NSBezierPath(roundedRect: rect, xRadius: 185, yRadius: 185)
NSGradient(colors: [NSColor(srgbRed: 0.13, green: 0.78, blue: 0.70, alpha: 1),
                    NSColor(srgbRed: 0.24, green: 0.32, blue: 0.86, alpha: 1)])!
    .draw(in: bg, angle: -60)

// Phone outline on the left, mirrored "window" on the right
func phone(_ r: NSRect, fill: NSColor, stroke: NSColor) {
    let p = NSBezierPath(roundedRect: r, xRadius: 48, yRadius: 48)
    fill.setFill(); p.fill()
    stroke.setStroke(); p.lineWidth = 22; p.stroke()
}
phone(NSRect(x: 235, y: 300, width: 215, height: 420),
      fill: NSColor(white: 1, alpha: 0.18), stroke: .white)
phone(NSRect(x: 580, y: 300, width: 215, height: 420),
      fill: NSColor(white: 1, alpha: 0.92), stroke: .white)

// Small side panel next to the mirrored phone
let panel = NSBezierPath(roundedRect: NSRect(x: 818, y: 430, width: 38, height: 200), xRadius: 19, yRadius: 19)
NSColor(white: 1, alpha: 0.85).setFill(); panel.fill()

// Arrow from the phone to the mirror
let arrow = NSBezierPath()
arrow.move(to: NSPoint(x: 478, y: 510)); arrow.line(to: NSPoint(x: 548, y: 510))
arrow.move(to: NSPoint(x: 524, y: 536)); arrow.line(to: NSPoint(x: 550, y: 510)); arrow.line(to: NSPoint(x: 524, y: 484))
arrow.lineWidth = 18; arrow.lineCapStyle = .round; arrow.lineJoinStyle = .round
NSColor.white.setStroke(); arrow.stroke()

img.unlockFocus()
let rep = NSBitmapImageRep(data: img.tiffRepresentation!)!
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
