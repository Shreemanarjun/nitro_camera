// swift-tools-version: 5.9
import PackageDescription

let package = Package(
  name: "nitro_camera",
  platforms: [.iOS(.v13)],
  products: [
    .library(name: "nitro-camera", targets: ["nitro_camera"])
  ],
  targets: [
    .target(
      name: "NitroCameraCpp",
      path: "Sources/NitroCameraCpp",
      publicHeadersPath: "include",
      cxxSettings: [
        .headerSearchPath("include"),
        .unsafeFlags(["-std=c++17"])
      ]
    ),
    .target(
      name: "nitro_camera",
      // No FlutterFramework dependency: the core also runs under DartNative. Preview
      // display is a host installed at runtime (Classes/PreviewHost.swift).
      dependencies: ["NitroCameraCpp"],
      path: "Sources/NitroCamera"
    )
  ]
)
