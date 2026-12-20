import AppKit

let dir = URL(fileURLWithPath: "Sillage/Assets.xcassets")
let set = dir.appendingPathComponent("AppIcon.appiconset")
try FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
let space = CGColorSpaceCreateDeviceRGB()
let c = CGContext(data: nil, width: 1024, height: 1024, bitsPerComponent: 8, bytesPerRow: 4096,
                  space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
let center = CGPoint(x: 512, y: 512)
let bg = CGGradient(colorsSpace: space, colors: [CGColor(red: 0.26, green: 0.13, blue: 0.3, alpha: 1),
    CGColor(red: 0.042, green: 0.034, blue: 0.074, alpha: 1)] as CFArray, locations: [0,1])!
c.drawLinearGradient(bg, start: CGPoint(x: 0, y: 1024), end: CGPoint(x: 880, y: 0), options: [.drawsAfterEndLocation])
c.setLineCap(.round)
for i in 0..<4 {
    let radius = 362 - CGFloat(i) * 55
    c.setStrokeColor(CGColor(red: 1, green: 0.49 + CGFloat(i) * 0.105, blue: 0.26 + CGFloat(i) * 0.06, alpha: 1))
    c.setLineWidth(32)
    let offset = CGFloat(i) * 0.1
    for start in [CGFloat(0.26), CGFloat.pi + 0.26] {
        c.addArc(center: center, radius: radius, startAngle: start + offset, endAngle: start + .pi - 0.46 + offset, clockwise: false)
        c.strokePath()
    }
}
c.setStrokeColor(CGColor(red: 1, green: 0.91, blue: 0.73, alpha: 1))
c.setLineWidth(40)
for (i,h) in [26,67,103,54,23].enumerated() {
    c.move(to: CGPoint(x: 512 + (i - 2) * 60, y: 512 - h))
    c.addLine(to: CGPoint(x: 512 + (i - 2) * 60, y: 512 + h))
    c.strokePath()
}
let bitmap = NSBitmapImageRep(cgImage: c.makeImage()!)
try bitmap.representation(using: .png, properties: [:])!.write(to: set.appendingPathComponent("Icon.png"))
try Data(#"{"info":{"author":"xcode","version":1}}"#.utf8).write(to: dir.appendingPathComponent("Contents.json"))
try Data(#"{"images":[{"filename":"Icon.png","idiom":"universal","platform":"ios","size":"1024x1024"}],"info":{"author":"xcode","version":1}}"#.utf8).write(to: set.appendingPathComponent("Contents.json"))
