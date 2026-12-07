// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "MacFanBar",
    platforms: [.macOS(.v13)],
    products: [.executable(name: "MacFanBar", targets: ["MacFanBar"])],
    targets: [
        .target(name: "SMCBridge", linkerSettings: [
            .linkedFramework("IOKit"), .linkedFramework("CoreFoundation")
        ]),
        .executableTarget(name: "MacFanBar", dependencies: ["SMCBridge"], linkerSettings: [
            .linkedFramework("ServiceManagement")
        ])
    ],
    swiftLanguageModes: [.v5]
)
