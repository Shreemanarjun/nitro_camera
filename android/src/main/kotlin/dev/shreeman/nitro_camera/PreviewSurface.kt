package dev.shreeman.nitro_camera

import android.graphics.PixelFormat
import android.media.ImageReader
import android.os.Handler
import android.os.HandlerThread
import android.view.Surface
import java.util.concurrent.atomic.AtomicLong

/**
 * The session's main preview target, supplied by the UI host: a Flutter
 * texture (nitro_camera_flutter_ui), or [Headless] when no host renders one
 * (DartNative, or the core alone — views then attach through
 * [NitroCameraImpl.attachPlatformView]). All calls happen on the main thread.
 *
 * [id] is the session id handed back to Dart by `openCamera`; never 0 (0 is the
 * "open failed" sentinel).
 */
interface PreviewSurface {
    val id: Long

    /** false = an ImageReader-backed target that leaves crop + rotation to us,
     *  which is what allows a direct (no-GL) preview. */
    val handlesCropAndRotation: Boolean

    val surface: Surface

    fun setSize(width: Int, height: Int)

    /** Host-driven surface recreation (rotation, backgrounding). */
    fun setCallback(callback: Callback?)

    fun release()

    interface Callback {
        fun onSurfaceAvailable()
        fun onSurfaceCleanup()
    }

    fun interface Factory {
        fun create(): PreviewSurface
    }

    /** A sink nobody displays: the GL renderer still needs a main EGL target. */
    // ponytail: renders + drops one hidden frame per preview frame; teach
    // NitraRenderer to run without a main surface if that GPU cost matters.
    class Headless : PreviewSurface {
        override val id = nextId.getAndIncrement()
        override val handlesCropAndRotation = true
        private var size = 1 to 1
        private var reader: ImageReader? = null

        override val surface: Surface
            get() = (reader ?: ImageReader.newInstance(size.first, size.second, PixelFormat.RGBA_8888, 2).also {
                it.setOnImageAvailableListener({ r -> r.acquireLatestImage()?.close() }, drain)
                reader = it
            }).surface

        override fun setSize(width: Int, height: Int) {
            if (size == width to height) return
            size = width to height
            reader?.close()
            reader = null
        }

        override fun setCallback(callback: Callback?) {}

        override fun release() {
            reader?.close()
            reader = null
        }

        private companion object {
            val nextId = AtomicLong(1)
            val drain = Handler(HandlerThread("NitroHeadlessPreview").apply { start() }.looper)
        }
    }
}
