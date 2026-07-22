import AppKit
import Foundation

/// Draws the branded clip card used for Finder thumbnails and as the hero
/// image in the preview panel. Without the RED R3D SDK we cannot decode
/// REDCODE frames, so this renders a slate-style card with the clip's
/// identity instead of a video frame.
enum R3DThumbnailRenderer {
    static let redAccent = NSColor(srgbRed: 0.89, green: 0.11, blue: 0.14, alpha: 1)

    static func draw(in context: CGContext, size: CGSize, info: R3DClipInfo?, fileName: String) {
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        defer { NSGraphicsContext.restoreGraphicsState() }

        let bounds = CGRect(origin: .zero, size: size)
        let scale = size.width / 512

        // Background.
        let gradient = NSGradient(
            starting: NSColor(srgbRed: 0.13, green: 0.13, blue: 0.15, alpha: 1),
            ending: NSColor(srgbRed: 0.05, green: 0.05, blue: 0.06, alpha: 1)
        )
        gradient?.draw(in: bounds, angle: -90)

        // Film-strip perforations along the top and bottom edges.
        NSColor(white: 0, alpha: 0.55).setFill()
        let holeSize = CGSize(width: 18 * scale, height: 12 * scale)
        let step = 34 * scale
        var x = step / 2
        while x + holeSize.width < bounds.width {
            for y in [8 * scale, bounds.height - 8 * scale - holeSize.height] {
                NSBezierPath(
                    roundedRect: CGRect(x: x, y: y, width: holeSize.width, height: holeSize.height),
                    xRadius: 3 * scale, yRadius: 3 * scale
                ).fill()
            }
            x += step
        }

        // Red accent strip on the leading edge.
        redAccent.setFill()
        CGRect(x: 0, y: 0, width: 10 * scale, height: bounds.height).fill()

        // "R3D" badge.
        let badgeFont = NSFont.systemFont(ofSize: 44 * scale, weight: .heavy)
        let badgeText = NSAttributedString(string: "R3D", attributes: [
            .font: badgeFont, .foregroundColor: NSColor.white,
        ])
        let badgeTextSize = badgeText.size()
        let badgeRect = CGRect(
            x: 34 * scale, y: bounds.height - badgeTextSize.height - 44 * scale,
            width: badgeTextSize.width + 28 * scale, height: badgeTextSize.height + 10 * scale
        )
        redAccent.setFill()
        NSBezierPath(roundedRect: badgeRect, xRadius: 8 * scale, yRadius: 8 * scale).fill()
        badgeText.draw(at: CGPoint(x: badgeRect.minX + 14 * scale, y: badgeRect.minY + 5 * scale))

        // Clip identity.
        let nameInfo = R3DFileNameInfo.parse(fileName: fileName)
        let title = nameInfo?.displayName ?? (fileName as NSString).deletingPathExtension
        let titleText = NSAttributedString(string: title, attributes: [
            .font: NSFont.monospacedSystemFont(ofSize: 40 * scale, weight: .semibold),
            .foregroundColor: NSColor.white,
        ])
        titleText.draw(at: CGPoint(x: 36 * scale, y: bounds.height * 0.40))

        // Footer: resolution, frame rate, container version.
        var footerParts: [String] = []
        if let width = info?.width, let height = info?.height { footerParts.append("\(width) × \(height)") }
        if let fps = info?.frameRate { footerParts.append(R3DFormat.frameRate(fps)) }
        footerParts.append(info?.formatVersion.rawValue ?? "REDCODE")
        let footerText = NSAttributedString(string: footerParts.joined(separator: "   "), attributes: [
            .font: NSFont.monospacedSystemFont(ofSize: 22 * scale, weight: .regular),
            .foregroundColor: NSColor(white: 1, alpha: 0.65),
        ])
        footerText.draw(at: CGPoint(x: 36 * scale, y: 34 * scale))
    }

    /// Renders the card to PNG data, used as the hero image in the HTML preview.
    static func pngData(size: CGSize, info: R3DClipInfo?, fileName: String) -> Data? {
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(size.width), pixelsHigh: Int(size.height),
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .calibratedRGB, bytesPerRow: 0, bitsPerPixel: 0
        ), let graphicsContext = NSGraphicsContext(bitmapImageRep: rep) else { return nil }

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = graphicsContext
        draw(in: graphicsContext.cgContext, size: size, info: info, fileName: fileName)
        graphicsContext.flushGraphics()
        NSGraphicsContext.restoreGraphicsState()
        return rep.representation(using: .png, properties: [:])
    }
}
