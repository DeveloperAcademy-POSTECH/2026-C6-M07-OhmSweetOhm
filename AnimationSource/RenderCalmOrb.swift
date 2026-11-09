import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
let input = CommandLine.arguments[1], output = CommandLine.arguments[2]
let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: input) as CFURL, nil)!
let base = CGImageSourceCreateImageAtIndex(source, 0, nil)!
let height = 552, count = 24
let width = Int((Double(height) * Double(base.width) / Double(base.height)).rounded())
let destination = CGImageDestinationCreateWithURL(URL(fileURLWithPath: output) as CFURL, UTType.gif.identifier as CFString, count, nil)!
CGImageDestinationSetProperties(destination, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
for frame in 0..<count {
    let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    // A stationary sphere with a slow, faint ambient breath, no stars or light trails.
    let phase = (1 - cos(Double(frame) / Double(count) * 2 * .pi)) / 2
    let center = CGPoint(x: Double(width) * 0.5, y: Double(height) * 0.615)
    let colors = [CGColor(red: 1, green: 0.84, blue: 0.64, alpha: 0.06 + phase * 0.035), CGColor(red: 1, green: 0.88, blue: 0.76, alpha: 0)]
    let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: [0, 1])!
    context.drawRadialGradient(gradient, startCenter: center, startRadius: 0, endCenter: center, endRadius: Double(width) * 0.36, options: [])
    context.interpolationQuality = .high
    context.draw(base, in: CGRect(x: 0, y: 0, width: width, height: height))
    context.setBlendMode(.sourceAtop)
    context.setFillColor(CGColor(red: 1, green: 0.95, blue: 0.88, alpha: phase * 0.035))
    context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    CGImageDestinationAddImage(destination, context.makeImage()!, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: 0.12, kCGImagePropertyGIFUnclampedDelayTime: 0.12]] as CFDictionary)
}
precondition(CGImageDestinationFinalize(destination))
print("Saved 24-frame calm orb GIF")
