package dev.shreeman.nitro_camera

import android.content.Context
import android.graphics.SurfaceTexture
import android.view.Surface
import android.view.TextureView

/**
 * A native view showing session [sessionId]'s preview — the body of Flutter's
 * platform view (nitro_camera_flutter_ui) and of DartNative's preview view
 * (nitro_camera_dn_ui). The GL renderer draws into it as a platform surface.
 *
 * TextureView (not SurfaceView) on purpose: Flutter composites TextureView-backed
 * platform views via the Texture Layer (TLHC) path — correct aspect and z-order.
 * A SurfaceView there either falls back to Virtual Display (scaled → slightly
 * squeezed preview) or, under Hybrid Composition, punches through BEHIND the
 * Flutter content (black preview). This mirrors vision-camera's COMPATIBLE mode.
 *
 * vision-camera analogue: android/.../views/HybridPreviewView.kt.
 */
class PreviewTextureView(context: Context) : TextureView(context), TextureView.SurfaceTextureListener {
    private val impl = NitroCameraImpl.shared(context)
    private var surface: Surface? = null

    /** 0 = none. May be set before or after the surface exists. */
    var sessionId: Long = 0
        set(value) {
            if (field == value) return
            detach()
            field = value
            attach()
        }

    init {
        surfaceTextureListener = this
    }

    private fun attach() {
        val s = surface ?: return
        if (sessionId != 0L) impl.attachPlatformView(sessionId, s)
    }

    private fun detach() {
        if (sessionId != 0L) impl.detachPlatformView(sessionId)
    }

    fun dispose() {
        detach()
        surface?.release()
        surface = null
    }

    override fun onSurfaceTextureAvailable(st: SurfaceTexture, width: Int, height: Int) {
        surface = Surface(st)
        attach()
    }

    // Rebind so the EGL surface picks up the NEW size immediately — stale
    // dimensions would cover-crop for the wrong aspect.
    override fun onSurfaceTextureSizeChanged(st: SurfaceTexture, width: Int, height: Int) = attach()

    override fun onSurfaceTextureDestroyed(st: SurfaceTexture): Boolean {
        dispose()
        return true
    }

    override fun onSurfaceTextureUpdated(st: SurfaceTexture) {}
}
