package com.icecream.kwklasplus

import android.Manifest
import android.app.Activity
import android.content.pm.PackageManager
import android.os.Bundle
import android.view.HapticFeedbackConstants
import android.view.WindowManager
import android.webkit.WebSettings
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.result.contract.ActivityResultContracts
import androidx.appcompat.app.AppCompatActivity
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.core.content.ContextCompat
import androidx.lifecycle.lifecycleScope
import androidx.lifecycle.withResumed
import com.google.android.material.dialog.MaterialAlertDialogBuilder
import com.icecream.kwklasplus.core.attendance.QrAttendancePayload
import com.icecream.kwklasplus.core.attendance.QrAttendancePayloadCodec
import com.icecream.kwklasplus.core.attendance.QrAttendancePayloadDecodeResult
import com.icecream.kwklasplus.core.attendance.QrCheckInResult
import com.icecream.kwklasplus.core.network.KlasUserAgent
import com.icecream.kwklasplus.core.platform.QrScanResult
import com.icecream.kwklasplus.core.security.SecretValue
import com.icecream.kwklasplus.feature.attendance.InAppQrScannerScreen
import com.icecream.kwklasplus.feature.attendance.QrCheckInLoadingScreen
import com.icecream.kwklasplus.ui.theme.KlasPlusTheme
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch

class QRScanActivity : AppCompatActivity() {
    private lateinit var payload: QrAttendancePayload
    private lateinit var session: SecretValue
    private var scanInProgress = false
    private var scannerSurfaceWasShown = false

    private var useInAppScanner = false
    private var showCamera by mutableStateOf(false)
    private val cameraPermission = registerForActivityResult(
        ActivityResultContracts.RequestPermission(),
    ) { granted ->
        if (!useInAppScanner || isFinishing) return@registerForActivityResult
        if (granted) {
            showCamera = true
        } else {
            showScannerFailure("in_app_camera_permission_required")
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        setContent {
            KlasPlusTheme(darkTheme = showCamera || isSystemInDarkTheme()) {
                if (showCamera) {
                    InAppQrScannerScreen(
                        lifecycleOwner = this,
                        onScanned = { qr ->
                            if (showCamera && !isFinishing) {
                                showCamera = false
                                useInAppScanner = false
                                qrScanComplete(qr)
                            }
                        },
                        onCameraError = { showScannerFailure("in_app_camera_unavailable") },
                        onCancel = ::finishAsCancelled,
                    )
                } else {
                    QrCheckInLoadingScreen()
                }
            }
        }

        val bodyJson = intent.getStringExtra(IntentExtras.BODY_JSON)
        val sessionId = intent.getStringExtra(IntentExtras.SESSION_ID)
        val decoded = bodyJson?.let(QrAttendancePayloadCodec()::decode)
        if (decoded !is QrAttendancePayloadDecodeResult.Success || sessionId.isNullOrBlank()) {
            showDialog("오류 발생", "출석 정보를 불러오지 못했습니다. 앱을 재시작한 후 다시 시도해보세요.")
            return
        }
        payload = decoded.payload
        session = SecretValue.of(sessionId)

        useInAppScanner = savedInstanceState?.getBoolean(IN_APP_SCANNER) == true
        if (useInAppScanner) {
            protectCameraPreview()
            showCamera = hasCameraPermission()
        } else {
            startQrScanner()
        }
    }

    private fun startQrScanner() {
        scanInProgress = true
        scannerSurfaceWasShown = false
        lifecycleScope.launch {
            when (val result = appDependencies.qrScanner(this@QRScanActivity).scan()) {
                is QrScanResult.Success -> qrScanComplete(result.value)
                QrScanResult.Cancelled -> finishAsCancelled()
                QrScanResult.PermissionRequired -> startInAppScanner()
                is QrScanResult.Failed -> {
                    if (scannerSurfaceWasShown && result.reason.startsWith("scanner_start_failed")) {
                        finishAsCancelled()
                    } else {
                        startInAppScanner()
                    }
                }
            }
        }
    }

    private fun startInAppScanner() {
        scanInProgress = false
        lifecycleScope.launch {
            lifecycle.withResumed {
                if (isFinishing) return@withResumed
                useInAppScanner = true
                protectCameraPreview()
                if (hasCameraPermission()) {
                    showCamera = true
                } else {
                    cameraPermission.launch(Manifest.permission.CAMERA)
                }
            }
        }
    }

    private fun protectCameraPreview() {
        window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
    }

    private fun hasCameraPermission(): Boolean =
        ContextCompat.checkSelfPermission(this, Manifest.permission.CAMERA) ==
            PackageManager.PERMISSION_GRANTED

    override fun onSaveInstanceState(outState: Bundle) {
        outState.putBoolean(IN_APP_SCANNER, useInAppScanner)
        super.onSaveInstanceState(outState)
    }

    override fun onStop() {
        if (scanInProgress) scannerSurfaceWasShown = true
        super.onStop()
    }

    private fun finishAsCancelled() {
        scanInProgress = false
        showCamera = false
        setResult(Activity.RESULT_CANCELED)
        finish()
    }

    private fun showScannerFailure(reason: String) {
        if (isFinishing || !useInAppScanner) return
        useInAppScanner = false
        showCamera = false
        MaterialAlertDialogBuilder(this)
            .setTitle("QR 스캔 실패")
            .setMessage(scannerFailureMessage(reason))
            .setPositiveButton("확인") { _, _ -> finish() }
            .setOnCancelListener { finish() }
            .show()
    }

    private fun scannerFailureMessage(reason: String): String = when (reason) {
        "in_app_camera_permission_required" ->
            "앱의 카메라 권한을 허용한 뒤 다시 시도해주세요."
        else -> "카메라를 열 수 없어요. 카메라를 사용 중인 다른 앱을 닫고 다시 시도해주세요."
    }

    private fun qrScanComplete(qr: String) {
        lifecycleScope.launch {
            val result = try {
                appDependencies.attendanceRepository.checkIn(
                    session = session,
                    userAgent = KlasUserAgent.fromPlatform(
                        WebSettings.getDefaultUserAgent(this@QRScanActivity),
                    ),
                    payload = payload,
                    scannedCode = SecretValue.of(qr),
                )
            } catch (cause: CancellationException) {
                throw cause
            } catch (cause: Exception) {
                showCheckInError("내부 오류가 발생했습니다: ${failureLocation(cause)}")
                return@launch
            }
            when (result) {
                QrCheckInResult.Success -> {
                    performResultHaptic(HapticFeedbackConstants.CONFIRM)
                    showDialog("출석 체크 성공", "정상적으로 출석 처리 되었습니다.")
                }
                is QrCheckInResult.Rejected -> {
                    performResultHaptic(HapticFeedbackConstants.REJECT)
                    showDialog("출석 체크 실패", result.messages.joinToString(" "))
                }
                QrCheckInResult.SessionExpired -> showCheckInError(
                    "로그인 세션이 만료되었습니다. 앱을 재시작한 후 다시 시도해보세요.",
                )
                QrCheckInResult.Timeout -> showCheckInError("서버 응답 시간이 초과되었습니다.")
                QrCheckInResult.NetworkFailure -> showCheckInError("네트워크 연결을 확인해주세요.")
                is QrCheckInResult.HttpFailure -> showCheckInError("서버 오류: ${result.statusCode}")
                QrCheckInResult.EmptyResponse -> showCheckInError("응답 내용이 비어있습니다.")
                QrCheckInResult.MalformedResponse -> showCheckInError("서버 응답을 처리하지 못했습니다.")
            }
        }
    }

    private fun performResultHaptic(feedbackConstant: Int) {
        window.decorView.performHapticFeedback(feedbackConstant)
    }

    private fun showCheckInError(message: String) {
        showDialog("오류 발생", "출석 체크 중 오류가 발생했습니다. $message")
    }

    private fun failureLocation(cause: Exception): String {
        val frame = cause.stackTrace.firstOrNull {
            it.className.startsWith("com.icecream.kwklasplus")
        } ?: cause.stackTrace.firstOrNull()
        return buildString {
            append(cause.javaClass.simpleName)
            frame?.let {
                append("_")
                append(it.className.substringAfterLast('.'))
                append("_")
                append(it.methodName)
                append("_")
                append(it.lineNumber)
            }
        }
    }

    private fun showDialog(title: String, message: String) {
        if (!isFinishing) {
            MaterialAlertDialogBuilder(this)
                .setTitle(title)
                .setMessage(message)
                .setPositiveButton("확인") { _, _ -> finish() }
                .show()
        }
    }

    private companion object {
        const val IN_APP_SCANNER = "qr_in_app_scanner"
    }
}
