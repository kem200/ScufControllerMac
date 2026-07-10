// swift-tools-version: 6.0
import PackageDescription

let package = Package(
  name: "ScufControllerMac",
  platforms: [.macOS(.v15)],
  products: [
    .library(name: "ScufCore", targets: ["ScufCore"]),
    .executable(name: "scufctl", targets: ["scufctl"]),
  ],
  targets: [
    .target(
      name: "ScufCore",
      linkerSettings: [
        .linkedFramework("IOKit"),
        .linkedFramework("ApplicationServices"),
      ]
    ),
    .executableTarget(
      name: "scufctl",
      dependencies: ["ScufCore"],
      linkerSettings: [
        .linkedFramework("IOKit"),
        .linkedFramework("ApplicationServices"),
      ]
    ),
    .testTarget(name: "ScufCoreTests", dependencies: ["ScufCore"]),
  ]
)
