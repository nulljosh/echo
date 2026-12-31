// Dresses the raw pictures from the Store shots workflow for the App Store: blue, one line, the device running off the edge.
// swift scripts/store_shots.swift <folder of raw pictures> screenshots
import AppKit

// Pro is named on the pictures that show it: Apple wants that said (guideline 2.3.2).
struct Shot { let raw, name, line: String; var pro = false; var dark = false }
let phone = [
    Shot(raw: "dark-live", name: "live", line: "You talk.\nIt writes.", dark: true),
    Shot(raw: "light-text", name: "text", line: "Every word,\nready to share"),
    Shot(raw: "light-history", name: "history", line: "Find anything\nyou ever said"),
    Shot(raw: "dark-summary", name: "summary", line: "The short version,\nand what's next", pro: true, dark: true),
    Shot(raw: "light-settings", name: "private", line: "Never leaves\nyour device"),
]
let mac = [
    Shot(raw: "live", name: "live", line: "You talk.\nIt writes."),
    Shot(raw: "text", name: "meeting", line: "Both sides\nof the call", pro: true, dark: true),
    Shot(raw: "summary", name: "summary", line: "The short\nversion", pro: true),
]
let args = CommandLine.arguments, raw = URL(fileURLWithPath: args[1]), out = URL(fileURLWithPath: args[2])

func colour(_ h: UInt32, _ a: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat(h >> 16 & 255) / 255, green: CGFloat(h >> 8 & 255) / 255, blue: CGFloat(h & 255) / 255, alpha: a)
}
func rounded(_ r: CGRect, _ radius: CGFloat) -> CGPath { CGPath(roundedRect: r, cornerWidth: radius, cornerHeight: radius, transform: nil) }

for (device, folder, size, shots) in [("iphone", "appstore", CGSize(width: 1320, height: 2868), phone), ("ipad", "ipad", CGSize(width: 2064, height: 2752), phone),
                                      ("mac", "mac", CGSize(width: 2880, height: 1800), mac)] {
    let isMac = device == "mac", isPad = device == "ipad", W = size.width, H = size.height
    let dir = out.appendingPathComponent(folder)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    for (n, s) in shots.enumerated() {
        guard let data = try? Data(contentsOf: raw.appendingPathComponent("\(device)-\(s.raw).png")), let shot = NSBitmapImageRep(data: data)?.cgImage else {
            fatalError("missing \(device)-\(s.raw).png")
        }
        let ctx = CGContext(data: nil, width: Int(W), height: Int(H), bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        ctx.interpolationQuality = .high
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
        // Bright and night blue take turns, both from the icon's tile.
        let (top, bottom): (UInt32, UInt32) = s.dark ? (0x0c3f9a, 0x030f2e) : (0x1e88ff, 0x0b4bb0)
        NSGradient(starting: colour(top), ending: colour(bottom))!.draw(in: CGRect(origin: .zero, size: size), angle: -90)

        // Where the screen sits: off the bottom on iPhone and iPad, off the right on the Mac.
        let ratio = CGFloat(shot.height) / CGFloat(shot.width), band = H * (isPad ? 0.215 : 0.225)
        let frame: CGRect
        if isMac { let w: CGFloat = 1960, h = w * ratio; frame = CGRect(x: 1010, y: (H - h) / 2, width: w, height: h) }
        else { let w = W * (isPad ? 0.80 : 0.85), h = w * ratio; frame = CGRect(x: (W - w) / 2, y: H - band - h, width: w, height: h) }

        // The icon's rings, spreading from behind the screen.
        let centre = CGPoint(x: frame.midX, y: isMac ? H / 2 : H - band)
        for i in 1...9 {
            let r = W * (isMac ? 0.16 : 0.24) * CGFloat(i)
            ctx.setStrokeColor(colour(0x9fd0ff, 0.30 * pow(0.80, CGFloat(i))).cgColor); ctx.setLineWidth(W * 0.005)
            ctx.strokeEllipse(in: CGRect(x: centre.x - r, y: centre.y - r, width: 2 * r, height: 2 * r))
        }
        ctx.drawRadialGradient(CGGradient(colorsSpace: nil, colors: [colour(0x7cc0ff, 0.45).cgColor, colour(0x7cc0ff, 0).cgColor] as CFArray, locations: [0, 1])!,
                               startCenter: centre, startRadius: 0, endCenter: centre, endRadius: W * (isMac ? 0.4 : 0.8), options: [])

        // The line.
        let type: CGFloat = isMac ? 150 : W * (isPad ? 0.080 : 0.102)
        let style = NSMutableParagraphStyle(); style.alignment = isMac ? .left : .center; style.lineHeightMultiple = 0.95
        let text = NSMutableAttributedString(string: s.line, attributes: [
            .font: NSFont.systemFont(ofSize: type, weight: .bold), .foregroundColor: NSColor.white, .kern: -type * 0.025, .paragraphStyle: style])
        if s.pro {
            let small = NSMutableParagraphStyle(); small.alignment = style.alignment; small.paragraphSpacingBefore = type * 0.16
            text.append(NSAttributedString(string: "\nWith Echo Pro", attributes: [
                .font: NSFont.systemFont(ofSize: type * 0.38, weight: .semibold), .foregroundColor: colour(0xbfe0ff), .paragraphStyle: small]))
        }
        let pad: CGFloat = isMac ? 130 : W * 0.04, column = isMac ? 860 : W - 2 * pad
        let h = text.boundingRect(with: CGSize(width: column, height: 2000), options: .usesLineFragmentOrigin).height
        text.draw(with: CGRect(x: pad, y: isMac ? (H - h) / 2 : H - band / 2 - h / 2 - H * 0.004, width: column, height: h), options: .usesLineFragmentOrigin)

        // The device: a dark rim, a soft shadow, the real screen.
        let radius = isMac ? 28 : frame.width * (isPad ? 0.028 : 0.125), rim: CGFloat = isMac ? 0 : W * 0.013
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -20), blur: 110, color: colour(0x020a20, 0.6).cgColor)
        ctx.setFillColor(colour(0x0b0d12).cgColor); ctx.addPath(rounded(frame.insetBy(dx: -rim, dy: -rim), radius + rim)); ctx.fillPath()
        ctx.restoreGState()
        if !isMac {
            ctx.setStrokeColor(colour(0x8fa3c4, 0.8).cgColor); ctx.setLineWidth(W * 0.0025)
            ctx.addPath(rounded(frame.insetBy(dx: -rim, dy: -rim), radius + rim)); ctx.strokePath()
        }
        ctx.saveGState(); ctx.addPath(rounded(frame, radius)); ctx.clip(); ctx.draw(shot, in: frame); ctx.restoreGState()

        try NSBitmapImageRep(cgImage: ctx.makeImage()!).representation(using: .png, properties: [:])!
            .write(to: dir.appendingPathComponent("\(n + 1)-\(s.name).png"))
    }
    print(device, shots.count)
}
