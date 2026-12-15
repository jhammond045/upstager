// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "Upstager",
    platforms: [.macOS(.v14)],
    targets: [
        // Thin Objective-C wrapper around CoreGraphics' private CGVirtualDisplay API.
        .target(
            name: "CGVirtualDisplayBridge",
            linkerSettings: [.linkedFramework("CoreGraphics")]
        ),
        .executableTarget(
            name: "Upstager",
            dependencies: ["CGVirtualDisplayBridge"],
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("ScreenCaptureKit"),
                .linkedFramework("Carbon"),
                .linkedFramework("CoreImage"),
            ]
        ),
    ]
)
