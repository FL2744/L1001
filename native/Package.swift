// swift-tools-version: 6.0
import PackageDescription
let package = Package(name: "L1001Native", platforms: [.macOS(.v15)], targets: [
 .executableTarget(name: "L1001", path: "Sources"),
 .testTarget(name: "CredentialTests", dependencies: ["L1001"], path: "NativeTests")
], swiftLanguageModes: [.v5])
