import AppKit

/// How a live window sits on the stage: an optional margin, rounded corners and a drop
/// shadow, over a background of black, a colour, a gradient or an image.
struct StageLook: Codable, Equatable {
    enum Background: String, Codable, CaseIterable {
        case black, color, gradient, image
        var title: String {
            switch self {
            case .black: return "Black"
            case .color: return "Solid Colour"
            case .gradient: return "Gradient"
            case .image: return "Image"
            }
        }
    }

    /// Space around the window, in percent of the stage's shorter side (0–30).
    var margin: Double = 0
    var shadow = false
    /// Corner radius in stage points (0–40).
    var cornerRadius: Double = 0
    var background: Background = .black
    var color = "#20232A"
    var gradientStart = "#1E1B4B"
    var gradientEnd = "#0E7490"
    /// Degrees: 0 runs left to right, 90 bottom to top.
    var gradientAngle: Double = 135
    var imagePath: String?

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = StageLook()
        margin = try c.decodeIfPresent(Double.self, forKey: .margin) ?? d.margin
        shadow = try c.decodeIfPresent(Bool.self, forKey: .shadow) ?? d.shadow
        cornerRadius = try c.decodeIfPresent(Double.self, forKey: .cornerRadius) ?? d.cornerRadius
        background = try c.decodeIfPresent(Background.self, forKey: .background) ?? d.background
        color = try c.decodeIfPresent(String.self, forKey: .color) ?? d.color
        gradientStart = try c.decodeIfPresent(String.self, forKey: .gradientStart) ?? d.gradientStart
        gradientEnd = try c.decodeIfPresent(String.self, forKey: .gradientEnd) ?? d.gradientEnd
        gradientAngle = try c.decodeIfPresent(Double.self, forKey: .gradientAngle) ?? d.gradientAngle
        imagePath = try c.decodeIfPresent(String.self, forKey: .imagePath)
    }

    /// The plain look: the window fills the stage over black.
    var isPlain: Bool { margin == 0 && !shadow && cornerRadius == 0 && background == .black }

    func loadImage() -> CGImage? {
        guard background == .image, let imagePath, let image = NSImage(contentsOfFile: imagePath) else { return nil }
        return image.cgImage(forProposedRect: nil, context: nil, hints: nil)
    }

    /// Start and end points for CAGradientLayer (unit square, origin bottom left).
    var gradientPoints: (CGPoint, CGPoint) {
        let r = gradientAngle * .pi / 180
        let dx = cos(r) / 2, dy = sin(r) / 2
        return (CGPoint(x: 0.5 - dx, y: 0.5 - dy), CGPoint(x: 0.5 + dx, y: 0.5 + dy))
    }

    /// Copies a background image into Application Support and returns the copy's path.
    static func importImage(from path: String) throws -> String {
        let source = URL(fileURLWithPath: (path as NSString).expandingTildeInPath)
        guard NSImage(contentsOf: source) != nil else {
            throw ControlError("Not an image Upstager can read: \(source.path)")
        }
        let folder = CardStyle.supportFolder
        for old in (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? [] where old.hasPrefix("stage-background") {
            try? FileManager.default.removeItem(at: folder.appendingPathComponent(old))
        }
        let ext = source.pathExtension.isEmpty ? "png" : source.pathExtension.lowercased()
        let dest = folder.appendingPathComponent("stage-background-\(UUID().uuidString.prefix(6)).\(ext)")
        try FileManager.default.copyItem(at: source, to: dest)
        return dest.path
    }

    /// A stand-in window for previews: a light app window with a title bar and text lines.
    static func sampleWindow() -> CGImage? {
        let w = 1200, h = 760
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        func fill(_ hex: String, _ rect: CGRect, radius: CGFloat = 0) {
            ctx.setFillColor((NSColor(hex: hex) ?? .gray).cgColor)
            ctx.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
            ctx.fillPath()
        }
        fill("#FAFAFB", CGRect(x: 0, y: 0, width: w, height: h))
        fill("#E9E9EE", CGRect(x: 0, y: h - 64, width: w, height: 64))
        for (i, c) in ["#FF5F57", "#FEBC2E", "#28C840"].enumerated() {
            fill(c, CGRect(x: 26 + i * 34, y: h - 42, width: 20, height: 20), radius: 10)
        }
        fill("#F0F0F4", CGRect(x: 0, y: 0, width: 260, height: h - 64))
        for i in 0..<9 { fill("#D6D6DE", CGRect(x: 32, y: h - 120 - i * 52, width: 180 - (i % 3) * 30, height: 18), radius: 9) }
        fill("#3B3B48", CGRect(x: 320, y: h - 150, width: 520, height: 40), radius: 10)
        for i in 0..<8 { fill("#C9C9D3", CGRect(x: 320, y: h - 230 - i * 50, width: 800 - (i % 4) * 110, height: 18), radius: 9) }
        fill("#6E56CF", CGRect(x: 320, y: 60, width: 200, height: 56), radius: 14)
        return ctx.makeImage()
    }
}
