package app.kode.messenger.media

import android.annotation.SuppressLint
import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.ImageFormat
import android.graphics.Matrix
import android.hardware.camera2.CameraCaptureSession
import android.hardware.camera2.CameraCharacteristics
import android.hardware.camera2.CameraDevice
import android.hardware.camera2.CameraManager
import android.media.ImageReader
import android.os.Handler
import android.os.HandlerThread
import android.view.Surface
import android.view.TextureView
import java.io.ByteArrayOutputStream
import java.util.concurrent.atomic.AtomicReference

class CallCamera(private val context: Context) {
    var onJPEG: ((ByteArray) -> Unit)? = null
    private var device: CameraDevice? = null
    private var session: CameraCaptureSession? = null
    private var reader: ImageReader? = null
    private var thread: HandlerThread? = null
    private var handler: Handler? = null
    private var lastSent = 0L
    var preview: TextureView? = null
    private val latestJPEG = AtomicReference<ByteArray?>(null)

    fun attachPreview(view: TextureView) {
        preview = view
        if (device != null) {
            stop()
            start()
        }
    }

    @SuppressLint("MissingPermission")
    fun start() {
        if (device != null) return
        val manager = context.getSystemService(CameraManager::class.java)
        val cameraId = manager.cameraIdList.firstOrNull { id ->
            manager.getCameraCharacteristics(id).get(CameraCharacteristics.LENS_FACING) == CameraCharacteristics.LENS_FACING_FRONT
        } ?: manager.cameraIdList.firstOrNull() ?: return
        thread = HandlerThread("kode-call-camera").also { it.start() }
        handler = Handler(thread!!.looper)
        reader = ImageReader.newInstance(320, 240, ImageFormat.JPEG, 2).also { imageReader ->
            imageReader.setOnImageAvailableListener({ source ->
                val image = source.acquireLatestImage() ?: return@setOnImageAvailableListener
                val now = System.currentTimeMillis()
                val bytes = ByteArray(image.planes[0].buffer.remaining())
                image.planes[0].buffer.get(bytes)
                image.close()
                if (now - lastSent < 110) return@setOnImageAvailableListener
                lastSent = now
                compact(bytes)?.let { jpeg ->
                    latestJPEG.set(jpeg)
                    latestJPEG.getAndSet(null)?.let { onJPEG?.invoke(it) }
                }
            }, handler)
        }
        manager.openCamera(cameraId, object : CameraDevice.StateCallback() {
            override fun onOpened(camera: CameraDevice) {
                device = camera
                val previewSurface = preview?.surfaceTexture?.let { texture ->
                    texture.setDefaultBufferSize(320, 240)
                    Surface(texture)
                }
                val targets = listOfNotNull(reader?.surface, previewSurface)
                camera.createCaptureSession(targets, object : CameraCaptureSession.StateCallback() {
                    override fun onConfigured(capture: CameraCaptureSession) {
                        session = capture
                        val request = camera.createCaptureRequest(CameraDevice.TEMPLATE_PREVIEW).apply {
                            targets.forEach { addTarget(it) }
                        }
                        runCatching { capture.setRepeatingRequest(request.build(), null, handler) }
                    }
                    override fun onConfigureFailed(session: CameraCaptureSession) {}
                }, handler)
            }
            override fun onDisconnected(camera: CameraDevice) { stop() }
            override fun onError(camera: CameraDevice, error: Int) { stop() }
        }, handler)
    }

    fun stop() {
        onJPEG = null
        latestJPEG.set(null)
        val capture = session
        val camera = device
        val imageReader = reader
        val worker = thread
        session = null
        device = null
        reader = null
        thread = null
        handler = null
        Thread({
            runCatching { capture?.close() }
            runCatching { camera?.close() }
            runCatching { imageReader?.close() }
            worker?.quitSafely()
        }, "kode-call-camera-stop").apply { isDaemon = true }.start()
    }

    private fun compact(jpeg: ByteArray): ByteArray? {
        val bitmap = BitmapFactory.decodeByteArray(jpeg, 0, jpeg.size) ?: return jpeg.takeIf { it.size <= 48_000 }
        val scale = 320f / maxOf(bitmap.width, 1)
        val scaled = if (scale < 1f) {
            Bitmap.createScaledBitmap(bitmap, (bitmap.width * scale).toInt().coerceAtLeast(1), (bitmap.height * scale).toInt().coerceAtLeast(1), true)
        } else bitmap
        val matrix = Matrix().apply { postScale(-1f, 1f, scaled.width / 2f, scaled.height / 2f) }
        val mirrored = Bitmap.createBitmap(scaled, 0, 0, scaled.width, scaled.height, matrix, true)
        var quality = 45
        var out: ByteArray
        do {
            val stream = ByteArrayOutputStream()
            mirrored.compress(Bitmap.CompressFormat.JPEG, quality, stream)
            out = stream.toByteArray()
            quality -= 3
        } while (out.size > 28_000 && quality >= 42)
        return out.takeIf { it.size <= 48_000 }
    }
}
