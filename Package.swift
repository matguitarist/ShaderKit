// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ShaderKit",
    defaultLocalization: "en",
    platforms: [.macOS(.v14), .iOS(.v17)],
    products: [
        // Our own picture effects in Metal Shading Language (LCD grid, CRTs, Scale2x), the contract every
        // host follows, their catalogue in English and French, and a renderer for previews and tests.
        .library(name: "ShaderKit", targets: ["ShaderKit"]),
        // The SwiftUI pieces of an Effects settings tab: picker, live preview, sliders. English and French.
        .library(name: "ShaderKitUI", targets: ["ShaderKitUI"]),
    ],
    targets: [
        // .copy keeps the .metal files as text: they're compiled where they run, never by SwiftPM.
        .target(name: "ShaderKit", resources: [.copy("Effects")]),
        .target(name: "ShaderKitUI", dependencies: ["ShaderKit"], resources: [.process("Resources")]),
        .testTarget(name: "ShaderKitTests", dependencies: ["ShaderKit"]),
        .testTarget(name: "ShaderKitUITests", dependencies: ["ShaderKitUI"]),
    ]
)
