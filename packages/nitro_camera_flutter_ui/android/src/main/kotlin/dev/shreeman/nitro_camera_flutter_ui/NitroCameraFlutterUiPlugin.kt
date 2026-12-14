package dev.shreeman.nitro_camera_flutter_ui

import android.content.Context
import android.graphics.SurfaceTexture
import android.os.Build
import android.view.Surface
import android.view.View
import dev.shreeman.nitro_camera.NitroCameraImpl
import dev.shreeman.nitro_camera.PreviewSurface
import dev.shreeman.nitro_camera.PreviewTextureView
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory
import io.flutter.view.TextureRegistry

/**
 * Flutter preview hosting for nitro_camera: sessions render into Flutter
 * textures (`Texture` widget), and `AndroidView`s of
 * `dev.shreeman.nitro_camera/platform_view` show a [PreviewTextureView].
 */
class NitroCameraFlutterUiPlugin : FlutterPlugin {
    private var host: FlutterPreviewHost? = null

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        val newHost = FlutterPreviewHost(binding.textureRegistry)
        host = newHost
        registerFactory(newHost)
        binding.platformViewRegistry.registerViewFactory(
            "dev.shreeman.nitro_camera/platform_view",
            object : PlatformViewFactory(StandardMessageCodec.INSTANCE) {
                override fun create(context: Context, viewId: Int, args: Any?): PlatformView {
                    val view = PreviewTextureView(context).apply {
                        sessionId = ((args as? Map<*, *>)?.get("textureId") as? Number)?.toLong() ?: 0L
                    }
                    return object : PlatformView {
                        override fun getView(): View = view
                        override fun dispose() = view.dispose()
                    }
                }
            },
        )
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        val current = host ?: return
        host = null
        unregisterFactory(current)
        val previews = current.drainPreviews()
        if (previews.isNotEmpty()) {
            NitroCameraImpl.shared(binding.applicationContext).releasePreviews(previews)
        }
    }

    /**
     * Creates this engine's preview surfaces and remembers them so detaching
     * the engine closes only the sessions it owns (other engines may still be
     * attached in the same process).
     */
    private class FlutterPreviewHost(
        private val textures: TextureRegistry,
    ) : PreviewSurface.Factory {
        private val previews = mutableListOf<PreviewSurface>()

        @Synchronized
        override fun create(): PreviewSurface {
            val surface = createSurface(textures)
            previews.add(surface)
            return surface
        }

        @Synchronized
        fun drainPreviews(): List<PreviewSurface> {
            val out = previews.toList()
            previews.clear()
            return out
        }
    }

    companion object {
        private val factories = ArrayList<PreviewSurface.Factory>()

        private fun registerFactory(factory: PreviewSurface.Factory) {
            synchronized(factories) {
                factories.add(factory)
                NitroCameraImpl.previewSurfaceFactory = factory
            }
        }

        private fun unregisterFactory(factory: PreviewSurface.Factory) {
            synchronized(factories) {
                factories.remove(factory)
                NitroCameraImpl.previewSurfaceFactory = factories.lastOrNull()
                    ?: PreviewSurface.Factory { PreviewSurface.Headless() }
            }
        }

        // Flutter texture ids are handed out from 0, but the openCamera ABI keeps
        // 0 as its "open failed" sentinel (both the Dart controller and the iOS
        // bridge use it). On a cold boot the FIRST registered texture would get
        // id 0 — a perfectly working native session that Dart then misreads as a
        // failure, leaking the session and forcing a retry (the "first open at
        // boot always fails once" bug). Burn the ambiguous id-0 registration once
        // (ids are monotonic and never reused) so real sessions start at 1.
        private fun createSurface(textures: TextureRegistry): PreviewSurface {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                runCatching {
                    var p = textures.createSurfaceProducer()
                    if (p.id() == 0L) p = textures.createSurfaceProducer().also { p.release() }
                    return ProducerSurface(p)
                }
            }
            var e = textures.createSurfaceTexture()
            if (e.id() == 0L) e = textures.createSurfaceTexture().also { e.release() }
            return EntrySurface(e)
        }
    }

    private class ProducerSurface(private val p: TextureRegistry.SurfaceProducer) : PreviewSurface {
        override val id = p.id()
        override val handlesCropAndRotation get() = p.handlesCropAndRotation()
        override val surface: Surface get() = p.surface
        override fun setSize(width: Int, height: Int) = p.setSize(width, height)
        override fun setCallback(callback: PreviewSurface.Callback?) = p.setCallback(callback?.let {
            object : TextureRegistry.SurfaceProducer.Callback {
                override fun onSurfaceAvailable() = it.onSurfaceAvailable()
                override fun onSurfaceCleanup() = it.onSurfaceCleanup()
            }
        })
        override fun release() = p.release()
    }

    /** Pre-Q (no SurfaceProducer). */
    private class EntrySurface(private val e: TextureRegistry.SurfaceTextureEntry) : PreviewSurface {
        override val id = e.id()
        override val handlesCropAndRotation = true
        private val st: SurfaceTexture = e.surfaceTexture()
        override val surface: Surface by lazy { Surface(st) }
        override fun setSize(width: Int, height: Int) = st.setDefaultBufferSize(width, height)
        override fun setCallback(callback: PreviewSurface.Callback?) {}
        override fun release() = e.release()
    }
}
