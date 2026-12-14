package dev.shreeman.nitro_camera_dn_ui

import android.view.View
import com.dartnative.DNAndroidPluginProvider
import com.dartnative.DNAppContext
import com.dartnative.DNPluginRegistry
import dev.shreeman.nitro_camera.NitroCameraImpl
import dev.shreeman.nitro_camera.PreviewTextureView
import io.flutter.embedding.engine.plugins.FlutterPlugin
import java.nio.ByteBuffer
import java.nio.ByteOrder
import nitro.nitro_camera_module.NitroCameraJniBridge

/**
 * DartNative preview hosting for nitro_camera: `CameraPreview` widgets become
 * a [PreviewTextureView] bound to their session. Sessions themselves render
 * headless (no Flutter textures under DartNative).
 */
class NitroCameraDnUiPlugin : FlutterPlugin, DNAndroidPluginProvider {

    // Must match lib/src/camera_preview.dart.
    private val viewType by lazy { DNPluginRegistry.claimViewType("dev.shreeman.nitro_camera/preview") }

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        NitroCameraImpl.shared(binding.applicationContext)
        // The activity may already be resumed (its lifecycle callback missed).
        DNAppContext.activity()?.let { NitroCameraJniBridge.onActivityAttached(it) }
        DNPluginRegistry.register(this)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {}

    // Returned directly and parented once: a re-parented TextureView renders black.
    override fun createView(typeIndex: Int): View? =
        if (typeIndex == viewType) DNAppContext.get()?.let { PreviewTextureView(it) } else null

    override fun handleMutation(viewId: Long, eventTag: Int, data: ByteArray) {
        val view = com.dartnative.DNViewRegistry.view(viewId) as? PreviewTextureView ?: return
        if (eventTag == 1 && data.size >= 8) view.sessionId = ByteBuffer.wrap(data).order(ByteOrder.LITTLE_ENDIAN).long
    }

    override fun disposeView(viewId: Long, view: View) {
        (view as? PreviewTextureView)?.dispose()
    }
}
