package com.icecream.kwklasplus.feature.attendance

import androidx.camera.core.Camera
import androidx.camera.core.CameraSelector
import androidx.camera.core.CameraState
import androidx.camera.core.ImageAnalysis
import androidx.camera.core.Preview
import androidx.camera.core.TorchState
import androidx.camera.lifecycle.ProcessCameraProvider
import androidx.camera.view.PreviewView
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.size
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.outlined.FlashlightOff
import androidx.compose.material.icons.outlined.FlashlightOn
import androidx.compose.material3.FilledIconToggleButton
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.IconButtonDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.ClipOp
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.core.content.ContextCompat
import androidx.lifecycle.LifecycleOwner
import androidx.lifecycle.LiveData
import androidx.lifecycle.Observer
import com.icecream.kwklasplus.platform.qr.InAppQrAnalyzer
import java.util.concurrent.Executors

@Composable
internal fun InAppQrScannerScreen(
    lifecycleOwner: LifecycleOwner,
    onScanned: (String) -> Unit,
    onCameraError: () -> Unit,
    onCancel: () -> Unit,
) {
    val context = LocalContext.current
    val previewView = remember(context) {
        PreviewView(context).apply {
            implementationMode = PreviewView.ImplementationMode.COMPATIBLE
            scaleType = PreviewView.ScaleType.FILL_CENTER
        }
    }
    val scanned = rememberUpdatedState(onScanned)
    val cameraError = rememberUpdatedState(onCameraError)

    var camera by remember { mutableStateOf<Camera?>(null) }
    var torchOn by remember { mutableStateOf(false) }

    Box(Modifier.fillMaxSize()) {
        AndroidView(factory = { previewView }, modifier = Modifier.fillMaxSize())
        QrScannerOverlay(
            onCancel = onCancel,
            torchOn = torchOn,
            onTorchChange = camera?.takeIf { it.cameraInfo.hasFlashUnit() }?.let { boundCamera ->
                { enabled -> boundCamera.cameraControl.enableTorch(enabled) }
            },
        )
    }

    DisposableEffect(lifecycleOwner, previewView) {
        val mainExecutor = ContextCompat.getMainExecutor(context)
        val analysisExecutor = Executors.newSingleThreadExecutor()
        val providerFuture = ProcessCameraProvider.getInstance(context)
        var provider: ProcessCameraProvider? = null
        var cameraState: LiveData<CameraState>? = null
        val torchObserver = Observer<Int> { torchOn = it == TorchState.ON }
        var active = true
        fun reportError() {
            if (!active) return
            active = false
            cameraError.value()
        }
        val observer = Observer<CameraState> { state ->
            if (state.error?.type == CameraState.ErrorType.CRITICAL) reportError()
        }
        val preview = Preview.Builder().build().also {
            it.surfaceProvider = previewView.surfaceProvider
        }
        val analysis = ImageAnalysis.Builder()
            .setBackpressureStrategy(ImageAnalysis.STRATEGY_KEEP_ONLY_LATEST)
            .build()
            .also {
                it.setAnalyzer(analysisExecutor, InAppQrAnalyzer { value ->
                    mainExecutor.execute {
                        if (active) {
                            active = false
                            scanned.value(value)
                        }
                    }
                })
            }
        providerFuture.addListener({
            if (active) {
                try {
                    val readyProvider = providerFuture.get()
                    provider = readyProvider
                    val boundCamera = readyProvider.bindToLifecycle(
                        lifecycleOwner, CameraSelector.DEFAULT_BACK_CAMERA, preview, analysis,
                    )
                    camera = boundCamera
                    boundCamera.cameraInfo.torchState.observe(lifecycleOwner, torchObserver)
                    cameraState = boundCamera.cameraInfo.cameraState
                    cameraState.observe(lifecycleOwner, observer)
                } catch (_: Exception) {
                    reportError()
                }
            }
        }, mainExecutor)

        onDispose {
            active = false
            cameraState?.removeObserver(observer)
            camera?.cameraInfo?.torchState?.removeObserver(torchObserver)
            analysis.clearAnalyzer()
            provider?.unbind(preview, analysis)
            analysisExecutor.shutdown()
        }
    }
}

@Composable
private fun QrScannerOverlay(
    onCancel: () -> Unit,
    torchOn: Boolean,
    onTorchChange: ((Boolean) -> Unit)?,
) {
    BoxWithConstraints(Modifier.fillMaxSize()) {
        val frameSize = minOf(maxWidth * 0.66f, maxHeight * 0.43f, 320.dp)
        ScanGuide(frameSize)

        Box(Modifier.fillMaxSize().safeDrawingPadding().padding(12.dp)) {
            IconButton(onClick = onCancel, modifier = Modifier.align(Alignment.TopStart)) {
                Icon(Icons.Filled.Close, contentDescription = "닫기", tint = Color.White)
            }

            if (onTorchChange != null) {
                FilledIconToggleButton(
                    checked = torchOn,
                    onCheckedChange = onTorchChange,
                    modifier = Modifier.align(Alignment.BottomEnd).size(56.dp),
                    colors = IconButtonDefaults.filledIconToggleButtonColors(
                        containerColor = Color.White.copy(alpha = 0.22f),
                        contentColor = Color.White,
                        checkedContainerColor = Color.White,
                        checkedContentColor = Color.Black,
                    ),
                ) {
                    Icon(
                        imageVector = if (torchOn) Icons.Outlined.FlashlightOn else Icons.Outlined.FlashlightOff,
                        contentDescription = "손전등",
                    )
                }
            }
        }

        Column(
            modifier = Modifier.fillMaxSize()
                .padding(top = maxHeight / 2 + frameSize / 2 + 24.dp)
                .padding(horizontal = 24.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Text(
                text = "출석 QR 스캔",
                color = Color.White,
                style = MaterialTheme.typography.titleMedium,
                fontWeight = FontWeight.SemiBold,
                textAlign = TextAlign.Center,
            )
            Text(
                text = "출석 QR 코드를 화면 안에 맞춰주세요",
                color = Color.White.copy(alpha = 0.88f),
                style = MaterialTheme.typography.bodyMedium,
                textAlign = TextAlign.Center,
                modifier = Modifier.padding(top = 6.dp),
            )
        }
    }
}

@Composable
private fun ScanGuide(frameSize: Dp) {
    Canvas(Modifier.fillMaxSize()) {
        val half = frameSize.toPx() / 2
        val frame = Rect(center - Offset(half, half), center + Offset(half, half))
        val radius = minOf(24.dp.toPx(), frame.width / 5)
        val framePath = Path().apply { addRoundRect(RoundRect(frame, CornerRadius(radius))) }

        clipPath(framePath, clipOp = ClipOp.Difference) {
            drawRect(Color.Black.copy(alpha = 0.52f))
        }

        val arm = radius + 8.dp.toPx()
        val corner = Path().apply {
            moveTo(frame.left, frame.top + arm)
            lineTo(frame.left, frame.top + radius)
            arcTo(
                Rect(frame.topLeft, Size(radius * 2, radius * 2)),
                startAngleDegrees = 180f,
                sweepAngleDegrees = 90f,
                forceMoveTo = false,
            )
            lineTo(frame.left + arm, frame.top)
        }
        repeat(4) { index ->
            rotate(90f * index, pivot = frame.center) {
                drawPath(corner, Color.White, style = Stroke(3.dp.toPx(), cap = StrokeCap.Round))
            }
        }
    }
}
