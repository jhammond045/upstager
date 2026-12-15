import AppKit
import QuartzCore

/// The Upstager scene drawn with layers: a burgundy backdrop, two tapered spotlight beams
/// from the top corners and a row of footlights. Used quietly behind the viewer cards and
/// brightly in the walkthrough header. Static: nothing here animates.
final class StageArt {
    let layer = CALayer()
    private let backdrop = CAGradientLayer()
    private let beams = [CAGradientLayer(), CAGradientLayer()]
    private let beamMasks = [CAShapeLayer(), CAShapeLayer()]
    private let floorLayer = CAGradientLayer()
    private var lights: [CAShapeLayer] = []
    private let floor: Bool

    /// - beamStrength: opacity of the beams at their source (0–1).
    /// - floor: draw a stage floor with footlights along its edge (the header); otherwise
    ///   the footlights form a low arc under the centre (the viewer cards).
    init(beamStrength: CGFloat, floor: Bool) {
        self.floor = floor
        layer.masksToBounds = true

        let top = floor ? NSColor(srgbRed: 0.33, green: 0.05, blue: 0.11, alpha: 1)
                        : NSColor(srgbRed: 0.15, green: 0.03, blue: 0.06, alpha: 1)
        let bottom = floor ? NSColor(srgbRed: 0.11, green: 0.02, blue: 0.05, alpha: 1)
                           : NSColor(srgbRed: 0.045, green: 0.01, blue: 0.02, alpha: 1)
        backdrop.colors = [top.cgColor, bottom.cgColor]
        backdrop.startPoint = CGPoint(x: 0.5, y: 1)
        backdrop.endPoint = CGPoint(x: 0.5, y: 0)
        layer.addSublayer(backdrop)

        let warm = NSColor(srgbRed: 1, green: 0.93, blue: 0.76, alpha: 1)
        for (beam, mask) in zip(beams, beamMasks) {
            beam.colors = [warm.withAlphaComponent(beamStrength).cgColor,
                           warm.withAlphaComponent(beamStrength * 0.3).cgColor]
            beam.startPoint = CGPoint(x: 0.5, y: 1)
            beam.endPoint = CGPoint(x: 0.5, y: 0)
            beam.mask = mask
            layer.addSublayer(beam)
        }

        if floor {
            floorLayer.colors = [NSColor(srgbRed: 0.62, green: 0.32, blue: 0.13, alpha: 1).cgColor,
                                 NSColor(srgbRed: 0.36, green: 0.16, blue: 0.06, alpha: 1).cgColor]
            floorLayer.startPoint = CGPoint(x: 0.5, y: 1)
            floorLayer.endPoint = CGPoint(x: 0.5, y: 0)
            layer.addSublayer(floorLayer)
        }

        let count = floor ? 9 : 7
        for _ in 0..<count {
            let light = CAShapeLayer()
            light.fillColor = NSColor(srgbRed: 1, green: 0.86, blue: 0.55, alpha: floor ? 1 : 0.55).cgColor
            light.shadowColor = NSColor(srgbRed: 1, green: 0.7, blue: 0.3, alpha: 1).cgColor
            light.shadowOpacity = floor ? 0.9 : 0.5
            light.shadowOffset = .zero
            lights.append(light)
            layer.addSublayer(light)
        }
    }

    func layout(in b: CGRect) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.frame = b
        let bounds = CGRect(origin: .zero, size: b.size)
        let (w, h) = (bounds.width, bounds.height)
        backdrop.frame = bounds

        // Beams: narrow at the top corners, wide where they land.
        let land = floor ? h * 0.2 : h * 0.3
        let shapes: [[CGPoint]] = [
            [CGPoint(x: w * 0.05, y: h), CGPoint(x: w * 0.11, y: h),
             CGPoint(x: w * 0.57, y: land), CGPoint(x: w * 0.31, y: land)],
            [CGPoint(x: w * 0.95, y: h), CGPoint(x: w * 0.89, y: h),
             CGPoint(x: w * 0.43, y: land), CGPoint(x: w * 0.69, y: land)],
        ]
        for (i, points) in shapes.enumerated() {
            beams[i].frame = bounds
            let path = CGMutablePath()
            path.addLines(between: points)
            path.closeSubpath()
            beamMasks[i].frame = bounds
            beamMasks[i].path = path
        }

        let r = max(1.5, min(w, h) * (floor ? 0.018 : 0.008))
        if floor {
            let floorHeight = h * 0.2
            floorLayer.frame = CGRect(x: 0, y: 0, width: w, height: floorHeight)
            let y = floorHeight * 0.45
            for (i, light) in lights.enumerated() {
                let x = w * (0.1 + 0.8 * CGFloat(i) / CGFloat(lights.count - 1))
                place(light, at: CGPoint(x: x, y: y), radius: r)
            }
        } else {
            // A gentle arc under the centred title.
            let span = w * 0.22
            let baseY = h * 0.5 - max(h * 0.09, 14)
            for (i, light) in lights.enumerated() {
                let t = CGFloat(i) / CGFloat(lights.count - 1) * 2 - 1  // -1…1
                let x = w / 2 + t * span
                let y = baseY + (1 - t * t) * h * 0.018
                place(light, at: CGPoint(x: x, y: y), radius: r)
            }
        }
        CATransaction.commit()
    }

    private func place(_ light: CAShapeLayer, at point: CGPoint, radius r: CGFloat) {
        light.frame = CGRect(x: point.x - r, y: point.y - r, width: r * 2, height: r * 2)
        light.path = CGPath(ellipseIn: CGRect(x: 0, y: 0, width: r * 2, height: r * 2), transform: nil)
        light.shadowRadius = r * 2.5
    }
}

/// An NSView hosting a bright StageArt, for the walkthrough header.
final class StageArtView: NSView {
    private let art = StageArt(beamStrength: 0.5, floor: true)

    override init(frame: NSRect) {
        super.init(frame: frame)
        layer = CALayer()
        wantsLayer = true
        layer?.addSublayer(art.layer)
        setAccessibilityElement(false)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func layout() {
        super.layout()
        art.layout(in: bounds)
    }
}
