import AppKit
let image = NSImage(size: NSSize(width: 640, height: 400))
image.lockFocus()
NSGradient(starting: NSColor(calibratedRed: 0.72, green: 0.85, blue: 1, alpha: 1), ending: NSColor(calibratedRed: 0.97, green: 0.99, blue: 1, alpha: 1))!.draw(in: NSRect(x: 0, y: 0, width: 640, height: 400), angle: 0)
let arrow = NSBezierPath()
arrow.move(to: NSPoint(x: 288, y: 218)); arrow.line(to: NSPoint(x: 350, y: 218))
arrow.move(to: NSPoint(x: 330, y: 238)); arrow.line(to: NSPoint(x: 350, y: 218)); arrow.line(to: NSPoint(x: 330, y: 198))
arrow.lineWidth = 7; arrow.lineCapStyle = .round; arrow.lineJoinStyle = .round
NSColor.white.setStroke(); arrow.stroke()
let label = "Drag to Applications · Перетащите в Applications" as NSString
let attributes: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 13), .foregroundColor: NSColor(calibratedWhite: 0.22, alpha: 1)]
label.draw(at: NSPoint(x: (640 - label.size(withAttributes: attributes).width) / 2, y: 48), withAttributes: attributes)
image.unlockFocus()
let bitmap = NSBitmapImageRep(data: image.tiffRepresentation!)!
try bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
