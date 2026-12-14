import Flutter

/// Shows nitro_camera previews as Flutter textures by installing a preview
/// host into the core (contract: nitro_camera ios/Classes/PreviewHost.swift).
/// Reached through the ObjC runtime, so no Swift import of the core is needed.
public final class NitroCameraFlutterUiPlugin: NSObject, FlutterPlugin {
    public static func register(with registrar: FlutterPluginRegistrar) {
        guard let core = NSClassFromString("NitroCameraImpl") as AnyObject? else {
            NSLog("nitro_camera_flutter_ui: nitro_camera core not linked; previews disabled")
            return
        }
        _ = core.perform(NSSelectorFromString("setPreviewHost:"),
                         with: TexturePreviewHost(registry: registrar.textures()))
    }
}

/// Core preview sources implement exactly FlutterTexture's only required
/// selector (`copyPixelBuffer`), so they are registered as textures directly.
private final class TexturePreviewHost: NSObject {
    private weak var registry: FlutterTextureRegistry?

    init(registry: FlutterTextureRegistry) { self.registry = registry }

    /// Main thread. Flutter's iOS registry hands out id 0 for the FIRST
    /// texture, but 0 is the Dart-side "open failed" sentinel — returning it
    /// makes every first open look failed and the retry leaks that session.
    /// Burn id 0 and take a fresh, non-zero id.
    @objc func register(_ source: FlutterTexture) -> Int64 {
        guard let registry else { return 0 }
        var id = registry.register(source)
        if id == 0 {
            registry.unregisterTexture(0)
            id = registry.register(source)
        }
        return id
    }

    /// Camera frame queue; the core never signals an unregistered id.
    @objc func frameAvailable(_ id: Int64) { registry?.textureFrameAvailable(id) }

    /// Main thread — FlutterTextureRegistry must be mutated on the platform thread.
    @objc func unregister(_ id: Int64) { registry?.unregisterTexture(id) }
}
