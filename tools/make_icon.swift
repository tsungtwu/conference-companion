// Generates the macOS app icon set (dark squircle + indigo waveform).
// Brand-agnostic: indigo accent, no conference-specific theming.
// Run:  swift tools/make_icon.swift
// Output: ConferenceCompanion/Resources/Assets.xcassets/AppIcon.appiconset/icon_<px>.png

import CoreGraphics
import ImageIO
import Foundation

func srgb(_ r: Double, _ g: Double, _ b: Double, _ a: Double = 1) -> CGColor {
    CGColor(srgbRed: r, green: g, blue: b, alpha: a)
}

func makeIcon(_ px: Int) -> CGImage {
    let size = CGFloat(px)
    let cs = CGColorSpace(name: CGColorSpace.sRGB)!
    let ctx = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8,
                        bytesPerRow: 0, space: cs,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.setAllowsAntialiasing(true)
    ctx.interpolationQuality = .high
    ctx.clear(CGRect(x: 0, y: 0, width: size, height: size))

    // Squircle tile (Big Sur style: ~8.5% margin, ~22.4% corner radius)
    let margin = size * 0.085
    let rect = CGRect(x: margin, y: margin, width: size - 2 * margin, height: size - 2 * margin)
    let radius = rect.width * 0.2237
    let tile = CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)

    // Base dark gradient (subtle indigo tint), clipped to tile
    ctx.saveGState()
    ctx.addPath(tile); ctx.clip()
    let bg = CGGradient(colorsSpace: cs,
                        colors: [srgb(0.106, 0.118, 0.153), srgb(0.047, 0.051, 0.071)] as CFArray,
                        locations: [0, 1])!
    ctx.drawLinearGradient(bg, start: CGPoint(x: rect.midX, y: rect.maxY),
                           end: CGPoint(x: rect.midX, y: rect.minY), options: [])
    // Indigo glow behind the glyph
    let glow = CGGradient(colorsSpace: cs,
                          colors: [srgb(0.388, 0.400, 0.945, 0.34), srgb(0.388, 0.400, 0.945, 0.0)] as CFArray,
                          locations: [0, 1])!
    let c = CGPoint(x: rect.midX, y: rect.midY)
    ctx.drawRadialGradient(glow, startCenter: c, startRadius: 0,
                           endCenter: c, endRadius: rect.width * 0.6, options: [])
    // Top sheen
    let sheen = CGGradient(colorsSpace: cs,
                           colors: [srgb(1, 1, 1, 0.07), srgb(1, 1, 1, 0.0)] as CFArray,
                           locations: [0, 1])!
    ctx.drawLinearGradient(sheen, start: CGPoint(x: rect.midX, y: rect.maxY),
                           end: CGPoint(x: rect.midX, y: rect.midY), options: [])
    ctx.restoreGState()

    // Hairline inner border
    ctx.saveGState()
    ctx.addPath(tile)
    ctx.setStrokeColor(srgb(1, 1, 1, 0.10))
    ctx.setLineWidth(max(1, size * 0.004))
    ctx.strokePath()
    ctx.restoreGState()

    // Waveform glyph (7 rounded bars, indigo gradient)
    let heights: [CGFloat] = [0.34, 0.58, 0.82, 1.0, 0.74, 0.50, 0.30]
    let area = rect.insetBy(dx: rect.width * 0.27, dy: rect.height * 0.31)
    let gap = area.width * 0.055
    let barW = (area.width - gap * CGFloat(heights.count - 1)) / CGFloat(heights.count)
    let barGrad = CGGradient(colorsSpace: cs,
                             colors: [srgb(0.647, 0.706, 0.988), srgb(0.388, 0.400, 0.945)] as CFArray,
                             locations: [0, 1])!
    for (i, hr) in heights.enumerated() {
        let h = area.height * hr
        let x = area.minX + CGFloat(i) * (barW + gap)
        let y = area.midY - h / 2
        let br = CGRect(x: x, y: y, width: barW, height: h)
        let bp = CGPath(roundedRect: br, cornerWidth: barW / 2, cornerHeight: barW / 2, transform: nil)
        ctx.saveGState()
        ctx.addPath(bp); ctx.clip()
        ctx.drawLinearGradient(barGrad, start: CGPoint(x: br.midX, y: br.maxY),
                               end: CGPoint(x: br.midX, y: br.minY), options: [])
        ctx.restoreGState()
    }

    return ctx.makeImage()!
}

func write(_ image: CGImage, to url: URL) {
    guard let dest = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil) else { return }
    CGImageDestinationAddImage(dest, image, nil)
    CGImageDestinationFinalize(dest)
}

let home = FileManager.default.homeDirectoryForCurrentUser
let outDir = home.appendingPathComponent(
    "Documents/workspace/ConferenceCompanion/ConferenceCompanion/Resources/Assets.xcassets/AppIcon.appiconset")
try? FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

for px in [16, 32, 64, 128, 256, 512, 1024] {
    let img = makeIcon(px)
    let url = outDir.appendingPathComponent("icon_\(px).png")
    write(img, to: url)
    print("wrote \(url.lastPathComponent)")
}
print("done")
