import UIKit
import AVFoundation
import CoreMedia
import CoreVideo
import QuartzCore

// DartNative preview hosting for nitro_camera (iOS).
//
// Self-registers through @_cdecl + dlsym, per the DartNative plugin guide:
// the pod ships the provider, the app touches nothing. Two jobs:
//   1. Register the DNPluginProvider that turns CameraPreview widgets into a
//      PreviewView bound to a session id.
//   2. Install a preview host into the nitro_camera core (contract:
//      nitro_camera ios/Classes/PreviewHost.swift) before any camera opens.
//      The core pushes frame notifications; this host pulls the latest
//      CVPixelBuffer from the source and hands it to every bound view.

private func dnCameraLog(_ msg: String) {
    NSLog("nitro_camera_dn_ui: %@", msg)
}

// Must match lib/src/camera_preview.dart.
private let kNitroPreviewTypeKey = "dev.shreeman.nitro_camera/preview"
private let kEventSession: Int32 = 1

private let kNitroPreviewTypeIndex: Int32 = {
    typealias ClaimFn = @convention(c) (UnsafePointer<CChar>?) -> Int32
    guard let sym = dlsym(dlopen(nil, RTLD_NOLOAD), "DNViewTypeClaim") else {
        dnCameraLog("dlsym DNViewTypeClaim FAILED")
        return -1
    }
    return kNitroPreviewTypeKey.withCString { unsafeBitCast(sym, to: ClaimFn.self)($0) }
}()

// MARK: - Core preview host

/// Calls `copyPixelBuffer` on a core `FrameOutput`. Invoked through the
/// Objective-C runtime so this pod needs no Swift import of nitro_camera.
private typealias CopyPixelBufferFn = @convention(c) (AnyObject, Selector) -> Unmanaged<CVPixelBuffer>?

private final class DnPreviewHost: NSObject {
    private let lock = NSLock()
    private var nextId: Int64 = 0
    private var nextObserverId = 0
    private var sources: [Int64: AnyObject] = [:]
    private var observers: [Int64: [(id: Int, callback: (CVPixelBuffer) -> Void)]] = [:]

    @objc func register(_ source: AnyObject) -> Int64 {
        lock.lock()
        nextId += 1
        let id = nextId
        sources[id] = source
        lock.unlock()
        return id
    }

    @objc func frameAvailable(_ id: Int64) {
        lock.lock()
        let source = sources[id]
        let callbacks = observers[id]?.map(\.callback) ?? []
        lock.unlock()
        guard let source, !callbacks.isEmpty else { return }
        let sel = NSSelectorFromString("copyPixelBuffer")
        guard let method = class_getInstanceMethod(type(of: source), sel) else { return }
        let imp = unsafeBitCast(method_getImplementation(method), to: CopyPixelBufferFn.self)
        guard let buffer = imp(source, sel)?.takeRetainedValue() else { return }
        for callback in callbacks { callback(buffer) }
    }

    @objc func unregister(_ id: Int64) {
        lock.lock()
        sources.removeValue(forKey: id)
        observers.removeValue(forKey: id)
        lock.unlock()
    }

    /// Registers [callback] for frames of [id]; returns a dispose token.
    func addObserver(_ id: Int64, _ callback: @escaping (CVPixelBuffer) -> Void) -> () -> Void {
        lock.lock()
        nextObserverId += 1
        let tokenId = nextObserverId
        observers[id, default: []].append((id: tokenId, callback: callback))
        lock.unlock()
        return { [weak self] in
            guard let self else { return }
            self.lock.lock()
            if var list = self.observers[id] {
                list.removeAll { $0.id == tokenId }
                self.observers[id] = list.isEmpty ? nil : list
            }
            self.lock.unlock()
        }
    }
}

private let dnPreviewHost = DnPreviewHost()

// MARK: - Native preview view

private final class NitroCameraPreviewView: UIView {
    private let displayLayer = AVSampleBufferDisplayLayer()
    private var sessionId: Int64 = 0
    private var removeObserver: (() -> Void)?

    private let pendingLock = NSLock()
    private var pendingBuffer: CVPixelBuffer?
    private var displayScheduled = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .black
        clipsToBounds = true
        displayLayer.videoGravity = .resizeAspectFill
        layer.addSublayer(displayLayer)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        removeObserver?()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        displayLayer.frame = bounds
        CATransaction.commit()
    }

    func bind(sessionId: Int64) {
        guard sessionId != self.sessionId else { return }
        self.sessionId = sessionId
        removeObserver?()
        removeObserver = nil
        pendingLock.lock()
        pendingBuffer = nil
        pendingLock.unlock()
        displayLayer.flush()
        guard sessionId > 0 else { return }
        removeObserver = dnPreviewHost.addObserver(sessionId) { [weak self] buffer in
            self?.offer(buffer)
        }
    }

    /// Camera frame queue: keep only the latest frame and coalesce main-queue
    /// delivery, so a slow composite never builds a backlog of stale frames.
    private func offer(_ buffer: CVPixelBuffer) {
        pendingLock.lock()
        pendingBuffer = buffer
        let shouldSchedule = !displayScheduled
        displayScheduled = true
        pendingLock.unlock()
        guard shouldSchedule else { return }
        DispatchQueue.main.async { [weak self] in
            self?.drainPending()
        }
    }

    private func drainPending() {
        pendingLock.lock()
        let buffer = pendingBuffer
        pendingBuffer = nil
        displayScheduled = false
        pendingLock.unlock()
        guard let buffer else { return }
        enqueue(buffer)
    }

    private func enqueue(_ buffer: CVPixelBuffer) {
        if displayLayer.status == .failed { displayLayer.flush() }
        var format: CMVideoFormatDescription?
        guard CMVideoFormatDescriptionCreateForImageBuffer(
            allocator: kCFAllocatorDefault,
            imageBuffer: buffer,
            formatDescriptionOut: &format
        ) == noErr, let format else { return }
        var timing = CMSampleTimingInfo(
            duration: .invalid,
            presentationTimeStamp: CMClockGetTime(CMClockGetHostTimeClock()),
            decodeTimeStamp: .invalid
        )
        var sample: CMSampleBuffer?
        guard CMSampleBufferCreateReadyWithImageBuffer(
            allocator: kCFAllocatorDefault,
            imageBuffer: buffer,
            formatDescription: format,
            sampleTiming: &timing,
            sampleBufferOut: &sample
        ) == noErr, let sample else { return }
        let attachments = [kCMSampleAttachmentKey_DisplayImmediately: kCFBooleanTrue!] as CFDictionary
        CMSetAttachments(sample, attachments: attachments, attachmentMode: kCMAttachmentMode_ShouldNotPropagate)
        displayLayer.enqueue(sample)
    }
}

// MARK: - DNPluginProvider C bridge

private let dnCreateView: @convention(c) (Int32) -> Int64 = { typeIndex in
    guard typeIndex == kNitroPreviewTypeIndex else { return 0 }
    let view = NitroCameraPreviewView(frame: .zero)
    return Int64(Int(bitPattern: Unmanaged.passRetained(view).toOpaque()))
}

private typealias GetViewFn = @convention(c) (Int64) -> Int64
private let dnGetView: GetViewFn? = {
    guard let sym = dlsym(dlopen(nil, RTLD_NOLOAD), "DNViewRegistryGetView") else { return nil }
    return unsafeBitCast(sym, to: GetViewFn.self)
}()

private func dnViewFor(_ id: Int64) -> UIView? {
    guard let fn = dnGetView else { return nil }
    let pointer = fn(id)
    guard pointer != 0, let raw = UnsafeRawPointer(bitPattern: Int(pointer)) else { return nil }
    return Unmanaged<UIView>.fromOpaque(raw).takeUnretainedValue()
}

private let dnHandleMutation: @convention(c)
    (Int64, Int32, UnsafePointer<UInt8>?, Int32) -> Void =
{ viewId, eventTag, dataPtr, dataLen in
    guard let view = dnViewFor(viewId) as? NitroCameraPreviewView else { return }
    guard eventTag == kEventSession, let dataPtr, dataLen >= 8 else {
        dnCameraLog("unknown eventTag=\(eventTag) len=\(dataLen)")
        return
    }
    var bits: UInt64 = 0
    for i in 0..<8 {
        bits |= UInt64(dataPtr[i]) << UInt64(i * 8)
    }
    let sessionId = Int64(bitPattern: bits)
    if Thread.isMainThread {
        view.bind(sessionId: sessionId)
    } else {
        DispatchQueue.main.async { view.bind(sessionId: sessionId) }
    }
}

private var dnProviderRegistered = false

@_cdecl("NitroCameraDnUiRegisterProvider")
public func NitroCameraDnUiRegisterProvider() {
    if dnProviderRegistered { return }
    dnProviderRegistered = true

    // Install the preview host into the core before any camera opens.
    if let core = NSClassFromString("NitroCameraImpl") as AnyObject? {
        _ = core.perform(NSSelectorFromString("setPreviewHost:"), with: dnPreviewHost)
    } else {
        dnCameraLog("nitro_camera core not linked; previews disabled")
    }

    guard let sym = dlsym(dlopen(nil, RTLD_NOLOAD), "DNRegisterPluginProvider") else {
        dnCameraLog("dlsym DNRegisterPluginProvider FAILED — is dartnative_ios linked?")
        return
    }
    typealias RegisterFn = @convention(c) (Int64, Int64) -> Void
    let register = unsafeBitCast(sym, to: RegisterFn.self)
    register(
        unsafeBitCast(dnCreateView as @convention(c) (Int32) -> Int64, to: Int64.self),
        unsafeBitCast(dnHandleMutation as @convention(c)
            (Int64, Int32, UnsafePointer<UInt8>?, Int32) -> Void, to: Int64.self)
    )
}
