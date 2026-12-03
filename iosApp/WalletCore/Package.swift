// swift-tools-version: 6.1
import PackageDescription
let package = Package(
    name: "WalletCore", platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "WalletCore", targets: ["WalletCore"])],
    dependencies: [.package(url: "https://github.com/21-DOT-DEV/swift-secp256k1", exact: "0.25.1")],
    targets: [
        .target(name: "WalletCore", dependencies: [.product(name: "P256K", package: "swift-secp256k1")], resources: [.process("Resources")]),
        .testTarget(name: "WalletCoreTests", dependencies: ["WalletCore"])
    ]
)
