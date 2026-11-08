// One-shot installer helper. Does not stay running or alter global icon settings.
import AppKit
let args = CommandLine.arguments
guard args.count == 3 || args.count == 4,
      let image = NSImage(contentsOfFile: args[1]) else {
    fputs("Usage: set-icon ICON.png APPLICATION.app [PREVIEW.png]\n", stderr)
    exit(2)
}
guard NSWorkspace.shared.setIcon(image, forFile: args[2], options: []) else {
    fputs("Could not set Finder custom icon\n", stderr)
    exit(1)
}
if args.count == 4 {
    let rendered = NSWorkspace.shared.icon(forFile: args[2])
    rendered.size = NSSize(width: 512, height: 512)
    guard let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 512, pixelsHigh: 512,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
        let context = NSGraphicsContext(bitmapImageRep: bitmap) else { exit(1) }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = context
    rendered.draw(in: NSRect(x: 0, y: 0, width: 512, height: 512))
    NSGraphicsContext.restoreGraphicsState()
    guard let data = bitmap.representation(using: .png, properties: [:]) else { exit(1) }
    try data.write(to: URL(fileURLWithPath: args[3]))
}
