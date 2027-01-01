// swift-tools-version: 6.0
import PackageDescription
let package = Package(name: "piloto", platforms: [.macOS("26.0")],
  targets: [.target(name: "AirCore", exclude: ["LICENSE", "LEIA-ME.md"]),
            .target(name: "Nucleo", swiftSettings: [.swiftLanguageMode(.v5)]),
            .executableTarget(name: "janela", swiftSettings: [.swiftLanguageMode(.v5)]),
            .executableTarget(name: "piloto", dependencies: ["Nucleo", "AirCore"], swiftSettings: [.swiftLanguageMode(.v5)])])
