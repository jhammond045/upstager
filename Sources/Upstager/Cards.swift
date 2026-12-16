import AppKit

/// What viewers see when there's no window on stage: the "Starting" card before anything
/// goes live, and the "Hidden" card whenever the stage is covered.
struct CardStyle: Codable, Equatable {
    enum Background: String, Codable, CaseIterable {
        case stage, color, image
        var title: String {
            switch self {
            case .stage: return "Stage"
            case .color: return "Solid Colour"
            case .image: return "Image"
            }
        }
    }

    enum Kind: String, CaseIterable {
        case starting, hidden
        var title: String { self == .starting ? "Starting" : "Hidden" }
    }

    static let defaultStartingTitle = "Starting soon"
    static let defaultHiddenTitle = "Back in a moment"

    var startingTitle = Self.defaultStartingTitle
    var startingSubtitle = ""
    var hiddenTitle = Self.defaultHiddenTitle
    var hiddenSubtitle = ""
    var background: Background = .stage
    /// "#RRGGBB"
    var color = "#1C1C22"
    /// A copy in Application Support, so moving the original doesn't break the card.
    var imagePath: String?

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = CardStyle()
        startingTitle = try c.decodeIfPresent(String.self, forKey: .startingTitle) ?? d.startingTitle
        startingSubtitle = try c.decodeIfPresent(String.self, forKey: .startingSubtitle) ?? d.startingSubtitle
        hiddenTitle = try c.decodeIfPresent(String.self, forKey: .hiddenTitle) ?? d.hiddenTitle
        hiddenSubtitle = try c.decodeIfPresent(String.self, forKey: .hiddenSubtitle) ?? d.hiddenSubtitle
        background = try c.decodeIfPresent(Background.self, forKey: .background) ?? d.background
        color = try c.decodeIfPresent(String.self, forKey: .color) ?? d.color
        imagePath = try c.decodeIfPresent(String.self, forKey: .imagePath)
    }

    func title(_ kind: Kind) -> String { kind == .starting ? startingTitle : hiddenTitle }
    func subtitle(_ kind: Kind) -> String { kind == .starting ? startingSubtitle : hiddenSubtitle }

    var nsColor: NSColor { NSColor(hex: color) ?? .black }

    /// Light text unless the solid colour is light.
    var textIsDark: Bool {
        guard background == .color, let c = nsColor.usingColorSpace(.sRGB) else { return false }
        let luma = 0.2126 * c.redComponent + 0.7152 * c.greenComponent + 0.0722 * c.blueComponent
        return luma > 0.6
    }

    func loadImage() -> CGImage? {
        guard background == .image, let imagePath, let image = NSImage(contentsOfFile: imagePath) else { return nil }
        return image.cgImage(forProposedRect: nil, context: nil, hints: nil)
    }

    static var supportFolder: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let url = base.appendingPathComponent("Upstager", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true,
                                                 attributes: [.posixPermissions: 0o700])
        return url
    }

    /// Copies an image into Application Support and returns the copy's path.
    static func importImage(from path: String) throws -> String {
        let source = URL(fileURLWithPath: (path as NSString).expandingTildeInPath)
        guard NSImage(contentsOf: source) != nil else {
            throw ControlError("Not an image Upstager can read: \(source.path)")
        }
        let folder = supportFolder
        // A new name each time, so views holding the old image don't see it change.
        for old in (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? [] where old.hasPrefix("card-background") {
            try? FileManager.default.removeItem(at: folder.appendingPathComponent(old))
        }
        let ext = source.pathExtension.isEmpty ? "png" : source.pathExtension.lowercased()
        let dest = folder.appendingPathComponent("card-background-\(UUID().uuidString.prefix(6)).\(ext)")
        try FileManager.default.copyItem(at: source, to: dest)
        return dest.path
    }
}

extension NSColor {
    convenience init?(hex: String) {
        var s = hex.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("#") { s.removeFirst() }
        if s.count == 3 { s = s.map { "\($0)\($0)" }.joined() }
        guard s.count == 6, let v = UInt32(s, radix: 16) else { return nil }
        self.init(srgbRed: CGFloat((v >> 16) & 0xFF) / 255, green: CGFloat((v >> 8) & 0xFF) / 255,
                  blue: CGFloat(v & 0xFF) / 255, alpha: 1)
    }

    var hexString: String {
        guard let c = usingColorSpace(.sRGB) else { return "#000000" }
        func byte(_ x: CGFloat) -> Int { Int((max(0, min(1, x)) * 255).rounded()) }
        return String(format: "#%02X%02X%02X", byte(c.redComponent), byte(c.greenComponent), byte(c.blueComponent))
    }
}
