import CoreGraphics
import Foundation
import ImageIO

let width = 640
let height = 400
let scale = Int(CommandLine.arguments[2])!
let rgb = CGColorSpaceCreateDeviceRGB()
let canvas = CGContext(
    data: nil, width: width * scale, height: height * scale, bitsPerComponent: 8,
    bytesPerRow: 0, space: rgb, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
)!
canvas.scaleBy(x: CGFloat(scale), y: CGFloat(scale))

let top = CGColor(red: 0.94, green: 0.96, blue: 1, alpha: 1)
let bottom = CGColor(red: 0.99, green: 0.99, blue: 1, alpha: 1)
let gradient = CGGradient(colorsSpace: rgb, colors: [bottom, top] as CFArray, locations: [0, 1])!
canvas.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: height), options: [])

let arrowColor = CGColor(red: 0.20, green: 0.36, blue: 0.62, alpha: 1)

let arrowY = CGFloat(height - 200)
canvas.setStrokeColor(arrowColor)
canvas.setLineWidth(4)
canvas.setLineCap(.round)
canvas.setLineJoin(.round)
canvas.move(to: CGPoint(x: 291, y: arrowY))
canvas.addLine(to: CGPoint(x: 349, y: arrowY))
canvas.move(to: CGPoint(x: 334, y: arrowY + 15))
canvas.addLines(between: [
    CGPoint(x: 334, y: arrowY + 15),
    CGPoint(x: 349, y: arrowY),
    CGPoint(x: 334, y: arrowY - 15)
])
canvas.strokePath()

let output = URL(fileURLWithPath: CommandLine.arguments[1]) as CFURL
let png = CGImageDestinationCreateWithURL(output, "public.png" as CFString, 1, nil)!
CGImageDestinationAddImage(png, canvas.makeImage()!, nil)
precondition(CGImageDestinationFinalize(png))
