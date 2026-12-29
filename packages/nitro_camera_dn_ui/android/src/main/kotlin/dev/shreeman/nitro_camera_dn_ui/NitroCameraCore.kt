package dev.shreeman.nitro_camera_dn_ui

import android.app.Activity
import android.content.Context
import android.util.Log
import android.view.View

/**
 * Runtime bridge to the `nitro_camera` core plugin.
 *
 * The two plugins ship as separate DartNative artifacts, so this module must
 * compile without `nitro_camera` on its Gradle classpath; the core classes are
 * resolved from the app at runtime (mirrors the dlsym bridge on iOS).
 */
internal object NitroCameraCore {
    private const val TAG = "NitroCameraDnUi"
    private const val PLUGIN = "dev.shreeman.nitro_camera.NitroCameraPlugin"
    private const val IMPL = "dev.shreeman.nitro_camera.NitroCameraImpl"
    private const val VIEW = "dev.shreeman.nitro_camera.PreviewTextureView"
    private const val JNI_BRIDGE = "nitro.nitro_camera_module.NitroCameraJniBridge"

    fun attach(context: Context) {
        try {
            Class.forName(PLUGIN)
            Class.forName(IMPL).getMethod("shared", Context::class.java).invoke(null, context)
            val activity = com.dartnative.DNAppContext.activity() ?: return
            val bridgeClass = Class.forName(JNI_BRIDGE)
            val bridge = bridgeClass.getField("INSTANCE").get(null)
            bridgeClass.getMethod("onActivityAttached", Activity::class.java).invoke(bridge, activity)
        } catch (t: Throwable) {
            Log.w(TAG, "nitro_camera core unavailable: ${t.message}")
        }
    }

    fun createView(context: Context): View? = try {
        Class.forName(VIEW).getConstructor(Context::class.java).newInstance(context) as View
    } catch (t: Throwable) {
        Log.w(TAG, "cannot create preview view: ${t.message}")
        null
    }

    fun setSession(view: View, sessionId: Long) {
        try {
            view.javaClass.getMethod("setSessionId", java.lang.Long.TYPE).invoke(view, sessionId)
        } catch (t: Throwable) {
            Log.w(TAG, "cannot bind preview session: ${t.message}")
        }
    }

    fun dispose(view: View) {
        try {
            view.javaClass.getMethod("dispose").invoke(view)
        } catch (t: Throwable) {
            Log.w(TAG, "cannot dispose preview view: ${t.message}")
        }
    }
}
