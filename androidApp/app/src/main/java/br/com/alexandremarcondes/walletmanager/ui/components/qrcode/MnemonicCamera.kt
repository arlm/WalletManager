package br.com.alexandremarcondes.walletmanager.ui.components.qrcode

import androidx.camera.core.CameraSelector
import androidx.camera.core.ImageAnalysis
import androidx.camera.core.Preview
import androidx.camera.lifecycle.ProcessCameraProvider
import androidx.camera.view.PreviewView
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.viewinterop.AndroidView
import androidx.core.content.ContextCompat
import androidx.lifecycle.compose.LocalLifecycleOwner
import com.google.zxing.PlanarYUVLuminanceSource
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean

@Composable
fun MnemonicCamera(modifier: Modifier = Modifier, onResult: (MnemonicQrPayload) -> Unit, onError: () -> Unit, onReady: () -> Unit = {}) {
    val context = LocalContext.current
    val lifecycle = LocalLifecycleOwner.current
    val result by rememberUpdatedState(onResult)
    val error by rememberUpdatedState(onError)
    val ready by rememberUpdatedState(onReady)
    val previewView = remember { PreviewView(context).apply { scaleType = PreviewView.ScaleType.FILL_CENTER } }
    AndroidView(factory = { previewView }, modifier = modifier)
    DisposableEffect(lifecycle, previewView) {
        val streamObserver = androidx.lifecycle.Observer<PreviewView.StreamState> { state ->
            if (state == PreviewView.StreamState.STREAMING) ready()
        }
        previewView.previewStreamState.observe(lifecycle, streamObserver)
        val active = AtomicBoolean(true)
        val delivered = AtomicBoolean(false)
        val executor = Executors.newSingleThreadExecutor()
        val main = ContextCompat.getMainExecutor(context)
        val future = ProcessCameraProvider.getInstance(context)
        val preview = Preview.Builder().build().apply { surfaceProvider = previewView.surfaceProvider }
        val analysis = ImageAnalysis.Builder().setBackpressureStrategy(ImageAnalysis.STRATEGY_KEEP_ONLY_LATEST).build()
        analysis.setAnalyzer(executor) { image ->
            try {
                if (active.get() && !delivered.get()) {
                    val plane = image.planes[0]
                    val buffer = plane.buffer.duplicate()
                    val bytes = ByteArray(image.width * image.height)
                    for (row in 0 until image.height) for (col in 0 until image.width) {
                        bytes[row * image.width + col] = buffer.get(row * plane.rowStride + col * plane.pixelStride)
                    }
                    val text = MnemonicQrDecoder.decode(PlanarYUVLuminanceSource(bytes, image.width, image.height, 0, 0, image.width, image.height, false))
                    bytes.fill(0)
                    if (text != null && delivered.compareAndSet(false, true)) main.execute { if (active.get()) result(text) }
                }
            } catch (_: Exception) {
                if (delivered.compareAndSet(false, true)) main.execute { if (active.get()) error() }
            } finally { image.close() }
        }
        future.addListener({
            if (active.get()) {
                try { future.get().bindToLifecycle(lifecycle, CameraSelector.DEFAULT_BACK_CAMERA, preview, analysis) }
                catch (_: Exception) { error() }
            }
        }, main)
        onDispose {
            previewView.previewStreamState.removeObserver(streamObserver)
            active.set(false)
            analysis.clearAnalyzer()
            if (future.isDone) runCatching { future.get().unbind(preview, analysis) }
            executor.shutdown()
        }
    }
}
