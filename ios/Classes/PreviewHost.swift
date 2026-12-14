import CoreVideo
import Foundation

// Preview host handoff — how a UI package shows the camera preview without
// this module knowing about Flutter, DartNative or any other UI toolkit.
//
// Contract (plain Objective-C runtime, so a UI pod/SwiftPM package needs no
// Swift import of this module and it survives static linking + dead-strip):
//
//   Install, before any camera opens, from the MAIN thread:
//     (NSClassFromString("NitroCameraImpl") as AnyObject)
//         .perform(NSSelectorFromString("setPreviewHost:"), with: host)
//
//   `host` is an NSObject implementing these selectors:
//     - (int64_t)register:(id)source       main thread. Returns the preview id
//                                          (> 0; <= 0 = failure, open throws).
//                                          Retain `source` while registered.
//     - (void)frameAvailable:(int64_t)id   camera frame queue. Never called
//                                          after unregister: for that id.
//     - (void)unregister:(int64_t)id       main thread, after the session has
//                                          stopped delivering frames.
//
//   `source` implements - (CVPixelBufferRef)copyPixelBuffer (+1 retained,
//   NULL before the first frame) — FlutterTexture's only required selector,
//   callable from any thread.
//
// Without an installed host the headless default is used: ids count up from
// 1 and frame notifications are dropped (frame streams/capture still work).

@objc public protocol NitroCameraPreviewSource: AnyObject {
    func copyPixelBuffer() -> Unmanaged<CVPixelBuffer>?
}

@objc public protocol NitroCameraPreviewHost: AnyObject {
    func register(_ source: NitroCameraPreviewSource) -> Int64
    func frameAvailable(_ id: Int64)
    func unregister(_ id: Int64)
}

final class HeadlessPreviewHost: NSObject, NitroCameraPreviewHost {
    private var lastId: Int64 = 0 // main thread only
    func register(_ source: NitroCameraPreviewSource) -> Int64 {
        lastId += 1
        return lastId
    }
    func frameAvailable(_ id: Int64) {}
    func unregister(_ id: Int64) {}
}
