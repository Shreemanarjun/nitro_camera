package dev.shreeman.nitro_camera

import android.Manifest
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.hardware.camera2.CameraCharacteristics
import android.hardware.camera2.CameraManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.util.Log
import android.view.Surface
import androidx.core.content.ContextCompat
import dev.shreeman.nitro_camera.core.CameraDeviceDetails
import dev.shreeman.nitro_camera.extensions.cameraErrorMessage
import dev.shreeman.nitro_camera.outputs.VideoOutput
import dev.shreeman.nitro_camera.session.CameraSession
import dev.shreeman.nitro_camera.utils.DirectFlow
import kotlinx.coroutines.*
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import nitro.nitro_camera_module.*
import org.json.JSONArray
import org.json.JSONObject
import android.app.Activity
import android.app.Application
import android.os.Bundle
import java.util.Collections
import java.util.IdentityHashMap
import java.util.UUID
import java.util.concurrent.ConcurrentHashMap
import kotlin.coroutines.resume

/**
 * The generated-spec facade: permissions, the device list, the SERIAL camera
 * queue (open/close ordering), hot-plug + physical-orientation observers, and
 * per-texture delegation into [CameraSession]. This class's package/name are
 * part of the plugin ABI (registered with the Nitro bridge) and must not move.
 *
 * vision-camera analogue: android/.../hybrids/HybridCameraSession.kt (their
 * generated-spec facade over session/ActiveCameraSession*).
 */
class NitroCameraImpl private constructor(
    private val context: Context,
) : HybridNitroCameraSpec, Application.ActivityLifecycleCallbacks {

    // Host-agnostic (Flutter or DartNative): the host activity is tracked from
    // the Application's lifecycle callbacks and fed to NitroCameraJniBridge,
    // which backs `activity` (HybridNitroCameraSpec).

    override fun onActivityResumed(a: Activity) {
        if (a !== activity) NitroCameraJniBridge.onActivityAttached(a)
        a.window?.addFlags(android.view.WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        sessions.values.forEach { session -> scope.launch { session.onAppResume(cameraManager) } }
    }

    override fun onActivityPaused(a: Activity) {}

    override fun onActivityStopped(a: Activity) {
        if (a !== activity) return
        a.window?.clearFlags(android.view.WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        sessions.values.forEach { it.onAppStop() }
    }

    override fun onActivityDestroyed(a: Activity) {
        if (a !== activity) return
        NitroCameraJniBridge.onActivityDetached()
        if (!a.isChangingConfigurations) scope.launch { reset() }
    }

    override fun onActivityCreated(a: Activity, state: Bundle?) {}
    override fun onActivityStarted(a: Activity) {}
    override fun onActivitySaveInstanceState(a: Activity, state: Bundle) {}

    private val scope = CoroutineScope(Dispatchers.Main + SupervisorJob())
    private val mainHandler = Handler(Looper.getMainLooper())

    // Permission requests run in a transparent helper Activity so we receive a
    // real onRequestPermissionsResult regardless of which host Activity class
    // (FlutterActivity, DartNativeActivity, …) owns the engine.
    private val pendingPermissions = ConcurrentHashMap<String, CancellableContinuation<Long>>()

    fun handlePermissionResult(token: String, grantResults: IntArray) {
        val cont = pendingPermissions.remove(token) ?: return
        val granted = grantResults.isNotEmpty() &&
            grantResults[0] == PackageManager.PERMISSION_GRANTED
        if (cont.isActive) cont.resume(if (granted) 1L else 2L) {}
    }

    fun cancelPermissionRequest(token: String) {
        pendingPermissions.remove(token)?.takeIf { it.isActive }?.cancel()
    }

    private suspend fun requestPermissions(permissions: Array<String>): Long {
        val act = activity ?: return 0L
        return withContext(Dispatchers.Main) {
            suspendCancellableCoroutine { cont ->
                val token = UUID.randomUUID().toString()
                pendingPermissions[token] = cont
                cont.invokeOnCancellation { pendingPermissions.remove(token) }
                val intent = Intent(act, PermissionRequestActivity::class.java)
                    .putExtra(PermissionRequestActivity.EXTRA_TOKEN, token)
                    .putExtra(PermissionRequestActivity.EXTRA_PERMISSIONS, permissions)
                try {
                    act.startActivity(intent)
                } catch (e: Exception) {
                    pendingPermissions.remove(token)
                    if (cont.isActive) cont.resume(0L) {}
                }
            }
        }
    }

    override fun reset() {
        runBlocking { closeAll() }
    }

    suspend fun closeAll() = coroutineScope {
        val activeSessions = synchronized(sessionsLock) {
            val list = sessions.values.toList()
            sessions.clear()
            encodedOutputs.values.forEach { it.stop() }
            encodedOutputs.clear()
            list
        }
        activeSessions.map { async(Dispatchers.IO) { runCatching { it.close() } } }.awaitAll()
        // Also drain background teardowns still in flight from closeCamera().
        // Bounded: reset() runBlocking-s this on the main thread, and a close's
        // main-thread hop must not be able to deadlock app destruction.
        withTimeoutOrNull(3_000) { pendingCloses.values.toList().joinAll() }
        // Release any retired frozen-frame textures immediately (their linger
        // timers may still be pending).
        val retired = retiredTextures.values.toList()
        retiredTextures.clear()
        retired.forEach { runCatching { it.releaseTexture() } }
    }

    /// Closes sessions created by previews from a detached UI host and releases
    /// their preview surfaces without touching other hosts' sessions. Runs off
    /// the caller's thread so engine detach never blocks on camera teardown.
    fun releasePreviews(previews: Collection<PreviewSurface>) {
        if (previews.isEmpty()) return
        val targets = previews.toList()
        scope.launch(Dispatchers.IO) {
            val activeSessions: List<CameraSession>
            val retiredSessions: List<CameraSession>
            synchronized(sessionsLock) {
                releasedPreviews.addAll(targets)
                val matches = sessions.entries.filter { entry ->
                    targets.any { entry.value.usesPreview(it) }
                }
                activeSessions = matches.map { it.value }
                for ((id, session) in matches) {
                    sessions.remove(id, session)
                    encodedOutputs.remove(id)?.stop()
                    audioErrors.remove(id)
                }
                val retiredMatches = retiredTextures.entries.filter { entry ->
                    targets.any { entry.value.usesPreview(it) }
                }
                retiredSessions = retiredMatches.map { it.value }
                for ((id, session) in retiredMatches) {
                    retiredTextures.remove(id, session)
                }
            }
            coroutineScope {
                activeSessions.map { session ->
                    async(Dispatchers.IO) { runCatching { session.close() } }
                }.awaitAll()
            }
            // Don't release retired surfaces while an older closeCamera job for
            // them is still tearing down the hardware.
            withTimeoutOrNull(3_000) { pendingCloses.values.toList().joinAll() }
            retiredSessions.forEach { runCatching { it.releaseTexture() } }
        }
    }

    private val cameraManager = context.getSystemService(Context.CAMERA_SERVICE) as CameraManager
    private val sessions = ConcurrentHashMap<Long, CameraSession>()
    // Previews whose owning UI host detached. Tracked by identity so openCamera
    // won't install a session after its engine has gone away (and texture ids
    // can collide across engines).
    private val releasedPreviews: MutableSet<PreviewSurface> =
        Collections.newSetFromMap(IdentityHashMap())
    private val encodedOutputs = ConcurrentHashMap<Long, dev.shreeman.nitro_camera.outputs.EncodedOutput>()
    private val sessionsLock = Any()
    // Why a session that asked for audio records without it (vision-camera
    // parity with the iOS audio-session reporting): video-only, never a crash.
    private val audioErrors = ConcurrentHashMap<Long, String>()

    /// Device JSON / characteristics reading (vision-camera's HybridCameraDevice).
    private val deviceDetails = CameraDeviceDetails(cameraManager, ::getCharacteristics)

    private val openHandlerThread = android.os.HandlerThread("NitraOpenThread").also { it.start() }
    private val openHandler = Handler(openHandlerThread.looper)

    // Frames reach each Dart port from the camera thread itself: the bridge's
    // per-port collector runs inline (no Dispatchers.Default hop per frame).
    private val _frameFlow = DirectFlow<CameraFrame>()
    override val frameStream: Flow<CameraFrame> = _frameFlow

    // Frame-delivery diagnostics: one log line per ~120 frames so the emit
    // path is observable in logcat without per-frame log spam. Nothing buffers
    // here any more, so nothing drops; the Dart side coalesces a busy port.
    private var _emitOk = 0L
    private fun frameEmitStats(textureId: Long) {
        if (_emitOk++ % 120 == 0L) {
            Log.d(TAG, "frameEmit[$textureId]: ok=$_emitOk subscribers=${_frameFlow.subscriptionCount}")
        }
    }

    private val _depthFlow = DirectFlow<DepthFrame>()
    override val depthStream: Flow<DepthFrame> = _depthFlow

    private val _syncedFlow = DirectFlow<SyncedFrame>()
    override val syncedStream: Flow<SyncedFrame> = _syncedFlow

    private val _resizedFlow = DirectFlow<ResizedFrame>()
    override val resizedStream: Flow<ResizedFrame> = _resizedFlow

    private val _eventFlow = MutableSharedFlow<CameraEvent>(extraBufferCapacity = 32)
    override val eventStream: SharedFlow<CameraEvent> = _eventFlow

    private fun emitEvent(
        type: CameraEventType,
        textureId: Long = 0L,
        reason: InterruptionReason = InterruptionReason.NONE,
        message: String = "",
    ) {
        _eventFlow.tryEmit(
            CameraEvent(type.nativeValue, textureId, reason.nativeValue, message)
        )
    }

    companion object {
        private const val TAG = "NitroCamera"

        /** Set by the UI host (nitro_camera_flutter_ui: Flutter textures) before
         *  any camera opens; [PreviewSurface.Headless] otherwise. */
        @Volatile @JvmStatic
        var previewSurfaceFactory = PreviewSurface.Factory { PreviewSurface.Headless() }

        @Volatile private var instance: NitroCameraImpl? = null

        /** The one instance shared by the Nitro bridge and every UI host. */
        @JvmStatic
        fun shared(context: Context): NitroCameraImpl = instance ?: synchronized(this) {
            instance ?: NitroCameraImpl(context.applicationContext).also {
                (context.applicationContext as Application).registerActivityLifecycleCallbacks(it)
                NitroCameraJniBridge.registerFactory({ it }, context.applicationContext)
                instance = it
            }
        }

        /// How long openCamera waits for in-flight session teardowns before
        /// opening anyway (closes are ~100ms; the timeout only bounds
        /// pathological cases so a wedged close can't block opens forever).
        private const val PENDING_CLOSE_TIMEOUT_MS = 2_500L

        /// How long a closed session's Flutter texture stays registered so a
        /// mounted Texture widget keeps its frozen last frame while the
        /// device-switch swap completes.
        private const val RETIRED_TEXTURE_LINGER_MS = 3_000L
    }

    private var _cachedIds: List<String>? = null

    /// Public IDs + hidden numeric IDs. OEMs (OnePlus/Xiaomi…) hide extra
    /// physical lenses (macro/tele) from cameraIdList; probing 0..9 with
    /// getCameraCharacteristics finds the openable ones (stock apps show 4
    /// lenses where the public list has 3). Probe failures are ignored.
    private fun getIds(): List<String> {
        // Public IDs only. Probing hidden numeric IDs was tried and REVERTED:
        // OnePlus answers getCameraCharacteristics for hidden lenses but
        // REJECTS openCamera ("unknown device") — unopenable devices in the
        // list wedge the camera switch. Stock's 4th lens needs privileged
        // access; the 2× digital chip covers that UX instead.
        return _cachedIds ?: cameraManager.cameraIdList.toList().also { _cachedIds = it }
    }

    private val _charsCache = ConcurrentHashMap<String, CameraCharacteristics>()
    private fun getCharacteristics(id: String): CameraCharacteristics {
        return _charsCache.getOrPut(id) { cameraManager.getCameraCharacteristics(id) }
    }

    // Device-list JSON: characteristics, formats and vendor extensions are
    // immutable per camera, but building the JSON is expensive — the extension
    // query (getCameraExtensionCharacteristics, API 31+) alone costs ~100ms of
    // binder round-trips per camera. Built once (per-camera queries in
    // parallel) and shared: a caller arriving mid-build awaits the same work.
    // Invalidated on hot-plug together with _cachedIds.
    private val ioScope = CoroutineScope(Dispatchers.IO + SupervisorJob())
    @Volatile private var _devicesJson: Deferred<String>? = null

    private fun devicesJsonAsync(): Deferred<String> = synchronized(this) {
        _devicesJson?.takeUnless { it.isCancelled || (it.isCompleted && it.getCompletionExceptionOrNull() != null) }
            ?: ioScope.async {
                val parts = getIds().map { id ->
                    async { deviceDetails.buildCameraDeviceJson(id, getCharacteristics(id)) }
                }.awaitAll()
                JSONArray().also { arr -> parts.forEach { arr.put(it) } }.toString()
            }.also { _devicesJson = it }
    }

    // NOT prewarmed at plugin creation: measured on OnePlus CPH2447, building it
    // while the engine draws its first frame delayed "Displayed" ~190 → ~390 ms.

    override fun getCameraPermissionStatus(): Long {
        return if (ContextCompat.checkSelfPermission(context, Manifest.permission.CAMERA)
            == PackageManager.PERMISSION_GRANTED) 1L else 2L
    }

    override suspend fun requestCameraPermission(): Long {
        if (getCameraPermissionStatus() == 1L) return 1L
        return requestPermissions(
            arrayOf(Manifest.permission.CAMERA, Manifest.permission.RECORD_AUDIO)
        )
    }

    override fun getMicrophonePermissionStatus(): Long {
        return if (ContextCompat.checkSelfPermission(context, Manifest.permission.RECORD_AUDIO)
            == PackageManager.PERMISSION_GRANTED) 1L else 2L
    }
    
    override suspend fun requestMicrophonePermission(): Long {
        if (getMicrophonePermissionStatus() == 1L) return 1L
        return requestPermissions(arrayOf(Manifest.permission.RECORD_AUDIO))
    }

    override fun getDeviceCount(): Long = getIds().size.toLong()

    override suspend fun getAvailableCameraDevicesJson(): String = devicesJsonAsync().await()

    override fun getAvailableCameraDevices(): List<CameraDevice> {
        return getIds().map { id -> deviceDetails.buildCameraDevice(id, getCharacteristics(id)) }
    }

    override fun getDevice(index: Long): CameraDevice {
        val ids = getIds()
        if (index < 0 || index >= ids.size) throw Exception("Camera index out of bounds")
        val id = ids[index.toInt()]
        return deviceDetails.buildCameraDevice(id, getCharacteristics(id))
    }

    /// ONE serial queue for ALL camera hardware transitions (vision-camera's
    /// classic CameraQueues.cameraQueue model): every open and close runs
    /// through this mutex, so two opens can never overlap and an open can
    /// never race a close. The close INTERNALS stay parallelized (~100ms, see
    /// CameraSession.closeKeepTexture) — only the ordering is serial.
    ///
    /// Background: guarding only cameraManager.openCamera (and letting closes
    /// run detached) let a new open overlap the previous session's teardown.
    /// Constrained HALs (OnePlus/oplus) wedge in that state and storm
    /// "getCameraCharacteristics: unable to retrieve camera characteristics
    /// for unknown device N: No such file or directory (-2)" for EVERY id
    /// until the camera service recovers.
    private val cameraQueue = Mutex()

    // deviceId -> in-flight teardown of that device's old session. closeCamera
    // awaits these before returning, but reset()/un-awaited disposals can still
    // leave jobs in flight — openCamera joins ALL of them before opening.
    private val pendingCloses = ConcurrentHashMap<String, Job>()

    // Closed sessions whose Flutter texture is still registered so a mounted
    // Texture widget keeps its frozen last frame during a device switch. The
    // texture is released RETIRED_TEXTURE_LINGER_MS after the hardware close
    // (or immediately on closeAll).
    private val retiredTextures = ConcurrentHashMap<Long, CameraSession>()

    // Duration of the most recent session close (for the switch timing log).
    @Volatile private var lastCloseDurationMs: Long = 0L

    private suspend fun awaitPendingCloses(reason: String) {
        val pending = pendingCloses.values.toList()
        if (pending.isEmpty()) return
        val done = withTimeoutOrNull(PENDING_CLOSE_TIMEOUT_MS) { pending.joinAll() }
        if (done == null) {
            Log.w(TAG, "$reason: pending closes did not finish within " +
                "${PENDING_CLOSE_TIMEOUT_MS}ms; proceeding anyway")
        }
    }

    @OptIn(ExperimentalCoroutinesApi::class)
    // Device thermal monitoring (PowerManager, API 29+). Registered lazily on
    // the first camera open and left running for the process lifetime — thermal
    // pressure is device-wide (not per-session) and cheap to observe. Emits a
    // THERMALSTATECHANGED event with the level normalized to 0..3 in `reason`
    // (nominal/fair/serious/critical), so apps can shed load before a HAL
    // throttle. vision-camera has no thermal handling — this is a net addition.
    private var _thermalListener: android.os.PowerManager.OnThermalStatusChangedListener? = null
    private fun normalizeThermal(status: Int): Long = when (status) {
        android.os.PowerManager.THERMAL_STATUS_NONE -> 0L
        android.os.PowerManager.THERMAL_STATUS_LIGHT,
        android.os.PowerManager.THERMAL_STATUS_MODERATE -> 1L
        android.os.PowerManager.THERMAL_STATUS_SEVERE,
        android.os.PowerManager.THERMAL_STATUS_CRITICAL -> 2L
        else -> 3L
    }

    private fun emitThermal(level: Long) {
        // Raw normalized level directly in `reason` (same pattern as
        // orientationChanged emitting degrees) — not an InterruptionReason.
        _eventFlow.tryEmit(
            CameraEvent(CameraEventType.THERMALSTATECHANGED.nativeValue, 0L, level, "")
        )
    }

    private fun ensureThermalMonitoring() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) return
        val pm = context.getSystemService(Context.POWER_SERVICE) as? android.os.PowerManager
            ?: return
        if (_thermalListener == null) {
            val listener = android.os.PowerManager.OnThermalStatusChangedListener { status ->
                emitThermal(normalizeThermal(status))
            }
            try {
                pm.addThermalStatusListener(listener)
                _thermalListener = listener
            } catch (e: Exception) {
                Log.w(TAG, "thermal monitoring unavailable: ${e.message}")
                return
            }
        }
        // addThermalStatusListener only fires on CHANGE — publish the current
        // status on every open so a consumer (or a reopen) always sees a value.
        emitThermal(normalizeThermal(pm.currentThermalStatus))
    }

    override suspend fun openCamera(
        deviceId: String, width: Long, height: Long, fps: Long, enableAudio: Long,
        frameWidth: Long, frameHeight: Long, enablePhoto: Long, directPreview: Long,
    ): Long {
        if (ContextCompat.checkSelfPermission(context, Manifest.permission.CAMERA)
            != PackageManager.PERMISSION_GRANTED) throw SecurityException("Camera permission not granted")
        ensureThermalMonitoring()

        val openStart = android.os.SystemClock.elapsedRealtime()

        // Build the pre-wired recorder surface (MediaCodec persistent surface + a
        // prepared dormant MediaRecorder, ~80 ms) WHILE the texture is created and
        // the HAL opens, instead of after — it used to sit between "camera opened"
        // and createCaptureSession on every open. The session adopts it below.
        val prewarm: java.util.concurrent.Future<VideoOutput.Prewarmed?>? = runCatching {
            val chars = getCharacteristics(deviceId)
            if (CameraSession.canPreWireRecorderSurface(chars)) {
                java.util.concurrent.CompletableFuture.supplyAsync {
                    VideoOutput.prewarm(context, chars, width.toInt(), height.toInt())
                }
            } else null
        }.getOrNull()
        var prewarmAdopted = false

        val preview = withContext(Dispatchers.Main) { previewSurfaceFactory.create() }
        val textureId = preview.id

        val availableIds = getIds()
        if (!availableIds.contains(deviceId)) {
            Log.e(TAG, "Unknown camera device $deviceId.")
            runCatching { prewarm?.get()?.release() }
            withContext(Dispatchers.Main) { preview.release() }
            return 0L
        }

        try {
            val awaitOpen: suspend () -> android.hardware.camera2.CameraDevice = {
                suspendCancellableCoroutine { cont ->
                    cont.invokeOnCancellation {
                        mainHandler.post { preview.release() }
                    }

                    try {
                        cameraManager.openCamera(
                            deviceId,
                            object : android.hardware.camera2.CameraDevice.StateCallback() {
                                override fun onOpened(cam: android.hardware.camera2.CameraDevice) {
                                    if (cont.isActive) cont.resume(cam) { cam.close() } else cam.close()
                                }
                                override fun onDisconnected(cam: android.hardware.camera2.CameraDevice) {
                                    if (cont.isActive) {
                                        cam.close()
                                        cont.cancel()
                                    } else {
                                        // MID-SESSION disconnect (another client
                                        // took the camera / service died). This
                                        // callback outlives the open — route it
                                        // to the live session so the interruption
                                        // surfaces as an event instead of a
                                        // silent black preview (vision-camera's
                                        // CameraState observer semantics).
                                        sessions[textureId]?.onDeviceDisconnected(cam)
                                            ?: cam.close()
                                    }
                                }
                                override fun onError(cam: android.hardware.camera2.CameraDevice, error: Int) {
                                    if (cont.isActive) {
                                        cam.close()
                                        cont.resumeWith(Result.failure(
                                            Exception("Camera open failed: ${cameraErrorMessage(error)}")))
                                    } else {
                                        // Mid-session fatal device/service error.
                                        sessions[textureId]?.onDeviceError(error, cam)
                                            ?: cam.close()
                                    }
                                }
                            },
                            openHandler,
                        )
                    } catch (e: Exception) {
                        if (cont.isActive) cont.resumeWith(Result.failure(e))
                    }
                }
            }

            // The ENTIRE open sequence runs on the serial camera queue
            // (vision-camera's model): two opens can never overlap, and no
            // open can start while any close is still in flight. Closes are
            // fast (~100ms, parallelized internals), so serial close→open
            // stays quick; the CameraView freeze-frame swap keeps the old
            // frame on screen meanwhile.
            return cameraQueue.withLock {
                awaitPendingCloses("openCamera($deviceId)")

                val camera = try {
                    awaitOpen()
                } catch (e: CancellationException) {
                    throw e
                } catch (e: Exception) {
                    // Constrained HALs can reject an open right after another
                    // device's close (or while the service is settling) —
                    // drain any remaining teardowns, give the HAL a moment,
                    // and retry once. Deeper failures surface to Dart, which
                    // retries with exponential backoff.
                    Log.w(TAG, "openCamera($deviceId) failed (${e.message}); " +
                        "retrying once after the HAL settles")
                    runCatching { pendingCloses.values.toList().joinAll() }
                    delay(200)
                    awaitOpen()
                }

                val audioOk = enableAudio != 0L && getMicrophonePermissionStatus() == 1L
                val session = CameraSession(
                    context      = context,
                    preview      = preview,
                    cameraDevice = camera,
                    characteristics = getCharacteristics(deviceId),
                    deviceId     = deviceId,
                    width        = width.toInt(),
                    height       = height.toInt(),
                    requestedFps = fps.toInt(),
                    enableAudio  = audioOk,
                    // 0 = frames at the preview size (the pre-split behaviour).
                    frameWidth   = (if (frameWidth > 0) frameWidth else width).toInt(),
                    frameHeight  = (if (frameHeight > 0) frameHeight else height).toInt(),
                    enablePhoto  = enablePhoto != 0L,
                    directRequested = directPreview != 0L,
                )
                session.onFrame = { frame ->
                    _frameFlow.emit(frame)
                    frameEmitStats(textureId)
                }
                if (enableAudio != 0L && !audioOk) audioErrors[textureId] = "microphone permission denied"
                session.onDepth = { _depthFlow.emit(it) }
                session.onSynced = { _syncedFlow.emit(it) }
                session.onEvent = { type, reason, message ->
                    _eventFlow.tryEmit(CameraEvent(type.nativeValue, textureId, reason.nativeValue, message))
                }
                val accepted = synchronized(sessionsLock) {
                    if (releasedPreviews.contains(preview)) {
                        false
                    } else {
                        sessions[textureId] = session
                        true
                    }
                }
                if (!accepted) {
                    if (!prewarmAdopted) runCatching { prewarm?.get()?.release() }
                    runCatching { session.close() }
                    return@withLock 0L
                }

                runCatching { prewarm?.get() }.getOrNull()?.let {
                    session.videoOutput.adoptPrewarmed(it)
                    prewarmAdopted = true
                }
                session.startPreview()
                // A persistent recording parked by the previous session
                // continues on this one (vision-camera enablePersistentRecorder).
                session.adoptParkedRecording()
                val openMs = android.os.SystemClock.elapsedRealtime() - openStart
                Log.i(TAG, "switch: close=${lastCloseDurationMs}ms open=${openMs}ms")
                textureId
            }
        } catch (e: Exception) {
            Log.e(TAG, "General openCamera failure: ${e.message}")
            if (!prewarmAdopted) runCatching { prewarm?.get()?.release() }
            // Scope the failure to THIS texture id — a 0L broadcast id would
            // surface the error on every other live session's event stream.
            emitEvent(CameraEventType.ERROR, textureId = textureId,
                message = "openCamera failed: ${e.message}")
            withContext(Dispatchers.Main) { preview.release() }
            return 0L
        }
    }

    fun attachPlatformView(textureId: Long, surface: Surface) {
        session(textureId)?.attachPlatformSurface(surface)
    }

    fun detachPlatformView(textureId: Long) {
        session(textureId)?.detachPlatformSurface()
    }

    override suspend fun closeCamera(textureId: Long) {
        encodedOutputs.remove(textureId)?.stop()
        audioErrors.remove(textureId)
        val s = synchronized(sessionsLock) { sessions.remove(textureId) } ?: return
        val devId = s.deviceId
        val closeStart = android.os.SystemClock.elapsedRealtime()
        // Serialized with every open/close on the camera queue. The hardware
        // teardown itself is parallelized inside closeKeepTexture (~100ms);
        // the FLUTTER TEXTURE stays registered so a mounted Texture widget
        // keeps its frozen last frame during a device switch — it is released
        // after RETIRED_TEXTURE_LINGER_MS (below) or on closeAll().
        cameraQueue.withLock {
            val job = scope.launch(Dispatchers.IO) {
                try {
                    s.closeKeepTexture()
                } catch (e: Exception) {
                    Log.w(TAG, "closeCamera($textureId) failed: ${e.message}")
                }
                lastCloseDurationMs = android.os.SystemClock.elapsedRealtime() - closeStart
                Log.i(TAG, "switch: close=${lastCloseDurationMs}ms (device $devId)")
            }
            pendingCloses[devId] = job
            job.invokeOnCompletion { pendingCloses.remove(devId, job) }
            retiredTextures[textureId] = s
            // Await the hardware teardown so callers get a deterministic
            // close-before-open ordering (openCamera additionally joins
            // pendingCloses as a safety net for un-awaited disposals).
            job.join()
        }
        // Deferred texture release, OFF the camera queue: gives the Dart-side
        // swap time to unmount the frozen old preview first.
        scope.launch {
            delay(RETIRED_TEXTURE_LINGER_MS)
            retiredTextures.remove(textureId)?.let { retired ->
                runCatching { retired.releaseTexture() }
            }
        }
    }

    override fun startPreview(textureId: Long) { session(textureId)?.startPreview() }
    override fun stopPreview(textureId: Long)  { session(textureId)?.stopPreview() }

    override fun setZoom(textureId: Long, zoom: Double)                { session(textureId)?.setZoom(zoom) }
    override fun setFocusPoint(textureId: Long, x: Double, y: Double)  { session(textureId)?.setFocusPoint(x, y) }
    override fun setAutoFocus(textureId: Long, mode: Long)              { session(textureId)?.setAutoFocus(mode) }
    override fun setFocusDistance(textureId: Long, distance: Double)    { session(textureId)?.setFocusDistance(distance) }
    override fun setManualExposure(textureId: Long, iso: Double, exposureNanos: Double) { session(textureId)?.setManualExposure(iso, exposureNanos) }
    override fun setExposure(textureId: Long, value: Double)            { session(textureId)?.setExposure(value) }
    override fun setFlash(textureId: Long, mode: Long)                  { session(textureId)?.setFlash(mode) }
    override fun setTorch(textureId: Long, enabled: Long)               { session(textureId)?.setTorch(enabled != 0L) }
    override fun setWhiteBalance(textureId: Long, temperature: Long)    { session(textureId)?.setWhiteBalance(temperature) }
    override fun setHdr(textureId: Long, enabled: Long)                 { session(textureId)?.setHdr(enabled != 0L) }

    override suspend fun takePhoto(textureId: Long): PhotoResult =
        session(textureId)?.takePhoto() ?: error("No session")

    override suspend fun startVideoRecording(textureId: Long, outputPath: String, options: RecordingOptions) {
        session(textureId)?.startVideoRecording(outputPath, options)
    }

    override suspend fun stopVideoRecording(textureId: Long): RecordingResult =
        session(textureId)?.stopVideoRecording()
            ?: RecordingResult("", 0L, 0L, 0L, 0L, 0L, 0L, 0L)

    override suspend fun startHighSpeedRecording(textureId: Long, path: String, fps: Long): Long =
        if (session(textureId)?.startHighSpeedRecording(path, fps.toInt()) == true) 1L else 0L

    override suspend fun stopHighSpeedRecording(textureId: Long): RecordingResult =
        session(textureId)?.stopHighSpeedRecording()
            ?: RecordingResult("", 0L, 0L, 0L, 0L, 0L, 0L, 0L)

    override fun pauseRecording(textureId: Long)  { session(textureId)?.pauseVideoRecording() }
    override fun resumeRecording(textureId: Long) { session(textureId)?.resumeVideoRecording() }
    override fun cancelRecording(textureId: Long) { session(textureId)?.cancelVideoRecording() }

    override fun enableFrameProcessing(textureId: Long, enabled: Long) {
        session(textureId)?.frameProcessingEnabled = (enabled != 0L)
    }

    override fun setFrameFormat(textureId: Long, format: Long)            { session(textureId)?.setFrameFormat(format) }
    override fun setSamplingRate(textureId: Long, samplingRate: Long)      { session(textureId)?.setSamplingRate(samplingRate) }
    override fun setFilterShader(textureId: Long, shaderSource: String)   { session(textureId)?.setFilterShader(shaderSource) }
    override fun updateOverlay(textureId: Long, overlayData: java.nio.ByteBuffer) {
        session(textureId)?.setOverlay(overlayData)
    }

    // ---- Declarative configuration & advanced controls ----

    override suspend fun configure(textureId: Long, config: CameraConfig): ResolvedConfig {
        val s = session(textureId) ?: error("No session $textureId")
        s.setZoom(config.zoom)
        s.setExposure(config.exposure)
        s.setFlash(config.flash)
        if (config.torchLevel > 0.0) s.setTorchLevel(config.torchLevel) else s.setTorch(config.torch != 0L)
        s.setWhiteBalance(config.whiteBalanceKelvin)
        s.setHdr(config.videoHdr != 0L)
        s.setLowLightBoost(config.lowLightBoost != 0L)
        s.setAutoFocus(config.autoFocus)
        s.setVideoStabilization(config.videoStabilization)
        s.setFrameFormat(config.pixelFormat)
        s.setSamplingRate(config.samplingRate)
        s.frameProcessingEnabled = (config.enableFrameProcessing != 0L)
        if (config.active != 0L) s.startPreview() else s.stopPreview()
        val afSystem = if (config.autoFocus == 0L) 0L else 2L // off vs phase-detection
        return ResolvedConfig(
            width = s.streamWidth.toLong(),
            height = s.streamHeight.toLong(),
            fps = s.activeFps.toLong(),
            pixelFormat = s.currentPixelFormat,
            videoHdrEnabled = config.videoHdr,
            autoFocusSystem = afSystem,
            active = config.active,
        )
    }

    override fun getPreviewTransform(textureId: Long): PreviewTransform =
        session(textureId)?.previewTransform() ?: PreviewTransform(0L, 0L, 0L, 0L, 0L)

    override fun getSessionStateJson(textureId: Long): String {
        val s = session(textureId) ?: return JSONObject().put("running", false).toString()
        return JSONObject().apply {
            put("running", s.isPreviewRunning)
            put("width", s.streamWidth)
            put("height", s.streamHeight)
            put("frameWidth", s.frameOutput.size.width)
            put("frameHeight", s.frameOutput.size.height)
            put("fps", s.activeFps)
            put("pixelFormat", s.currentPixelFormat)
            // Camera2 YUV_420_888 is JFIF (BT.601 full range); RGBA is full range.
            put("colorRange", "full")
            put("audio", s.enableAudio)
            audioErrors[textureId]?.let { put("audioError", it) }
            put("recording", s.videoOutput.isRecording)
            put("recordingPaused", s.videoOutput.isRecordingPaused)
        }.toString()
    }

    override fun setVideoStabilization(textureId: Long, mode: Long) { session(textureId)?.setVideoStabilization(mode) }
    override fun setLowLightBoost(textureId: Long, enabled: Long)   { session(textureId)?.setLowLightBoost(enabled != 0L) }
    override fun setDistortionCorrection(textureId: Long, enabled: Long) {
        session(textureId)?.setDistortionCorrection(enabled != 0L)
    }

    override fun setNativeDetector(textureId: Long, detector: String) {
        session(textureId)?.setNativeDetector(detector)
    }

    override suspend fun focusAt(textureId: Long, x: Double, y: Double, locked: Long): Long {
        val s = session(textureId) ?: throw IllegalStateException("SESSION_NOT_RUNNING: no session $textureId")
        return if (s.focusAt(x, y, locked != 0L)) 1L else 0L
    }

    override suspend fun setDepthOutput(textureId: Long, enabled: Long) {
        val s = session(textureId) ?: throw IllegalStateException("SESSION_NOT_RUNNING: no session $textureId")
        s.setDepthOutput(enabled != 0L)
    }

    override suspend fun setCameraExtension(textureId: Long, name: String) {
        val s = session(textureId) ?: throw IllegalStateException("SESSION_NOT_RUNNING: no session $textureId")
        s.setExtension(name)
    }

    /// Android runs concurrent cameras (getConcurrentCameraIds) natively.
    override fun setMultiCamEnabled(enabled: Long) {}

    override suspend fun setResizer(textureId: Long, options: ResizerOptions) {
        val s = session(textureId) ?: throw IllegalStateException("SESSION_NOT_RUNNING: no session $textureId")
        s.setResizer(options) { _resizedFlow.emit(it) }
    }

    override suspend fun setSynchronizedOutput(textureId: Long, enabled: Long) {
        val s = session(textureId) ?: throw IllegalStateException("SESSION_NOT_RUNNING: no session $textureId")
        s.setSynchronizedOutput(enabled != 0L)
    }

    override fun setNativeBuffers(textureId: Long, enabled: Long) {
        if (enabled != 0L && android.os.Build.VERSION.SDK_INT < 28)
            throw UnsupportedOperationException("NATIVE_BUFFER_UNSUPPORTED: needs Android 9 (API 28)")
        val s = session(textureId) ?: throw IllegalStateException("SESSION_NOT_RUNNING: no session $textureId")
        s.frameOutput.nativeBuffers = enabled != 0L
        if (enabled == 0L) dev.shreeman.nitro_camera.utils.NativeBuffers.releaseAll(textureId)
    }

    override fun releaseNativeBuffer(handle: Long) =
        dev.shreeman.nitro_camera.utils.NativeBuffers.release(handle)

    override fun startEncodedOutput(textureId: Long, width: Long, height: Long, bitRate: Long) {
        encodedOutputs.remove(textureId)?.stop()
        if (session(textureId) == null) return
        encodedOutputs[textureId] = dev.shreeman.nitro_camera.outputs.EncodedOutput(
            textureId, width.toInt(), height.toInt(), bitRate.toInt())
    }

    override fun getEncodedOutputStats(textureId: Long): EncodedOutputStats =
        encodedOutputs[textureId]?.stats() ?: EncodedOutputStats(0L, 0L, 0L, -1L, -1L)

    override fun stopEncodedOutput(textureId: Long) {
        encodedOutputs.remove(textureId)?.stop()
    }

    // ── Physical-orientation events (vision-camera's DeviceOrientationManager) ──
    //
    // OrientationEventListener reports the SENSOR-measured device rotation even
    // when the UI orientation is locked — bucketed to 0/90/180/270 and emitted
    // only on change.
    private var orientationListener: android.view.OrientationEventListener? = null
    private var lastOrientationBucket = -1

    override fun setKeepScreenOn(enabled: Long) {
        val act = activity ?: return
        act.runOnUiThread {
            val flag = android.view.WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
            if (enabled != 0L) act.window.addFlags(flag) else act.window.clearFlags(flag)
        }
    }

    override fun enableOrientationEvents(enabled: Long) {
        if (enabled != 0L) {
            if (orientationListener != null) return
            val listener = object : android.view.OrientationEventListener(context) {
                override fun onOrientationChanged(degrees: Int) {
                    if (degrees == ORIENTATION_UNKNOWN) return
                    // Bucket to the nearest quadrant (vision-camera's
                    // CameraOrientation.fromDegrees).
                    val bucket = when {
                        degrees >= 315 || degrees < 45 -> 0
                        degrees < 135 -> 90
                        degrees < 225 -> 180
                        else -> 270
                    }
                    if (bucket == lastOrientationBucket) return
                    lastOrientationBucket = bucket
                    _eventFlow.tryEmit(
                        CameraEvent(
                            CameraEventType.ORIENTATIONCHANGED.nativeValue,
                            0L,
                            bucket.toLong(),
                            "",
                        )
                    )
                }
            }
            orientationListener = listener
            if (listener.canDetectOrientation()) listener.enable() else orientationListener = null
        } else {
            orientationListener?.disable()
            orientationListener = null
            lastOrientationBucket = -1
        }
    }

    // ── Device hot-plug (CameraManager.AvailabilityCallback) ────────────────────
    private var availabilityCallback: CameraManager.AvailabilityCallback? = null

    override fun enableDeviceAvailabilityEvents(enabled: Long) {
        if (enabled != 0L) {
            if (availabilityCallback != null) return
            val cb = object : CameraManager.AvailabilityCallback() {
                override fun onCameraAvailable(cameraId: String) {
                    _cachedIds = null // a USB camera may have appeared
                    _devicesJson = null
                    emitEvent(CameraEventType.DEVICECONNECTED, message = cameraId)
                }

                override fun onCameraUnavailable(cameraId: String) {
                    _cachedIds = null
                    _devicesJson = null
                    emitEvent(CameraEventType.DEVICEDISCONNECTED, message = cameraId)
                }
            }
            availabilityCallback = cb
            cameraManager.registerAvailabilityCallback(cb, openHandler)
        } else {
            availabilityCallback?.let { cameraManager.unregisterAvailabilityCallback(it) }
            availabilityCallback = null
        }
    }

    /// Concurrent-streaming camera combinations (multi-cam), API 30+.
    override fun getConcurrentCameraIdsJson(): String {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) return "[]"
        return try {
            val combos = JSONArray()
            for (set in cameraManager.concurrentCameraIds) {
                val arr = JSONArray()
                for (id in set) arr.put(id)
                combos.put(arr)
            }
            combos.toString()
        } catch (e: Exception) {
            Log.w(TAG, "concurrentCameraIds failed: ${e.message}")
            "[]"
        }
    }
    override fun setTorchLevel(textureId: Long, level: Double)      { session(textureId)?.setTorchLevel(level) }
    override fun lockExposure(textureId: Long, locked: Long)        { session(textureId)?.lockExposure(locked != 0L) }
    override fun lockFocus(textureId: Long, locked: Long)           { session(textureId)?.lockFocus(locked != 0L) }
    override fun lockWhiteBalance(textureId: Long, locked: Long)    { session(textureId)?.lockWhiteBalance(locked != 0L) }
    override fun setTargetOrientation(textureId: Long, degrees: Long) { session(textureId)?.setTargetOrientation(degrees.toInt()) }

    override suspend fun takePhotoWithOptions(textureId: Long, options: PhotoOptions): PhotoResult {
        val s = session(textureId) ?: error("No session")
        // outputFormat 1 = DNG (RAW) — dedicated capture path with its own
        // temporary RAW session; everything else is the JPEG path with the full
        // PhotoOptions honored (quality, red-eye, shutter sound, GPS EXIF, ...).
        if (options.outputFormat == 1L) return s.takeDngPhoto(options)
        s.setFlash(options.flash)
        return s.takePhoto(options)
    }

    override suspend fun takeSnapshot(textureId: Long): PhotoResult =
        session(textureId)?.takePhoto() ?: error("No session")

    private fun session(textureId: Long) = synchronized(sessionsLock) { sessions[textureId] }
}
