// 生成 App 图标：深色圆角背景 + 窗口缩进 Dock 的图形
import AppKit

let side: Int = 1024
let s = CGFloat(side)

let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side,
    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
    colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

// ── 背景：圆角深蓝灰渐变 ──
let bgPath = NSBezierPath(roundedRect: NSRect(x: 0, y: 0, width: s, height: s), xRadius: 185, yRadius: 185)
let bg = NSGradient(colors: [
    NSColor(calibratedRed: 0.17, green: 0.19, blue: 0.27, alpha: 1),
    NSColor(calibratedRed: 0.08, green: 0.09, blue: 0.14, alpha: 1)
])!
bg.draw(in: bgPath, angle: -90)

// ── Dock 底座 ──
let dockRect = NSRect(x: 196, y: 132, width: 632, height: 196)
let dockPath = NSBezierPath(roundedRect: dockRect, xRadius: 98, yRadius: 98)
NSColor(calibratedWhite: 0.30, alpha: 0.95).setFill()
dockPath.fill()
let highlight = NSBezierPath(roundedRect: NSRect(x: dockRect.minX + 34, y: dockRect.maxY - 62, width: dockRect.width - 68, height: 20), xRadius: 10, yRadius: 10)
NSColor(calibratedWhite: 0.52, alpha: 0.85).setFill()
highlight.fill()

// ── 窗口 ──
let winRect = NSRect(x: 268, y: 398, width: 488, height: 392)
let winPath = NSBezierPath(roundedRect: winRect, xRadius: 32, yRadius: 32)
NSColor(calibratedWhite: 0.90, alpha: 1).setFill()
winPath.fill()
winPath.lineWidth = 8
NSColor(calibratedWhite: 0.55, alpha: 1).setStroke()
winPath.stroke()

func line(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) {
    let p = NSBezierPath(roundedRect: NSRect(x: x, y: y, width: w, height: h), xRadius: h / 2, yRadius: h / 2)
    NSColor(calibratedWhite: 0.62, alpha: 1).setFill()
    p.fill()
}
line(winRect.minX + 36, winRect.maxY - 74, 360, 22)
line(winRect.minX + 36, winRect.maxY - 132, 416, 18)
line(winRect.minX + 36, winRect.maxY - 178, 340, 18)
line(winRect.minX + 36, winRect.maxY - 224, 416, 18)

let content = NSBezierPath(roundedRect: NSRect(x: winRect.minX + 36, y: winRect.minY + 40, width: 416, height: 120), xRadius: 14, yRadius: 14)
NSColor(calibratedWhite: 0.72, alpha: 0.9).setFill()
content.fill()

NSGraphicsContext.restoreGraphicsState()

// ── 导出 PNG ──
guard let png = rep.representation(using: .png, properties: [:]) else {
    fputs("导出 PNG 失败\n", stderr)
    exit(1)
}
let outPath = CommandLine.arguments.dropFirst().first ?? "icon.png"
try! png.write(to: URL(fileURLWithPath: outPath))
print("已生成 \(outPath)")
