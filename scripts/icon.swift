import AppKit

// Usage: swift icon.swift out.png  — draws the Termino app icon (1024x1024).
let size: CGFloat = 1024
let img = NSImage(size: NSSize(width: size, height: size))
img.lockFocus()
let rect = NSRect(x: 52, y: 52, width: size - 104, height: size - 104)
let bg = NSBezierPath(roundedRect: rect, xRadius: 190, yRadius: 190)
NSGradient(colors: [NSColor(srgbRed: 0.20, green: 0.27, blue: 0.42, alpha: 1), NSColor(srgbRed: 0.06, green: 0.08, blue: 0.14, alpha: 1)])!
    .draw(in: bg, angle: -90)
// title bar dots
for (i, c) in [NSColor.systemRed, NSColor.systemYellow, NSColor.systemGreen].enumerated() {
    c.setFill()
    NSBezierPath(ovalIn: NSRect(x: 130 + CGFloat(i) * 58, y: 800, width: 36, height: 36)).fill()
}
let attrs: [NSAttributedString.Key: Any] = [
    .font: NSFont(name: "Menlo-Bold", size: 330) ?? NSFont.boldSystemFont(ofSize: 330),
    .foregroundColor: NSColor(srgbRed: 0.45, green: 0.95, blue: 0.55, alpha: 1),
]
(">_" as NSString).draw(at: NSPoint(x: 190, y: 270), withAttributes: attrs)
img.unlockFocus()
let rep = NSBitmapImageRep(data: img.tiffRepresentation!)!
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
