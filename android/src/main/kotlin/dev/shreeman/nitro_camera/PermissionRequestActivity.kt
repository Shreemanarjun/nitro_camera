package dev.shreeman.nitro_camera

import android.app.Activity
import android.os.Bundle
import androidx.core.app.ActivityCompat

/**
 * Transparent, host-agnostic host for `requestPermissions`.
 *
 * Running the request from our own Activity gives a real
 * [onRequestPermissionsResult] under both Flutter (plain Activity) and
 * DartNative without relying on a host-specific permission callback or a
 * timing heuristic on the host Activity's pause/resume.
 */
class PermissionRequestActivity : Activity() {
    private var handled = false
    private var token: String? = null
    private var permissions: Array<String> = emptyArray()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (savedInstanceState != null) {
            // The process/activity was recreated; the suspended Dart request
            // is gone with it, so there is nothing to resume.
            handled = true
            finish()
            return
        }
        token = intent.getStringExtra(EXTRA_TOKEN)
        permissions = intent.getStringArrayExtra(EXTRA_PERMISSIONS) ?: emptyArray()
        if (token.isNullOrEmpty() || permissions.isEmpty()) {
            handled = true
            finish()
            return
        }
        window.decorView.post {
            if (!handled && !isFinishing) {
                ActivityCompat.requestPermissions(this, permissions, REQUEST_CODE)
            }
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != REQUEST_CODE || handled) return
        handled = true
        token?.let { NitroCameraImpl.shared(applicationContext).handlePermissionResult(it, grantResults) }
        finish()
    }

    override fun onDestroy() {
        if (!handled) {
            handled = true
            token?.let { NitroCameraImpl.shared(applicationContext).cancelPermissionRequest(it) }
        }
        super.onDestroy()
    }

    companion object {
        const val EXTRA_TOKEN = "dev.shreeman.nitro_camera.PERMISSION_TOKEN"
        const val EXTRA_PERMISSIONS = "dev.shreeman.nitro_camera.PERMISSION_NAMES"
        private const val REQUEST_CODE = 4001
    }
}
