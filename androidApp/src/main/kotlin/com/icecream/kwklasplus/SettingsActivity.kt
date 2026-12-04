package com.icecream.kwklasplus

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.ui.Modifier
import androidx.compose.ui.Alignment
import com.icecream.kwklasplus.feature.auth.ContextualSetup
import com.icecream.kwklasplus.feature.auth.SetupSuggestion
import com.icecream.kwklasplus.feature.auth.SetupSuggestionCard

import android.R.attr.data
import android.app.Activity
import android.content.Intent
import android.content.SharedPreferences
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Bundle
import android.view.HapticFeedbackConstants
import android.webkit.JsResult
import android.webkit.WebChromeClient
import android.webkit.WebView
import android.webkit.WebViewClient
import android.widget.Toast
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.result.contract.ActivityResultContracts
import androidx.appcompat.app.AppCompatActivity
import androidx.appcompat.app.AppCompatDelegate
import androidx.core.view.ViewCompat
import androidx.core.view.WindowInsetsCompat
import com.google.android.material.dialog.MaterialAlertDialogBuilder
import androidx.lifecycle.lifecycleScope
import com.icecream.kwklasplus.modal.LibraryQRSettingsBottomSheetDialog
import com.icecream.kwklasplus.modal.YearHakgiBottomSheetDialog
import com.icecream.kwklasplus.manager.AppLockManager
import com.icecream.kwklasplus.platform.biometric.AndroidBiometricAvailability
import com.icecream.kwklasplus.core.web.JavaScriptArgument
import com.icecream.kwklasplus.core.web.LegacyWebCallback
import com.icecream.kwklasplus.core.web.LegacyWebScripts
import com.icecream.kwklasplus.core.lock.AppLockSettings
import com.icecream.kwklasplus.core.platform.BiometricPurpose
import com.icecream.kwklasplus.core.platform.PlatformActionResult
import com.icecream.kwklasplus.core.bridge.BridgeSurface
import com.icecream.kwklasplus.platform.web.AndroidBridgeMessageAdapter
import com.icecream.kwklasplus.platform.web.AndroidWebSurface
import com.icecream.kwklasplus.platform.web.AndroidWebSurfaceClient
import com.icecream.kwklasplus.platform.bridge.legacy.SettingsLegacyBridgeCommandHandler
import com.icecream.kwklasplus.platform.bridge.legacy.SettingsLegacySynchronousBridgeCommandHandler
import com.icecream.kwklasplus.core.platform.openValidatedExternalDestination
import kotlinx.coroutines.launch
import com.icecream.kwklasplus.ui.theme.KlasPlusTheme
import com.icecream.kwklasplus.ui.web.ComposeWebViewHost


class SettingsActivity : AppCompatActivity() {
    private var enablingFromSuggestion = false
    private val contextualSetup by lazy { ContextualSetup(appPreferences) }
    var appVersion: String = ""
    lateinit var webView: WebView
    lateinit var sharedPreferences: SharedPreferences
    var currentAppTheme: String = "system"
    var savedYearHakgi: String = ""
    lateinit var savedYearHakgiList: Array<String>
    var isDisablingProcess = false
    private var hasPasswordCache = false
    private var bridgeMessageAdapter: AndroidBridgeMessageAdapter? = null
    private var webSurface: AndroidWebSurface? = null

    val lockSetupLauncher = registerForActivityResult(ActivityResultContracts.StartActivityForResult()) { result ->
        if (result.resultCode != RESULT_OK) {
            val currentEnabled = AppLockManager.isAppLockEnabled(this)
            webView.executeWebScript(
                LegacyWebScripts.call(
                    LegacyWebCallback.APP_LOCK_SETTING_CHANGED,
                    JavaScriptArgument.BooleanValue(currentEnabled),
                ),
            )
            Toast.makeText(this, "인증이 취소되었습니다.", Toast.LENGTH_SHORT).show()
        } else {
            val disabling = isDisablingProcess
            val enabling = enablingFromSuggestion
            lifecycleScope.launch {
                try {
                    if (disabling) {
                        AppLockManager.setAppLockEnabled(this@SettingsActivity, false)
                        Toast.makeText(this@SettingsActivity, "앱 잠금이 비활성화되고 비밀번호가 초기화되었습니다.", Toast.LENGTH_SHORT).show()
                    }
                    if (enabling && AppLockManager.hasPassword(this@SettingsActivity)) {
                        AppLockManager.setAppLockEnabled(this@SettingsActivity, true)
                        AppLockManager.isUnlocked = true
                    }
                    hasPasswordCache = AppLockManager.hasPassword(this@SettingsActivity)
                    webView.executeWebScript(LegacyWebScripts.appLockSettingChanged(currentAppLockSettings()))
                    webView.evaluateJavascript("document.dispatchEvent(new Event('visibilitychange'));", null)
                } catch (_: Exception) {
                    Toast.makeText(this@SettingsActivity, "앱 잠금 설정을 변경하지 못했어요.", Toast.LENGTH_SHORT).show()
                }
            }
        }
        isDisablingProcess = false
        enablingFromSuggestion = false
    }

    override fun onSaveInstanceState(outState: Bundle) {
        outState.putBoolean("enabling_from_suggestion", enablingFromSuggestion)
        super.onSaveInstanceState(outState)
    }

    override fun onResume() {
        super.onResume()
        appDependencies.reminders.foreground()
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enablingFromSuggestion = savedInstanceState?.getBoolean("enabling_from_suggestion") ?: false
        sharedPreferences = appPreferences
        currentAppTheme = sharedPreferences.getString(AppPrefs.APP_THEME, "system").toString()
        savedYearHakgi = sharedPreferences.getString(AppPrefs.YEAR_HAKGI, "").toString()
        savedYearHakgiList = sharedPreferences.getString(AppPrefs.YEAR_HAKGI_LIST, "")
            .orEmpty()
            .split("&")
            .toTypedArray()

        val pInfo: PackageInfo =
            baseContext.packageManager.getPackageInfo(baseContext.packageName, 0)
        appVersion = pInfo.versionName.toString()

        webView = AppWebView(this)
        webSurface = AndroidWebSurface(webView)
        setContent {
            KlasPlusTheme {
                Box(Modifier.fillMaxSize()) {
                    ComposeWebViewHost(
                        webView = webView,
                        isLoading = false,
                        title = "설정",
                    )
                    SetupSuggestionCard(contextualSetup, {
                        lifecycleScope.launch {
                            enablingFromSuggestion = true
                            val mode = if (AppLockManager.hasPassword(this@SettingsActivity)) "VERIFY" else "SET"
                            lockSetupLauncher.launch(Intent(this@SettingsActivity, LockActivity::class.java).putExtra("MODE", mode))
                        }
                    }, Modifier.align(Alignment.BottomCenter).navigationBarsPadding())
                }
            }
        }
        lifecycleScope.launch {
            try { contextualSetup.offer(SetupSuggestion.AppLock, AppLockManager.isAppLockEnabled(this@SettingsActivity)) }
            catch (cause: Exception) { if (cause is kotlinx.coroutines.CancellationException) throw cause }
        }
        val bridgeDelegate = SettingsBridgeDelegate(this)
        webView.configureAppWebView(
            allowFileAccess = true,
            allowContentAccess = true,
            javaScriptCanOpenWindowsAutomatically = true,
            disableScrollBars = false
        )
        bridgeMessageAdapter = AndroidBridgeMessageAdapter(
            webView,
            BridgeSurface.SETTINGS,
            lifecycleScope,
            appDependencies.reminders.wrap(this, SettingsLegacyBridgeCommandHandler(bridgeDelegate)),
            SettingsLegacySynchronousBridgeCommandHandler(bridgeDelegate),
        ).also { it.install() }
        try {
            val version = pInfo.longVersionCode
            webView.settings.userAgentString += " AndroidApp_v${version}"
        } catch (e: PackageManager.NameNotFoundException) {
            e.printStackTrace()
        }

        webView.webChromeClient = object : WebChromeClient() {
            override fun onJsAlert(
                view: WebView?,
                url: String?,
                message: String?,
                result: JsResult?
            ): Boolean {
                runOnUiThread {
                    val builder = MaterialAlertDialogBuilder(this@SettingsActivity)
                    builder.setTitle("안내")
                        .setMessage(message)
                        .setPositiveButton("확인") { dialog, id ->
                            result?.confirm()
                        }
                        .setCancelable(false)
                        .show()
                }
                return true
            }

            override fun onJsConfirm(
                view: WebView?,
                url: String?,
                message: String?,
                result: JsResult?
            ): Boolean {
                runOnUiThread {
                    val builder = MaterialAlertDialogBuilder(this@SettingsActivity)
                    builder.setTitle("안내")
                        .setMessage(message)
                        .setPositiveButton("확인") { dialog, id ->
                            result?.confirm()
                        }
                        .setNegativeButton("취소") { dialog, id ->
                            result?.cancel()
                        }
                        .setCancelable(false)
                        .show()
                }
                return true
            }
        }
        webView.webViewClient = AndroidWebSurfaceClient(requireNotNull(webSurface))

        lifecycleScope.launch {
            try {
                hasPasswordCache = AppLockManager.hasPassword(this@SettingsActivity)
                webView.loadUrl(AppUrls.SETTINGS)
            } catch (_: Exception) {
                Toast.makeText(this@SettingsActivity, "앱 잠금 설정을 불러오지 못했어요.", Toast.LENGTH_SHORT).show()
                finish()
            }
        }
    }


    fun openYearHakgiBottomSheetDialog(isUpdate: Boolean = false) {
        val yearHakgiDialog = YearHakgiBottomSheetDialog(savedYearHakgiList, isUpdate).apply {
            setSpeedSelectionListener(object : YearHakgiBottomSheetDialog.YearHakgiSelectionListener {
                override fun onYearHakgiSelected(value: String) {
                    updateYearHakgi(value)
                }
            })
        }

        yearHakgiDialog.show(supportFragmentManager, YearHakgiBottomSheetDialog.TAG)
    }

    private fun updateYearHakgi(selectedYearHakgi: String) {
        savedYearHakgi = selectedYearHakgi
        val editor: SharedPreferences.Editor = sharedPreferences.edit()
        editor.putString(AppPrefs.YEAR_HAKGI, selectedYearHakgi)
        editor.apply()
        webView.executeWebScript(
            LegacyWebScripts.call(
                LegacyWebCallback.RECEIVE_YEAR_SEMESTER,
                JavaScriptArgument.Text(selectedYearHakgi),
            ),
        )
    }

    fun notifyBiometricSettingChanged(enabled: Boolean) {
        webView.executeWebScript(
            LegacyWebScripts.call(
                LegacyWebCallback.BIOMETRIC_SETTING_CHANGED,
                JavaScriptArgument.BooleanValue(enabled),
            ),
        )
    }

    fun currentAppLockSettings(): AppLockSettings = AppLockSettings(
        enabled = AppLockManager.isAppLockEnabled(this),
        biometricEnabled = AppLockManager.isBiometricEnabled(this),
        hasPassword = hasPasswordCache,
    )
    override fun onDestroy() {
        webSurface?.dispose()
        webSurface = null
        bridgeMessageAdapter?.dispose()
        bridgeMessageAdapter = null
        if (::webView.isInitialized) webView.destroyOwnedWebView()
        super.onDestroy()
    }
}

class SettingsBridgeDelegate(private val activity: SettingsActivity) {
    fun completePageLoad() {
        activity.runOnUiThread {
            activity.webView.executeWebScript(
                LegacyWebScripts.call(
                    LegacyWebCallback.RECEIVE_THEME,
                    JavaScriptArgument.Text(activity.currentAppTheme),
                ),
            )
            activity.webView.executeWebScript(
                LegacyWebScripts.call(
                    LegacyWebCallback.RECEIVE_YEAR_SEMESTER,
                    JavaScriptArgument.Text(activity.savedYearHakgi),
                ),
            )
            activity.webView.executeWebScript(
                LegacyWebScripts.call(
                    LegacyWebCallback.RECEIVE_VERSION,
                    JavaScriptArgument.Text(activity.appVersion),
                ),
            )
        }
    }

    fun changeAppTheme(type: String) {
        activity.runOnUiThread {
            activity.currentAppTheme = type
            when (type) {
                "dark" -> AppCompatDelegate.setDefaultNightMode(AppCompatDelegate.MODE_NIGHT_YES)
                "light" -> AppCompatDelegate.setDefaultNightMode(AppCompatDelegate.MODE_NIGHT_NO)
                "system" -> AppCompatDelegate.setDefaultNightMode(AppCompatDelegate.MODE_NIGHT_FOLLOW_SYSTEM)
                else -> return@runOnUiThread
            }
            with(activity.appPreferences.edit()) {
                putString(AppPrefs.APP_THEME, type)
                apply()
            }
        }
    }

    fun openYearHakgiSelectModal() {
        activity.runOnUiThread {
            activity.openYearHakgiBottomSheetDialog()
        }
    }

    fun openLibraryQRSettingsModal() {
        activity.runOnUiThread {
            val settingsModal = LibraryQRSettingsBottomSheetDialog()
            settingsModal.show(activity.supportFragmentManager, "LibraryQRSettingsModal")
        }
    }

    fun openExternalLink(link: String) {
        activity.runOnUiThread {
            activity.openValidatedExternalDestination(link)
        }
    }

    fun performHapticFeedback(type: String) {
        activity.runOnUiThread {
            activity.appDependencies.haptics(activity.webView).performLegacy(type)
        }
    }

    fun setAppLockEnabled(enabled: Boolean) {
        activity.runOnUiThread {
            if (enabled) {
                activity.isDisablingProcess = false
                setAppLockPassword()
            } else {
                activity.isDisablingProcess = true
                val intent = Intent(activity, LockActivity::class.java).apply {
                    putExtra("MODE", "VERIFY")
                }
                activity.lockSetupLauncher.launch(intent)
            }
        }
    }

    fun setAppLockPassword() {
        activity.runOnUiThread {
            activity.lifecycleScope.launch {
                try {
                    val mode = if (AppLockManager.hasPassword(activity)) "CHANGE" else "SET"
                    val intent = Intent(activity, LockActivity::class.java).apply {
                        putExtra("MODE", mode)
                    }
                    activity.lockSetupLauncher.launch(intent)
                } catch (_: Exception) {
                    Toast.makeText(activity, "앱 잠금 정보를 확인하지 못했어요.", Toast.LENGTH_SHORT).show()
                }
            }
        }
    }

    fun setBiometricEnabled(enabled: Boolean) {
        activity.runOnUiThread {
            if (enabled) {
                val errorMessage = AndroidBiometricAvailability.errorMessage(activity)
                if (errorMessage != null) {
                    Toast.makeText(activity, errorMessage, Toast.LENGTH_LONG).show()
                    activity.notifyBiometricSettingChanged(false)
                    return@runOnUiThread
                }

                activity.lifecycleScope.launch {
                    when (
                        activity.appDependencies.biometrics(activity)
                            .authenticate(BiometricPurpose.ENABLE_BIOMETRICS)
                    ) {
                        PlatformActionResult.Success -> {
                            AppLockManager.setBiometricEnabled(activity, true)
                            Toast.makeText(activity, "생체인증이 활성화되었습니다.", Toast.LENGTH_SHORT).show()
                            activity.notifyBiometricSettingChanged(true)
                        }
                        else -> {
                            activity.notifyBiometricSettingChanged(false)
                        }
                    }
                }
            } else {
                activity.lifecycleScope.launch {
                    AppLockManager.setBiometricEnabled(activity, false)
                    Toast.makeText(activity, "생체인증이 비활성화되었습니다.", Toast.LENGTH_SHORT).show()
                    activity.notifyBiometricSettingChanged(false)
                }
            }
        }
    }

    fun getAppLockSettings(): String {
        return activity.currentAppLockSettings().toLegacyJson()
    }
}
