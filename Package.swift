// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "CutPic",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "CutPic"),
        .testTarget(name: "CutPicTests", dependencies: ["CutPic"]),
    ]
)
