// Draws the original app icon (1024x1024, opaque) with CoreGraphics: neon fighter over a starfield.
// Usage: swift scripts/make_icon.swift <output.png>
import AppKit

let size = 1024
let cs = CGColorSpaceCreateDeviceRGB()
let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: cs,
                    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
func rgb(_ r: Double, _ g: Double, _ b: Double, _ a: Double = 1) -> CGColor { CGColor(colorSpace: cs, components: [r, g, b, a])! }

let bg = CGGradient(colorsSpace: cs, colors: [rgb(0.10, 0.04, 0.25), rgb(0.01, 0.01, 0.06)] as CFArray, locations: [0, 1])!
ctx.drawRadialGradient(bg, startCenter: CGPoint(x: 512, y: 430), startRadius: 0, endCenter: CGPoint(x: 512, y: 430), endRadius: 760, options: .drawsAfterEndLocation)

var seed: UInt64 = 7
func rnd() -> Double { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Double(seed >> 33) / Double(1 << 31) }
for _ in 0..<110 {
    let s = 2 + rnd() * 5
    ctx.setFillColor(rgb(0.7 + rnd() * 0.3, 0.7 + rnd() * 0.3, 1, 0.35 + rnd() * 0.6))
    ctx.fillEllipse(in: CGRect(x: rnd() * 1024, y: rnd() * 1024, width: s, height: s))
}

func ship(scale: CGFloat) {
    ctx.saveGState()
    ctx.translateBy(x: 512, y: 470); ctx.scaleBy(x: scale, y: scale)
    let body = CGMutablePath()
    body.move(to: CGPoint(x: 0, y: 330))
    body.addLine(to: CGPoint(x: 70, y: 120)); body.addLine(to: CGPoint(x: 330, y: -120))
    body.addLine(to: CGPoint(x: 330, y: -230)); body.addLine(to: CGPoint(x: 120, y: -150))
    body.addLine(to: CGPoint(x: 60, y: -250)); body.addLine(to: CGPoint(x: -60, y: -250))
    body.addLine(to: CGPoint(x: -120, y: -150)); body.addLine(to: CGPoint(x: -330, y: -230))
    body.addLine(to: CGPoint(x: -330, y: -120)); body.addLine(to: CGPoint(x: -70, y: 120))
    body.closeSubpath()
    ctx.setShadow(offset: .zero, blur: 60, color: rgb(0.1, 0.9, 1, 0.9))
    ctx.addPath(body); ctx.setFillColor(rgb(0.86, 0.95, 1)); ctx.fillPath()
    ctx.setShadow(offset: .zero, blur: 0, color: nil)
    ctx.addPath(body); ctx.setStrokeColor(rgb(0.1, 0.9, 1)); ctx.setLineWidth(14); ctx.strokePath()
    ctx.setFillColor(rgb(1, 0.15, 0.55))
    ctx.fill(CGRect(x: -330, y: -230, width: 70, height: 110)); ctx.fill(CGRect(x: 260, y: -230, width: 70, height: 110))
    let cockpit = CGMutablePath()
    cockpit.move(to: CGPoint(x: 0, y: 230)); cockpit.addLine(to: CGPoint(x: 45, y: 90))
    cockpit.addLine(to: CGPoint(x: 0, y: 20)); cockpit.addLine(to: CGPoint(x: -45, y: 90)); cockpit.closeSubpath()
    ctx.addPath(cockpit); ctx.setFillColor(rgb(1, 0.15, 0.55)); ctx.fillPath()
    ctx.setShadow(offset: .zero, blur: 40, color: rgb(1, 0.5, 0.1, 1))
    ctx.setFillColor(rgb(1, 0.75, 0.2)); ctx.fill(CGRect(x: -45, y: -330, width: 90, height: 80))
    ctx.restoreGState()
}
ship(scale: 1.0)

let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
