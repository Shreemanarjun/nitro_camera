// swift-tools-version: 5.9
import PackageDescription

let package = Package(
  name: "nitro_camera_flutter_ui",
  platforms: [.iOS("13.0")],
  products: [
    .library(name: "nitro-camera-flutter-ui", targets: ["nitro_camera_flutter_ui"])
  ],
  dependencies: [
    .package(name: "FlutterFramework", path: "../FlutterFramework")
  ],
  targets: [
    .target(
      name: "nitro_camera_flutter_ui",
      dependencies: [
        .product(name: "FlutterFramework", package: "FlutterFramework")
      ]
    )
  ]
)
