import CoreGraphics
import CoreText
import Foundation
import ImageIO

let width = 640
let height = 400
let rgb = CGColorSpaceCreateDeviceRGB()
let canvas = CGContext(
    data: nil, width: width, height: height, bitsPerComponent: 8,
    bytesPerRow: 0, space: rgb, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
)!
let colors = [
    CGColor(red: 0.79, green: 0.89, blue: 0.98, alpha: 1),
    CGColor(red: 0.97, green: 0.985, blue: 1, alpha: 1)
]
let gradient = CGGradient(colorsSpace: rgb, colors: colors as CFArray, locations: [0, 1])!
canvas.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: width, y: 0), options: [])

canvas.setStrokeColor(CGColor(red: 0.24, green: 0.36, blue: 0.48, alpha: 1))
canvas.setLineWidth(4)
canvas.setLineCap(.round)
canvas.setLineJoin(.round)
canvas.move(to: CGPoint(x: 290, y: 215))
canvas.addLine(to: CGPoint(x: 350, y: 215))
canvas.move(to: CGPoint(x: 331, y: 234))
canvas.addLines(between: [CGPoint(x: 331, y: 234), CGPoint(x: 350, y: 215), CGPoint(x: 331, y: 196)])
canvas.strokePath()

let instruction = "Drag to Applications · Перетащите в Applications"
let font = CTFontCreateWithName("Helvetica" as CFString, 14, nil)
let line = CTLineCreateWithAttributedString(NSAttributedString(string: instruction, attributes: [
    NSAttributedString.Key(rawValue: kCTFontAttributeName as String): font,
    NSAttributedString.Key(rawValue: kCTForegroundColorAttributeName as String):
        CGColor(red: 0.18, green: 0.23, blue: 0.28, alpha: 1)
]))
let textWidth = CTLineGetTypographicBounds(line, nil, nil, nil)
canvas.textPosition = CGPoint(x: (Double(width) - textWidth) / 2, y: 28)
CTLineDraw(line, canvas)

let output = URL(fileURLWithPath: CommandLine.arguments[1]) as CFURL
let png = CGImageDestinationCreateWithURL(output, "public.png" as CFString, 1, nil)!
CGImageDestinationAddImage(png, canvas.makeImage()!, nil)
precondition(CGImageDestinationFinalize(png))
