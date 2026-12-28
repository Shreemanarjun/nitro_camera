package dev.shreeman.nitro_camera

import io.flutter.embedding.engine.plugins.FlutterPlugin
import nitro.nitro_camera_module.NitroCameraJniBridge

/**
 * Engine-attach entry point — loads the native library (firing JNI_OnLoad) and
 * registers the shared [NitroCameraImpl] with the Nitro bridge. Uses only the
 * FlutterPlugin surface DartNative's embedding also provides, so the same
 * class registers the camera under Flutter and DartNative. Preview hosting
 * lives in the UI packages.
 *
 * vision-camera analogue: android/.../VisionCameraPackage.kt.
 */
class NitroCameraPlugin : FlutterPlugin {

    companion object {
        init { System.loadLibrary("nitro_camera") }
    }

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        NitroCameraJniBridge.registerFactory({ NitroCameraImpl.shared(binding.applicationContext) }, binding.applicationContext)
        NitroCameraImpl.shared(binding.applicationContext)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {}
}
