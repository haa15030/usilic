// packaging/usilic.icns の元を作る（使い方はMakefileのAPP_BUNDLEの所）
// 1024の絵を、macOSのアイコンの決まり（1024の中に824の角丸、周りに影）に収める
import AppKit
let a = CommandLine.arguments
let src = NSImage(contentsOfFile: a[1])!
let S: CGFloat = 1024, body: CGFloat = 824, r: CGFloat = 185.4
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1024, pixelsHigh: 1024, bitsPerSample: 8,
    samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let o = (S - body) / 2
let rect = NSRect(x: o, y: o + 10, width: body, height: body) // 影の分だけ少し上
let path = NSBezierPath(roundedRect: rect, xRadius: r, yRadius: r)
NSGraphicsContext.saveGraphicsState()
let sh = NSShadow(); sh.shadowOffset = NSSize(width: 0, height: -10); sh.shadowBlurRadius = 20
sh.shadowColor = NSColor.black.withAlphaComponent(0.3); sh.set()
NSColor.white.setFill(); path.fill()
NSGraphicsContext.restoreGraphicsState()
path.addClip()
let inset: CGFloat = CGFloat(Double(a.count > 3 ? a[3] : "40")!)
src.draw(in: rect.insetBy(dx: inset, dy: inset), from: .zero, operation: .sourceOver, fraction: 1)
NSGraphicsContext.restoreGraphicsState()
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: a[2]))
