package com.icecream.kwklasplus

import com.icecream.kwklasplus.feature.auth.ContextualSetup
import com.icecream.kwklasplus.feature.auth.SetupSuggestion
import com.icecream.kwklasplus.feature.auth.SetupSuggestionCard
import androidx.compose.foundation.layout.padding
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp

import android.annotation.SuppressLint
import android.content.Intent
import android.content.SharedPreferences
import android.content.pm.ActivityInfo
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.content.res.Configuration
import android.graphics.Color
import android.graphics.Rect
import android.graphics.drawable.Drawable
import android.net.Uri
import android.os.Bundle
import android.util.DisplayMetrics
import android.util.Log
import android.view.Gravity
import android.view.HapticFeedbackConstants
import android.view.MenuInflater
import android.view.MenuItem
import android.view.Surface
import android.view.View
import android.view.ViewGroup
import android.view.WindowManager
import android.webkit.JsResult
import android.webkit.WebChromeClient
import android.webkit.WebSettings
import android.webkit.WebView
import android.webkit.WebViewClient
import java.util.concurrent.atomic.AtomicBoolean
import android.widget.Button
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.PopupMenu
import android.widget.TextView
import android.widget.Toast
import android.window.OnBackInvokedDispatcher
import androidx.activity.OnBackPressedCallback
import androidx.activity.SystemBarStyle
import androidx.activity.compose.setContent
import androidx.activity.result.contract.ActivityResultContracts
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.annotation.DrawableRes
import androidx.annotation.Nullable
import androidx.appcompat.app.AppCompatActivity
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.core.content.ContextCompat
import androidx.fragment.app.DialogFragment
import androidx.lifecycle.lifecycleScope
import com.icecream.kwklasplus.feature.auth.LoginFunnelStatus
import com.icecream.kwklasplus.ui.navigation.shouldLoadHomeTab
import com.icecream.kwklasplus.core.platform.SecureKey
import com.icecream.kwklasplus.core.bridge.BridgeSurface
import com.icecream.kwklasplus.platform.web.AndroidBridgeMessageAdapter
import com.icecream.kwklasplus.platform.bridge.legacy.HomeLegacyBridgeCommandHandler
import com.icecream.kwklasplus.platform.web.AndroidWebSurface
import com.icecream.kwklasplus.platform.web.CalendarBottomSheetImeCoordinator
import com.icecream.kwklasplus.platform.navigation.openLectureRoute
import com.icecream.kwklasplus.platform.navigation.openWebRoute
import com.icecream.kwklasplus.platform.navigation.openTaskRoute
import com.icecream.kwklasplus.platform.navigation.openBoardViewRoute
import com.icecream.kwklasplus.core.search.SearchBatch
import com.icecream.kwklasplus.core.search.SearchSnapshot
import com.icecream.kwklasplus.core.platform.openValidatedExternalDestination
import com.google.android.gms.common.util.DeviceProperties.isTablet
import com.google.android.material.datepicker.MaterialDatePicker
import com.google.android.material.dialog.MaterialAlertDialogBuilder
import com.google.android.material.navigation.NavigationBarView
import com.google.android.material.snackbar.Snackbar
import com.google.android.material.timepicker.MaterialTimePicker
import com.google.android.material.timepicker.TimeFormat
import com.google.android.play.core.appupdate.AppUpdateManager
import com.google.android.play.core.appupdate.AppUpdateManagerFactory
import com.google.android.play.core.appupdate.AppUpdateOptions
import com.google.android.play.core.install.InstallStateUpdatedListener
import com.google.android.play.core.install.model.AppUpdateType
import com.google.android.play.core.install.model.InstallStatus
import com.google.android.play.core.install.model.UpdateAvailability
import com.icecream.kwklasplus.core.academic.AcademicSubject
import com.icecream.kwklasplus.core.academic.AcademicTermKey
import com.icecream.kwklasplus.core.academic.AcademicTermsResult
import com.icecream.kwklasplus.core.diagnostics.*
import com.icecream.kwklasplus.core.academic.DeadlinesResult
import com.icecream.kwklasplus.core.academic.DeadlinesWebCodec
import com.icecream.kwklasplus.core.academic.TimetableResult
import com.icecream.kwklasplus.core.academic.TimetableWebCodec
import com.icecream.kwklasplus.core.attendance.QrAttendancePayloadCodec
import com.icecream.kwklasplus.core.attendance.QrPreparationRequest
import com.icecream.kwklasplus.core.attendance.QrPreparationResult
import com.icecream.kwklasplus.core.attendance.QrScanLaunchGuard
import com.icecream.kwklasplus.core.network.KlasUserAgent
import com.icecream.kwklasplus.core.platform.PlatformActionResult
import com.icecream.kwklasplus.core.profile.IdCardQrRequest
import com.icecream.kwklasplus.core.profile.IdCardQrResult
import com.icecream.kwklasplus.core.library.LibraryQrResult
import com.icecream.kwklasplus.core.security.SecretValue
import com.icecream.kwklasplus.core.session.SessionResult
import com.icecream.kwklasplus.core.web.JavaScriptArgument
import com.icecream.kwklasplus.core.web.KlasWebAutomationScripts
import com.icecream.kwklasplus.core.web.LegacyWebCallback
import com.icecream.kwklasplus.core.web.LegacyWebScripts
import com.icecream.kwklasplus.core.web.NativeHomeTabScripts
import com.icecream.kwklasplus.modal.LibraryQRModal
import com.icecream.kwklasplus.modal.LibraryQRSettingsBottomSheetDialog
import com.icecream.kwklasplus.modal.MenuBottomSheetDialog
import com.icecream.kwklasplus.modal.YearHakgiBottomSheetDialog
import com.icecream.kwklasplus.ui.theme.KlasPlusTheme
import com.icecream.kwklasplus.ui.navigation.NativeHomeNavigation
import com.icecream.kwklasplus.ui.dialog.ComposeLoadingDialog
import com.icecream.kwklasplus.ui.web.ComposePlatformViewHost
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.Runnable
import kotlinx.coroutines.launch
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withContext
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Locale
import kotlin.coroutines.resume
import kotlin.system.exitProcess

private const val VIEWPORT_LAYOUT_RETRY_LIMIT = 12

class HomeActivity : AppCompatActivity() {
    companion object {
        const val ACTION_OPEN_LIBRARY_SETTINGS = "com.icecream.kwklasplus.OPEN_LIBRARY_SETTINGS"
    }

    private fun redirectToLoginIfSetupIncomplete(): Boolean {
        if (isFinishing) return true
        if (!LoginFunnelStatus.blocksHome(appPreferences.getString(LoginFunnelStatus.KEY, null))) return false
        startActivity(Intent(this, LoginActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP))
        finish()
        return true
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        if (redirectToLoginIfSetupIncomplete()) return
        if (intent.action == ACTION_OPEN_LIBRARY_SETTINGS &&
            com.icecream.kwklasplus.manager.AppLockManager.isAppLockEnabled(this) &&
            !com.icecream.kwklasplus.manager.AppLockManager.isUnlocked
        ) {
            startActivity(Intent(this, LockActivity::class.java).apply {
                putExtra("MODE", "UNLOCK")
                addFlags(Intent.FLAG_ACTIVITY_REORDER_TO_FRONT)
            })
        }
    }

    override fun onResumeFragments() {
        super.onResumeFragments()
        showLibrarySettingsIfRequested()
    }

    private fun showLibrarySettingsIfRequested() {
        if (!::webView.isInitialized) return
        if (isFinishing || intent.action != ACTION_OPEN_LIBRARY_SETTINGS) return
        if (com.icecream.kwklasplus.core.demo.DemoSession.active) {
            intent.action = null
            openWebRoute("${AppUrls.KLAS_PLUS_BASE}/demo?feature=qr", null)
            return
        }
        if (com.icecream.kwklasplus.manager.AppLockManager.isAppLockEnabled(this) &&
            !com.icecream.kwklasplus.manager.AppLockManager.isUnlocked
        ) return
        if (supportFragmentManager.findFragmentByTag(LibraryQRSettingsBottomSheetDialog.TAG) == null) {
            LibraryQRSettingsBottomSheetDialog().show(
                supportFragmentManager, LibraryQRSettingsBottomSheetDialog.TAG,
            )
        }
        intent.action = null
    }

    private val qrScanLaunchGuard = QrScanLaunchGuard()
    private val qrScanLauncher = registerForActivityResult(
        ActivityResultContracts.StartActivityForResult(),
    ) {
        qrScanLaunchGuard.release()
    }
    @SuppressLint("MissingInflatedId")
    lateinit var webView: WebView
    private lateinit var webViewContainer: FrameLayout
    internal var currentTab by mutableStateOf("") // "feed", "timetable", "calendar", "menu"
    private val searchScope = java.util.UUID.randomUUID().toString()
    private var searchSnapshot: SearchSnapshot? = null
    var isSearchOverlayOpen by mutableStateOf(false)

    fun publishSearchData() {
        val snapshot = searchSnapshot?.takeIf { it.term == yearHakgi } ?: SearchSnapshot(searchScope, yearHakgi, deadlineRequestVersion, emptyList())
        webView.executeWebScript(NativeHomeTabScripts.searchData(snapshot.encode()))
    }

    fun openSearchBoard(kind: String, term: String, courseId: String, boardNo: String, masterNo: String) {
        val snapshot = searchSnapshot ?: return
        if (term != yearHakgi || snapshot.term != term || snapshot.batches.none { it.courseId == courseId }) return
        if (!Regex("[0-9]{1,20}").matches(boardNo) || !Regex("[0-9A-Za-z_-]{1,64}").matches(masterNo)) return
        val path = when (kind) {
            "notice" -> "d052b8f845784c639f036b102fdc3023"
            "material" -> "6972896bfe72408eb72926780e85d041"
            else -> return
        }
        openBoardViewRoute(path, boardNo, masterNo, courseId, term, sessionIdForOtherClass)
    }
    private var deadlineRequestVersion=0L
    private var feedInjectionVersion=0L
    private var feedRefreshJob: Job? = null
    private var timetableForWebview: String = ""
    lateinit var sessionIdForOtherClass: String
    lateinit var loadingDialog: ComposeLoadingDialog
    lateinit var yearHakgiList: Array<String>
    var yearHakgi: String = ""
    var isOpenWebViewBottomSheet by mutableStateOf(false)
    lateinit var onBackPressedCallback: OnBackPressedCallback
    var main: View? = null
    private var isInitialPageLoading by mutableStateOf(true)
    private var backPressedTime: Long = 0L
    private var originalBrightness: Float = -1f
    var isIdCardModalActive: Boolean = false
    private var isBrightnessCaptured: Boolean = false
    private var bridgeMessageAdapter: AndroidBridgeMessageAdapter? = null
    private var webSurface: AndroidWebSurface? = null
    private var isViewportSyncInProgress = false
    private var isViewportSyncPending = false
    private var isViewportSyncDisposed = false
    private var calendarBottomSheetImeCoordinator: CalendarBottomSheetImeCoordinator? = null

    private lateinit var appUpdateManager: AppUpdateManager
    private var appUpdateSnackbar: Snackbar? = null
    private val MY_REQUEST_CODE = 1001

    private val installStateUpdatedListener = InstallStateUpdatedListener { state ->
        if (state.installStatus() == InstallStatus.DOWNLOADED) {
            popupSnackbarForCompleteUpdate()
        }
    }

    private var bottomNavigationSize by mutableStateOf(IntSize.Zero)
    private val contextualSetup by lazy { ContextualSetup(appPreferences) }
    private val contextualLockSetup = registerForActivityResult(androidx.activity.result.contract.ActivityResultContracts.StartActivityForResult()) { result ->
        if (result.resultCode == android.app.Activity.RESULT_OK) {
            lifecycleScope.launch {
                if (com.icecream.kwklasplus.manager.AppLockManager.hasPassword(this@HomeActivity)) {
                    com.icecream.kwklasplus.manager.AppLockManager.setAppLockEnabled(this@HomeActivity, true)
                    com.icecream.kwklasplus.manager.AppLockManager.isUnlocked = true
                    Toast.makeText(this@HomeActivity, "앱 잠금이 설정되었어요.", Toast.LENGTH_SHORT).show()
                }
            }
        }
    }

    private fun offerSetup(kind: SetupSuggestion) {
        if (com.icecream.kwklasplus.core.demo.DemoSession.active) return
        lifecycleScope.launch {
            try {
                val configured = when (kind) {
                    SetupSuggestion.Notifications -> appDependencies.reminders.consent.state().enabled
                    SetupSuggestion.Library -> !appPreferences.getString(AppPrefs.LIBRARY_STD_NUMBER, null).isNullOrBlank() &&
                        !appPreferences.getString(AppPrefs.LIBRARY_PHONE, null).isNullOrBlank() &&
                        !encryptedPreferences.getString(AppPrefs.LIBRARY_PASSWORD, null).isNullOrBlank()
                    SetupSuggestion.AppLock -> com.icecream.kwklasplus.manager.AppLockManager.isAppLockEnabled(this@HomeActivity)
                }
                contextualSetup.offer(kind, configured)
            } catch (cause: Exception) {
                if (cause is kotlinx.coroutines.CancellationException) throw cause
            }
        }
    }

    private fun openSuggestedSetup(kind: SetupSuggestion) {
        when (kind) {
            SetupSuggestion.Library -> LibraryQRSettingsBottomSheetDialog().show(supportFragmentManager, LibraryQRSettingsBottomSheetDialog.TAG)
            SetupSuggestion.AppLock -> lifecycleScope.launch {
                val mode = if (com.icecream.kwklasplus.manager.AppLockManager.hasPassword(this@HomeActivity)) "VERIFY" else "SET"
                contextualLockSetup.launch(Intent(this@HomeActivity, LockActivity::class.java).putExtra("MODE", mode))
            }
            SetupSuggestion.Notifications -> lifecycleScope.launch {
                try {
                    appDependencies.reminders.consent.request(true, com.icecream.kwklasplus.core.notification.ReminderSettingsUi { attempt ->
                        startActivity(Intent(this@HomeActivity, com.icecream.kwklasplus.notification.DeadlineNotificationSettingsActivity::class.java)
                            .putExtra("consent_attempt", attempt).putExtra("contextual_setup", true))
                        true
                    })
                } catch (cause: Exception) {
                    if (cause is kotlinx.coroutines.CancellationException) throw cause
                    Toast.makeText(this@HomeActivity, "알림 설정을 시작하지 못했어요. 설정에서 다시 시도해주세요.", Toast.LENGTH_SHORT).show()
                }
            }
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (redirectToLoginIfSetupIncomplete()) return

        if (com.icecream.kwklasplus.manager.AppLockManager.isAppLockEnabled(this) && !com.icecream.kwklasplus.manager.AppLockManager.isUnlocked) {
            val lockIntent = Intent(this, LockActivity::class.java).apply {
                putExtra("MODE", "UNLOCK")
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_REORDER_TO_FRONT)
            }
            startActivity(lockIntent)
        }

        onBackPressedCallback = object : OnBackPressedCallback(true) {
            override fun handleOnBackPressed() {
                if (isOpenWebViewBottomSheet) {
                    webView.executeWebScript(KlasWebAutomationScripts.closeBottomSheet())
                } else if (isSearchOverlayOpen) {
                    webView.executeWebScript(NativeHomeTabScripts.closeSearch())
                } else {
                    if (System.currentTimeMillis() > backPressedTime + 2000) {
                        backPressedTime = System.currentTimeMillis()
                        Toast.makeText(this@HomeActivity, "한 번 더 뒤로 가면 앱이 꺼져요.", Toast.LENGTH_SHORT).show()
                    } else {
                        finishAffinity()
                        exitProcess(0)
                    }
                }
            }
        }
        onBackPressedDispatcher.addCallback(onBackPressedCallback)


        lockPortraitOnPhone()

        appUpdateManager = AppUpdateManagerFactory.create(this)
        lifecycleScope.launch {
            val sessionId = restoreSessionId() ?: return@launch
            sessionIdForOtherClass = sessionId
            startHome(sessionId)
        }
    }

    private fun startHome(sessionId: String) {
        webView = AppWebView(this)
        webViewContainer = FrameLayout(this).apply {
            addView(
                webView,
                FrameLayout.LayoutParams(
                    FrameLayout.LayoutParams.MATCH_PARENT,
                    FrameLayout.LayoutParams.MATCH_PARENT,
                ),
            )
        }
        val darkTheme = resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK == Configuration.UI_MODE_NIGHT_YES
        enableEdgeToEdge(
            navigationBarStyle = if (darkTheme) {
                SystemBarStyle.dark(Color.TRANSPARENT)
            } else {
                SystemBarStyle.light(Color.TRANSPARENT, Color.TRANSPARENT)
            },
        )
        window.isNavigationBarContrastEnforced = false
        setContent {
            KlasPlusTheme {
                val density = LocalDensity.current
                Box(Modifier.fillMaxSize()) {
                    ComposePlatformViewHost(
                        contentView = webViewContainer,
                        isLoading = isInitialPageLoading,
                        contentTag = "compose_web_view",
                        applyImePadding = false,
                        drawBehindNavigationBar = true,
                    )
                    if (!isInitialPageLoading && currentTab.isNotEmpty() && !isOpenWebViewBottomSheet && !isSearchOverlayOpen &&
                        !isIdCardModalActive && bottomNavigationSize.height > 0 &&
                        (contextualSetup.suggestion != SetupSuggestion.Library || currentTab == "menu") &&
                        (!com.icecream.kwklasplus.manager.AppLockManager.isAppLockEnabled(this@HomeActivity) ||
                            com.icecream.kwklasplus.manager.AppLockManager.isUnlocked)) {
                        SetupSuggestionCard(contextualSetup, ::openSuggestedSetup,
                            Modifier.align(Alignment.BottomCenter)
                                .padding(bottom = with(density) { bottomNavigationSize.height.toDp() }), verticalPadding = 0.dp)
                    }
                    if (!isInitialPageLoading && currentTab.isNotEmpty() && !isOpenWebViewBottomSheet && !isSearchOverlayOpen) {
                        Box(Modifier.align(Alignment.BottomCenter).onSizeChanged { bottomNavigationSize = it }) {
                            NativeHomeNavigation(currentTab, ::selectNativeTab)
                        }
                    }
                }
            }
        }
        main = findViewById(android.R.id.content)
        calendarBottomSheetImeCoordinator = main?.let { root ->
            CalendarBottomSheetImeCoordinator(
                rootView = root,
                density = resources.displayMetrics.density,
                onFooterInsetChanged = { insetCssPx ->
                    webView.executeWebScript(
                        KlasWebAutomationScripts.updateCalendarBottomSheetFooterInset(insetCssPx),
                    )
                },
            )
        }
        initSubjectList(sessionId)
        initLoadingDialog()
        ContextualSetup.recordLaunch(appPreferences)
        if (appPreferences.getInt(ContextualSetup.LAUNCH_COUNT, 0) >= 2) offerSetup(SetupSuggestion.AppLock)
        showLibrarySettingsIfRequested()

        // Play In-app Update
        appUpdateManager.registerListener(installStateUpdatedListener)
        checkForUpdates()
    }

    private suspend fun restoreSessionId(): String? =
        when (val result = appDependencies.sessionCoordinator.restore()) {
            is SessionResult.Active -> result.session.token.reveal()
            else -> {
                showLoginErrorToast()
                finish()
                startActivity(com.icecream.kwklasplus.widget.WidgetNavigation.forward(intent, Intent(this@HomeActivity, MainActivity::class.java)))
                null
            }
        }

    private fun checkForUpdates() {
        val appUpdateInfoTask = appUpdateManager.appUpdateInfo
        appUpdateInfoTask.addOnSuccessListener { appUpdateInfo ->
            if (appUpdateInfo.installStatus() == InstallStatus.DOWNLOADED) {
                popupSnackbarForCompleteUpdate()
                return@addOnSuccessListener
            }
            if (appUpdateInfo.updateAvailability() == UpdateAvailability.UPDATE_AVAILABLE
                && appUpdateInfo.isUpdateTypeAllowed(AppUpdateType.FLEXIBLE)
            ) {
                appUpdateManager.startUpdateFlowForResult(
                    appUpdateInfo,
                    this,
                    AppUpdateOptions.newBuilder(AppUpdateType.FLEXIBLE).build(),
                    MY_REQUEST_CODE
                )
            }
        }
    }

    private fun popupSnackbarForCompleteUpdate() {
        if (appUpdateSnackbar?.isShown == true) return
        val snackbar = Snackbar.make(
            main ?: webView,
            "업데이트 다운로드가 완료되었습니다.",
            Snackbar.LENGTH_INDEFINITE
        )
        snackbar.setAction("설치") {
            appUpdateManager.completeUpdate()
        }
        appUpdateSnackbar = snackbar
        snackbar.show()
    }

    override fun onActivityResult(
        requestCode: Int,
        resultCode: Int,
        data: Intent?
    ) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == 7777) { // 설정 창에서 이동한 경우 새로고침(변경사항 반영 필요)
            val savedYearHakgi = appPreferences.getString(AppPrefs.YEAR_HAKGI, "")
            if (!savedYearHakgi.isNullOrEmpty()) {
                updateYearHakgi(savedYearHakgi)
            }
        }
        if (requestCode == MY_REQUEST_CODE) {
            if (resultCode != RESULT_OK) {
                Log.d("HomeActivity", "Update flow failed! Result code: $resultCode")
            }
        }
    }

    override fun onResume() {
        super.onResume()
        if (redirectToLoginIfSetupIncomplete()) return
        appDependencies.reminders.foreground()
        appDependencies.academicWidgets.foreground()
        if (::webView.isInitialized && currentTab=="feed" && yearHakgi.isNotBlank())sendDeadlineAndTimetableToWebView()
        if (yearHakgi.isNotBlank()) {
            lifecycleScope.launch {
                val token = (appDependencies.sessionCoordinator.restore() as? SessionResult.Active)
                    ?.session?.token?.reveal()
                if (token != null) getTimetableData(token, reportSessionExpiry = false)
            }
        }
        if (::loadingDialog.isInitialized) hideLoading()

        appUpdateManager.appUpdateInfo.addOnSuccessListener { appUpdateInfo ->
            if (appUpdateInfo.installStatus() == InstallStatus.DOWNLOADED && ::webView.isInitialized) {
                popupSnackbarForCompleteUpdate()
            }
        }
    }

    override fun onPause() {
        super.onPause()
        if (isIdCardModalActive) {
            updateSecurityAndBrightness(false)
        }
    }

    override fun onDestroy() {
        isViewportSyncDisposed = true
        calendarBottomSheetImeCoordinator?.dispose()
        calendarBottomSheetImeCoordinator = null
        bridgeMessageAdapter?.dispose()
        bridgeMessageAdapter = null
        webSurface?.dispose()
        webSurface = null
        if (::webView.isInitialized) webView.destroyOwnedWebView()
        super.onDestroy()
        if (::appUpdateManager.isInitialized) {
            appUpdateManager.unregisterListener(installStateUpdatedListener)
        }
    }

    private fun initLoadingDialog() {
        loadingDialog = ComposeLoadingDialog(
            context = this,
            allowTouchesOutside = true,
        )
    }

    private fun showLoading() {
        if (!loadingDialog.isShowing) {
            try {
                loadingDialog.show()
            } catch (_: Exception) {
            }
        }
    }

    private fun hideLoading() {
        if (loadingDialog.isShowing) {
            try {
                loadingDialog.dismiss()
            } catch (_: Exception) {
            }
        }
    }

    fun switchToTab(tab: String, forceReload: Boolean = false) {
        if (!shouldLoadHomeTab(tab, currentTab, getCurrentTab(), forceReload)) {
            currentTab = tab
            if (tab == "menu") offerSetup(SetupSuggestion.Library)
            return
        }
        if (tab != "calendar") {
            calendarBottomSheetImeCoordinator?.setActive(false)
        }
        isSearchOverlayOpen = false
        currentTab = tab
        if (tab == "menu") offerSetup(SetupSuggestion.Library)
        val url = when (tab) {
            "feed" -> "${AppUrls.KLAS_PLUS_BASE}/feed?yearHakgi=${yearHakgi}"
            "timetable" -> "${AppUrls.KLAS_PLUS_BASE}/timetableTab?yearHakgi=${yearHakgi}"
            "calendar" -> "${AppUrls.KLAS_PLUS_BASE}/calendar?yearHakgi=${yearHakgi}"
            "menu" -> "${AppUrls.KLAS_PLUS_BASE}/profile"
            else -> "${AppUrls.KLAS_PLUS_BASE}/feed?yearHakgi=${yearHakgi}"
        }

        when (tab) {
            "timetable" -> setupTimetableWebViewClient()
            "calendar" -> setupCalendarWebViewClient()
            else -> setupDefaultWebViewClient()
        }
        webView.loadUrl(url)
        webView.executeWebScript(
            LegacyWebScripts.setLocalStorage("currentYearHakgi", yearHakgi),
        )

        runOnUiThread { webView.performHapticFeedback(HapticFeedbackConstants.CLOCK_TICK) }
    }

    private fun selectNativeTab(tab: String) {
        if (tab == currentTab) return
        val url = when (tab) {
            "feed" -> "${AppUrls.KLAS_PLUS_BASE}/feed?yearHakgi=$yearHakgi"
            "timetable" -> "${AppUrls.KLAS_PLUS_BASE}/timetableTab?yearHakgi=$yearHakgi"
            "calendar" -> "${AppUrls.KLAS_PLUS_BASE}/calendar?yearHakgi=$yearHakgi"
            "menu" -> "${AppUrls.KLAS_PLUS_BASE}/profile"
            else -> return
        }
        if (tab != "calendar") calendarBottomSheetImeCoordinator?.setActive(false)
        currentTab = tab
        if (tab == "menu") offerSetup(SetupSuggestion.Library)
        webView.executeWebScript(NativeHomeTabScripts.navigate(tab, url))
        webView.performHapticFeedback(HapticFeedbackConstants.CLOCK_TICK)
    }

    internal fun setCalendarBottomSheetImeHandling(active: Boolean) {
        calendarBottomSheetImeCoordinator?.setActive(active && currentTab == "calendar")
    }

    fun getCurrentTab(): String {
        if (webView.url?.contains("feed") == true) {
            return "feed"
        } else if (webView.url?.contains("timetable") == true) {
            return "timetable"
        } else if (webView.url?.contains("calendar") == true) {
            return "calendar"
        } else if (webView.url?.contains("profile") == true) {
            return "menu"
        } else {
            return ""
        }
    }

    fun injectDataIntoWebView() {
        webView.executeWebScript(
            LegacyWebScripts.setLocalStorage("currentYearHakgi", yearHakgi),
        )

        hideLoading()
        currentTab = getCurrentTab()
        if (currentTab == "menu") offerSetup(SetupSuggestion.Library)

        when (currentTab) {
            "feed" -> sendDeadlineAndTimetableToWebView()
            "timetable" -> {
                setupCalendarWebViewClient()
                val btnText = yearHakgi.replace(",3", ",여름").replace(",4", ",겨울")
                    .replace(",", "년도 ") + "학기"
                webView.executeWebScript(
                    LegacyWebScripts.call(
                        LegacyWebCallback.UPDATE_YEAR_SEMESTER_TEXT,
                        JavaScriptArgument.Text(btnText),
                    ),
                )

                if (timetableForWebview.isNotEmpty()) {
                    webView.executeWebScript(
                        LegacyWebScripts.call(
                            LegacyWebCallback.RECEIVE_TIMETABLE,
                            JavaScriptArgument.Text(timetableForWebview),
                        ),
                    )
                } else {
                    Toast.makeText(this@HomeActivity, "시간표를 불러오는데 실패했습니다.", Toast.LENGTH_SHORT)
                        .show()
                }
            }

            "calendar" -> setupCalendarWebViewClient()
            else -> setupDefaultWebViewClient()
        }
    }

    fun openYearHakgiBottomSheetDialog(isUpdate: Boolean = false) {
        val yearHakgiDialog = YearHakgiBottomSheetDialog(yearHakgiList, isUpdate).apply {
            setSpeedSelectionListener(object :
                YearHakgiBottomSheetDialog.YearHakgiSelectionListener {
                override fun onYearHakgiSelected(value: String) {
                    updateYearHakgi(value)
                }
            })
        }

        yearHakgiDialog.show(supportFragmentManager, YearHakgiBottomSheetDialog.TAG)
    }

    private fun initWebView() {
        webView.post(Runnable {
            val bridgeDelegate = HomeBridgeDelegate(this)
            webView.configureAppWebView()
            webSurface?.dispose()
            webSurface = AndroidWebSurface(webView)
            bridgeMessageAdapter?.dispose()
            bridgeMessageAdapter = AndroidBridgeMessageAdapter(
                webView,
                BridgeSurface.HOME,
                lifecycleScope,
                appDependencies.reminders.wrap(this, HomeLegacyBridgeCommandHandler(bridgeDelegate)),
            ).also(AndroidBridgeMessageAdapter::install)
            webView.overScrollMode = WebView.OVER_SCROLL_NEVER

            try {
                val pInfo: PackageInfo =
                    baseContext.packageManager.getPackageInfo(baseContext.packageName, 0)
                val version = pInfo.longVersionCode
                webView.settings.userAgentString += " AndroidApp_v${version}"
            } catch (e: PackageManager.NameNotFoundException) {
                e.printStackTrace()
            }

            setupDefaultWebViewClient()
        })
    }

    private fun setupDefaultWebViewClient() {
        webView.webViewClient = object : com.icecream.kwklasplus.platform.web.DemoWebViewClient() {
            override fun onPageStarted(
                view: WebView?,
                url: String?,
                favicon: android.graphics.Bitmap?
            ) {
                super.onPageStarted(view, url, favicon)
                url?.let { webSurface?.onPageStarted(it) }
                showLoading()
            }

            override fun onPageFinished(view: WebView, url: String) {
                webSurface?.onPageFinished(url)
                if (currentTab == "feed") {
                    sendDeadlineAndTimetableToWebView()
                }
                finishWebPageLoad()
            }

            override fun shouldOverrideUrlLoading(view: WebView, url: String): Boolean {
                if (url.isTrustedAppWebUrl()) {
                    return false
                } else {
                    if (openValidatedExternalDestination(url) !is PlatformActionResult.Success) {
                        Toast.makeText(
                            this@HomeActivity,
                            "이 링크를 열 수 없습니다.",
                            Toast.LENGTH_SHORT
                        ).show()
                    }
                    return true
                }
            }
        }
    }

    private fun setupTimetableWebViewClient() {
        webView.webViewClient = object : com.icecream.kwklasplus.platform.web.DemoWebViewClient() {
            override fun onPageStarted(
                view: WebView?,
                url: String?,
                favicon: android.graphics.Bitmap?
            ) {
                super.onPageStarted(view, url, favicon)
                url?.let { webSurface?.onPageStarted(it) }
            }

            override fun onPageFinished(view: WebView, url: String) {
                webSurface?.onPageFinished(url)
                if (timetableForWebview.isNotEmpty()) {
                    webView.executeWebScript(
                        LegacyWebScripts.call(
                            LegacyWebCallback.RECEIVE_TIMETABLE,
                            JavaScriptArgument.Text(timetableForWebview),
                        ),
                    )
                    showLoading()
                } else {
                    Toast.makeText(this@HomeActivity, "시간표를 불러오는데 실패했습니다.", Toast.LENGTH_SHORT)
                        .show()
                }
                finishWebPageLoad()
            }
        }
    }

    private fun setupCalendarWebViewClient() {
        webView.webViewClient = object : com.icecream.kwklasplus.platform.web.DemoWebViewClient() {
            override fun onPageStarted(
                view: WebView?,
                url: String?,
                favicon: android.graphics.Bitmap?
            ) {
                super.onPageStarted(view, url, favicon)
                url?.let { webSurface?.onPageStarted(it) }
                showLoading()
            }

            override fun onPageFinished(view: WebView, url: String) {
                webSurface?.onPageFinished(url)
                finishWebPageLoad()
            }
        }

        webView.webChromeClient = object : WebChromeClient() {
            override fun onJsAlert(
                view: WebView?,
                url: String?,
                message: String?,
                result: JsResult?
            ): Boolean {
                runOnUiThread {
                    val builder = MaterialAlertDialogBuilder(this@HomeActivity)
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
                    val builder = MaterialAlertDialogBuilder(this@HomeActivity)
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
    }

    private fun finishWebPageLoad() {
        requestWebViewportSync()
    }

    private fun requestWebViewportSync() {
        if (isViewportSyncDisposed) return
        if (isViewportSyncInProgress) {
            isViewportSyncPending = true
            return
        }
        isViewportSyncInProgress = true
        synchronizeWebViewport()
    }

    private fun synchronizeWebViewport(layoutAttempt: Int = 0) {
        webViewContainer.post {
            if (isViewportSyncDisposed) return@post
            val containerHeight = webViewContainer.height
            if (containerHeight <= 1) {
                if (layoutAttempt < VIEWPORT_LAYOUT_RETRY_LIMIT) {
                    webViewContainer.postOnAnimation {
                        synchronizeWebViewport(layoutAttempt + 1)
                    }
                } else {
                    completeWebViewportSync()
                }
                return@post
            }

            webViewContainer.postOnAnimation {
                if (isViewportSyncDisposed) return@postOnAnimation
                webView.layoutParams = (webView.layoutParams as FrameLayout.LayoutParams).apply {
                    height = containerHeight - 1
                }
                webView.requestLayout()
                webViewContainer.postOnAnimation {
                    if (isViewportSyncDisposed) return@postOnAnimation
                    webView.layoutParams = (webView.layoutParams as FrameLayout.LayoutParams).apply {
                        height = FrameLayout.LayoutParams.MATCH_PARENT
                    }
                    webView.requestLayout()
                    webViewContainer.postOnAnimation(::completeWebViewportSync)
                }
            }
        }
    }

    private fun completeWebViewportSync() {
        if (isViewportSyncDisposed) return
        webView.invalidate()
        webView.executeWebScript(KlasWebAutomationScripts.notifyViewportChanged())
        isInitialPageLoading = false
        hideLoading()
        isViewportSyncInProgress = false
        if (isViewportSyncPending) {
            isViewportSyncPending = false
            requestWebViewportSync()
        }
    }

    private fun sendDeadlineAndTimetableToWebView() {
        val version = ++feedInjectionVersion
        val page = webView.url
        val navigation = AndroidBridgeMessageAdapter.navigationGeneration(webView)
        val selectedTerm = yearHakgi
        val account = appPreferences.getString(AppPrefs.KW_ID, null)
        fun isCurrent() = version == feedInjectionVersion && page == webView.url &&
            navigation == AndroidBridgeMessageAdapter.navigationGeneration(webView) &&
            currentTab == "feed" && selectedTerm == yearHakgi &&
            account == appPreferences.getString(AppPrefs.KW_ID, null)
        feedRefreshJob?.cancel()
        feedRefreshJob = lifecycleScope.launch {
            val session = when (val restored = appDependencies.sessionCoordinator.restore()) {
                is SessionResult.Active -> restored.session.token.reveal()
                is SessionResult.Failed -> {
                    if (isCurrent()) showDeadlineFeedFailure(::isCurrent)
                    return@launch
                }
                else -> {
                    if (isCurrent()) showSessionExpiredDialog()
                    return@launch
                }
            }
            if (!isCurrent()) return@launch
            val agent = KlasUserAgent.fromPlatform(WebSettings.getDefaultUserAgent(this@HomeActivity))
            val terms = appDependencies.academicRepository.fetchSelectedTerm(
                SecretValue.of(session), agent, selectedTerm, allowFallback = false,
            )
            if (!isCurrent()) return@launch
            val subjects = (terms as? AcademicTermsResult.Selected)?.selection?.term?.subjects
            val result = when {
                terms == AcademicTermsResult.SessionExpired -> DeadlinesResult.SessionExpired
                subjects == null -> DeadlinesResult.MalformedResponse
                else -> fetchDeadlines(session, agent, selectedTerm, subjects, ::isCurrent)
            }
            if (!isCurrent()) return@launch
            val codec = DeadlinesWebCodec()
            when (result) {
                is DeadlinesResult.Success -> {
                    offerSetup(SetupSuggestion.Notifications)
                    sendDeadlineFeed("READY", codec.encode(result.subjects), ::isCurrent)
                }
                is DeadlinesResult.PartialSuccess -> {
                    sendDeadlineFeed("PARTIAL", codec.encodePartial(result.subjects), ::isCurrent)
                    Toast.makeText(this@HomeActivity, "일부 할 일을 불러오지 못했어요.", Toast.LENGTH_SHORT).show()
                }
                DeadlinesResult.SessionExpired -> showSessionExpiredDialog()
                else -> showDeadlineFeedFailure(::isCurrent)
            }
            webView.executeWebScript(
                LegacyWebScripts.call(
                    LegacyWebCallback.RECEIVE_TIMETABLE,
                    JavaScriptArgument.Text(timetableForWebview),
                ),
            )
            webView.executeWebScript(
                LegacyWebScripts.setLocalStorage("klasSessionToken", sessionIdForOtherClass),
            )
            webView.executeWebScript(
                LegacyWebScripts.setLocalStorage("currentYearHakgi", yearHakgi),
            )
        }
    }

    private fun initSubjectList(sessionId: String) {
        fetchSubjectList(sessionId) { terms ->
            runOnUiThread {
                val listSize = terms.size
                if (listSize == 0) {
                    openWebRoute("${AppUrls.KLAS_PLUS_BASE}/notReady", sessionIdForOtherClass)
                    finish()
                    return@runOnUiThread
                }

                yearHakgiList = terms.toTypedArray()

                val sharedPreferences = appPreferences
                val savedYearHakgi = sharedPreferences.getString(AppPrefs.YEAR_HAKGI, "")
                val savedYearHakgiList = sharedPreferences.getString(AppPrefs.YEAR_HAKGI_LIST, "")

                val editor: SharedPreferences.Editor = sharedPreferences.edit()
                editor.putString(AppPrefs.YEAR_HAKGI_LIST, yearHakgiList.joinToString("&"))
                editor.apply()

                val selection = terms.firstOrNull { it == savedYearHakgi } ?: terms.first()

                // 학기 정보 변동 시 학기선택 모달 자동으로 띄우기
                if (!savedYearHakgiList.isNullOrEmpty() && yearHakgiList.joinToString("&") != savedYearHakgiList) {
                    openYearHakgiBottomSheetDialog(true)
                }

                yearHakgi = selection
                editor.putString(AppPrefs.YEAR_HAKGI, yearHakgi)
                editor.apply()

                lifecycleScope.launch {
                    launch { getTimetableData(sessionId) }
                }.invokeOnCompletion {
                    runOnUiThread {
                        initWebView()
                        webView.postDelayed({
                            switchToTab(com.icecream.kwklasplus.core.academic.WidgetDestination.fromUri(intent.dataString)?.tab ?: "feed")
                            loadingDialog.dismiss()
                        }, 100)
                    }
                }
            }
        }
    }

    private fun updateYearHakgi(selectedYearHakgi: String) {
        yearHakgi = selectedYearHakgi
        val sharedPreferences = appPreferences
        val editor: SharedPreferences.Editor = sharedPreferences.edit()
        editor.putString(AppPrefs.YEAR_HAKGI, yearHakgi)
        editor.apply()
        reloadData()
    }

    private fun reloadData() {
        showLoading()
        lifecycleScope.launch {
            val sessionId = restoreSessionId() ?: return@launch
            sessionIdForOtherClass = sessionId
            reloadDataWithSession(sessionId)
        }
    }

    private fun reloadDataWithSession(sessionId: String) {
        fetchSubjectList(sessionId) { terms ->
            if (resolveSelectedTerm(terms) == null) {
                runOnUiThread { hideLoading() }
                return@fetchSubjectList
            }
            lifecycleScope.launch {
                launch { getTimetableData(sessionId) }
            }.invokeOnCompletion {
                runOnUiThread {
                    reloadCurrentTab()
                    hideLoading()
                }
            }
        }
    }

    private fun reloadCurrentTab() {
        switchToTab(currentTab, forceReload = true)
    }

    fun reload() {
        val root = main ?: webView
        runOnUiThread { root.performHapticFeedback(HapticFeedbackConstants.TOGGLE_ON) }
        showLoading()
        lifecycleScope.launch {
            val sessionId = restoreSessionId() ?: return@launch
            sessionIdForOtherClass = sessionId
            reloadWithSession(sessionId)
        }
    }

    private fun reloadWithSession(sessionId: String) {
        fetchSubjectList(sessionId) { terms ->
            if (resolveSelectedTerm(terms) == null) {
                runOnUiThread { hideLoading() }
                return@fetchSubjectList
            }
            lifecycleScope.launch {
                launch { getTimetableData(sessionId) }
            }.invokeOnCompletion {
                runOnUiThread {
                    initWebView()
                    webView.postDelayed({
                        webView.reload()
                        hideLoading()
                    }, 100)
                }
            }
        }
    }

    private fun resolveSelectedTerm(terms: List<String>): String? {
        val selected = terms.firstOrNull { it == yearHakgi } ?: terms.firstOrNull() ?: return null
        if (selected != yearHakgi) {
            yearHakgi = selected
            appPreferences.edit().putString(AppPrefs.YEAR_HAKGI, selected).apply()
        }
        return selected
    }

    private fun showDeadlineFeedFailure(isCurrent: () -> Boolean) {
        sendDeadlineFeed("FAILED", "", isCurrent)
        Toast.makeText(this, "할 일을 불러오지 못했어요. 화면을 당겨 다시 시도해 주세요.", Toast.LENGTH_SHORT).show()
    }

    private fun sendDeadlineFeed(status: String, json: String, isCurrent: () -> Boolean) {
        val script = NativeHomeTabScripts.deadlineFeed(status, json)
        webView.evaluateJavascript(script.reveal()) { delivered ->
            if (isCurrent() && delivered != "true") {
                NativeDiagnostics.report(DiagnosticStage.DEADLINE_WEBVIEW, DiagnosticFailure.DELIVERY)
            }
        }
    }

    private suspend fun fetchDeadlines(
        sessionId: String,
        agent: KlasUserAgent,
        term: String,
        subjects: List<AcademicSubject>,
        isCurrent: () -> Boolean,
    ): DeadlinesResult {
        val version = ++deadlineRequestVersion
        val ticket = if (com.icecream.kwklasplus.core.demo.DemoSession.active) null
            else runCatching { appDependencies.reminders.engine.beginHomeDeadlineRefresh() }.getOrNull()
        val searchBatches = mutableListOf<SearchBatch>()
        val result = appDependencies.deadlineRepository.fetch(SecretValue.of(sessionId), agent, term, subjects) {
            searchBatches.add(it)
        }
        if (isCurrent() && version == deadlineRequestVersion) {
            searchSnapshot = SearchSnapshot(searchScope, term, version, searchBatches.toList())
            publishSearchData()
            if (ticket != null) {
                try {
                    appDependencies.reminders.engine.acceptHomeDeadlines(ticket, result)
                } catch (cause: CancellationException) {
                    throw cause
                } catch (_: Exception) {
                    NativeDiagnostics.report(DiagnosticStage.DEADLINE_REFRESH, DiagnosticFailure.STORAGE)
                }
            }
        }
        return result
    }

    private suspend fun getTimetableData(sessionId: String, reportSessionExpiry: Boolean = true) {
        val selectedTerm = yearHakgi
        val selectedAccount = appPreferences.getString(AppPrefs.KW_ID, null)
        val term = AcademicTermKey.parse(selectedTerm) ?: return
        when (
            val result = appDependencies.timetableRepository.fetch(
                session = SecretValue.of(sessionId),
                userAgent = KlasUserAgent.fromPlatform(WebSettings.getDefaultUserAgent(this)),
                year = term.year,
                semester = term.semester,
            )
        ) {
            is TimetableResult.Success -> {
                if (selectedTerm != yearHakgi || selectedAccount != appPreferences.getString(AppPrefs.KW_ID, null)) return
                timetableForWebview = TimetableWebCodec().encode(result.entriesBySubject)
                appDependencies.academicWidgets.recordTimetable(selectedTerm, result.entriesBySubject.values.flatten())
            }
            TimetableResult.SessionExpired -> if (reportSessionExpiry) {
                withContext(Dispatchers.Main) { showSessionExpiredDialog() }
            }
            else -> Unit
        }
    }

    fun openQRActivity(sessionId: String, subjID: String, subjName: String) {
        if (!qrScanLaunchGuard.tryAcquire()) return
        showLoading()
        if (sessionId.isBlank() || subjID.isBlank() || subjName.isBlank()) {
            hideLoading()
            qrScanLaunchGuard.release()
            Toast.makeText(this, "출석 정보를 확인하지 못했습니다.", Toast.LENGTH_SHORT).show()
            return
        }
        lifecycleScope.launch {
            var scannerLaunched = false
            try {
                val result = appDependencies.attendanceRepository.prepareCheckIn(
                    session = SecretValue.of(sessionId),
                    userAgent = KlasUserAgent.fromPlatform(WebSettings.getDefaultUserAgent(this@HomeActivity)),
                    request = QrPreparationRequest(
                        year = getCurrentYear(),
                        semester = getCurrentSemester(),
                        subjectId = subjID,
                        subjectName = subjName,
                    ),
                )
                when (result) {
                    is QrPreparationResult.Success -> {
                        val intent = Intent(this@HomeActivity, QRScanActivity::class.java)
                        intent.putExtra(
                            IntentExtras.BODY_JSON,
                            QrAttendancePayloadCodec().encode(result.payload),
                        )
                        intent.putExtra(IntentExtras.SUBJECT_ID, subjID)
                        intent.putExtra(IntentExtras.SUBJECT_NAME, subjName)
                        intent.putExtra(IntentExtras.SESSION_ID, sessionId)
                        hideLoading()
                        qrScanLauncher.launch(intent)
                        scannerLaunched = true
                    }
                    QrPreparationResult.UnsupportedSubject -> Toast.makeText(
                        this@HomeActivity,
                        "QR출석이 지원되지 않는 강의입니다.",
                        Toast.LENGTH_SHORT,
                    ).show()
                    QrPreparationResult.SessionExpired -> showSessionExpiredDialog()
                    else -> Toast.makeText(
                        this@HomeActivity,
                        "출석 정보를 불러오지 못했습니다. 잠시 후 다시 시도해주세요.",
                        Toast.LENGTH_SHORT,
                    ).show()
                }
            } finally {
                if (!scannerLaunched) {
                    hideLoading()
                    qrScanLaunchGuard.release()
                }
            }
        }
    }

    fun openLectureActivity(
        sessionId: String, subjID: String, subjName: String
    ) {
        openLectureRoute(subjID, subjName, yearHakgi, sessionId)
    }

    private fun fetchSubjectList(sessionId: String, callback: (List<String>) -> Unit) {
        lifecycleScope.launch {
            when (
                val result = appDependencies.academicRepository.fetchSelectedTerm(
                    SecretValue.of(sessionId),
                    KlasUserAgent.fromPlatform(WebSettings.getDefaultUserAgent(this@HomeActivity)),
                    savedValue = null,
                    allowFallback = false,
                )
            ) {
                is AcademicTermsResult.Selected -> callback(result.availableTerms)
                AcademicTermsResult.SessionExpired -> {
                    loadingDialog.dismiss()
                    showSessionExpiredDialog()
                }
                else -> {
                    loadingDialog.dismiss()
                    hideLoading()
                    Toast.makeText(
                        this@HomeActivity,
                        "수강과목 정보를 불러오지 못했습니다. 잠시 후 다시 시도해주세요.",
                        Toast.LENGTH_SHORT,
                    ).show()
                }
            }
        }
    }

    private fun getCurrentYear(): String {
        return AcademicTermKey.parse(yearHakgi)?.year
            ?: Calendar.getInstance().get(Calendar.YEAR).toString()
    }

    private fun getCurrentSemester(): String {
        AcademicTermKey.parse(yearHakgi)?.let { return it.semester }
        val currentMonth = Calendar.getInstance().get(Calendar.MONTH)
        return if (currentMonth < 7) "1" else "2" // 8월 기준
    }

    fun requestIdCardQRValue() {
        if (com.icecream.kwklasplus.core.demo.DemoSession.active) {
            webView.executeWebScript(LegacyWebScripts.call(LegacyWebCallback.RECEIVE_ID_CARD_QR,
                JavaScriptArgument.Text("KLASPLUS-DEMO-NOT-VALID"), JavaScriptArgument.Text("KLASPLUS-DEMO-NOT-VALID")))
            return
        }
        contextualSetup.dismiss()
        isIdCardModalActive = true
        updateSecurityAndBrightness(true)
        var idCardQR = "pending"
        var libraryQR = "pending"

        fun notifyWebView() {
            webView.executeWebScript(
                LegacyWebScripts.call(
                    LegacyWebCallback.RECEIVE_ID_CARD_QR,
                    JavaScriptArgument.Text(libraryQR),
                    JavaScriptArgument.Text(idCardQR),
                ),
            )
        }

        lifecycleScope.launch {
            launch {
                idCardQR = fetchIdCardQRFromWebView()
                notifyWebView()
            }

            launch {
                libraryQR = try {
                    fetchLibraryQRCodeValue()
                } catch (e: Exception) {
                    Log.e("HomeActivity", "fetchLibraryQRCodeValue error: ${e.message}")
                    ""
                }
                notifyWebView()
            }
        }
    }

    private suspend fun fetchIdCardQRFromWebView(): String = suspendCancellableCoroutine { continuation ->
        val bgWebView = WebView(this@HomeActivity)
        val disposed = AtomicBoolean(false)
        fun disposeBackgroundWebView() {
            if (disposed.compareAndSet(false, true)) {
                bgWebView.post { bgWebView.destroyOwnedWebView() }
            }
        }
        bgWebView.settings.javaScriptEnabled = true

        bgWebView.webViewClient = object : WebViewClient() {
            private var isFinished = false
            private var requestStarted = false

            override fun shouldInterceptRequest(
                view: WebView?,
                request: android.webkit.WebResourceRequest?
            ): android.webkit.WebResourceResponse? {
                val url = request?.url?.toString() ?: ""
                if (
                    !requestStarted &&
                    url.contains("myidv2_main.php") &&
                    url.contains("menu=qid")
                ) {
                    requestStarted = true
                    val cookies = android.webkit.CookieManager.getInstance().getCookie(url)
                    if (cookies.isNullOrBlank()) {
                        finishWith("")
                    } else {
                        lifecycleScope.launch {
                            val result = appDependencies.idCardQrRepository.fetch(
                                IdCardQrRequest(url, SecretValue.of(cookies)),
                            )
                            finishWith(
                                (result as? IdCardQrResult.Success)?.value.orEmpty(),
                            )
                        }
                    }
                }
                return super.shouldInterceptRequest(view, request)
            }

            override fun onReceivedError(
                view: WebView?,
                request: android.webkit.WebResourceRequest?,
                error: android.webkit.WebResourceError?
            ) {
                if (request?.isForMainFrame == true) {
                    finishWith("")
                }
            }

            private fun finishWith(value: String) {
                if (!isFinished) {
                    isFinished = true
                    if (continuation.isActive) {
                        continuation.resume(value)
                    }
                    disposeBackgroundWebView()
                }
            }
        }

        continuation.invokeOnCancellation {
            disposeBackgroundWebView()
        }
        bgWebView.loadUrl("https://klas.kw.ac.kr/mst/sys/optrn/MyNumberQrStdPage.do")
    }

    private suspend fun fetchLibraryQRCodeValue(): String = withContext(Dispatchers.IO) {
        val sharedPreferences = appPreferences
        val stdNumber = sharedPreferences.getString(AppPrefs.LIBRARY_STD_NUMBER, null)
        val phone = sharedPreferences.getString(AppPrefs.LIBRARY_PHONE, null)
        val password = getLibraryPassword()

        if (stdNumber == null || phone == null || password == null) return@withContext ""

        val result = appDependencies.libraryService
            .getLibraryQrData(stdNumber, phone, password)
        (result as? LibraryQrResult.Success)?.data?.values?.get("qr_code").orEmpty()
    }

    fun openLibraryQRModal() {
        if (com.icecream.kwklasplus.core.demo.DemoSession.active) {
            openWebRoute("${AppUrls.KLAS_PLUS_BASE}/demo?feature=qr", null)
            return
        }
        val modal = LibraryQRModal.newInstance(false)
        modal.setStyle(DialogFragment.STYLE_NORMAL, R.style.RoundCornerBottomSheetDialogTheme)
        modal.show(supportFragmentManager, LibraryQRModal.TAG)
    }


    private fun showLoginErrorToast() {
        Toast.makeText(this, "인증에 실패했습니다.", Toast.LENGTH_SHORT).show()
    }

    fun logout() {
        val builder = MaterialAlertDialogBuilder(this)
        builder.setTitle("로그아웃")
            .setMessage("정말 로그아웃할까요?")
            .setPositiveButton("확인") { _, _ ->
                ++feedInjectionVersion
                feedRefreshJob?.cancel()
                if (com.icecream.kwklasplus.core.demo.DemoSession.active) {
                    appPreferences.edit().clear().commit()
                    com.icecream.kwklasplus.core.demo.DemoSession.end()
                    finish()
                    startActivity(Intent(this, LoginActivity::class.java))
                    return@setPositiveButton
                }
                ++deadlineRequestVersion
                searchSnapshot = null
                isSearchOverlayOpen = false
                webView.executeWebScript(NativeHomeTabScripts.resetSearch())
                lifecycleScope.launch {
                    com.icecream.kwklasplus.core.search.SearchAgentHandoff.clear()
                    runCatching { appDependencies.reminders.logout() }
                    appDependencies.sessionKeepAlive.onSessionCleared()
                    appDependencies.sessionCoordinator.expire()
                    runCatching {
                        appDependencies.secureStore.remove(SecureKey.ENCRYPTED_KLAS_PASSWORD)
                    }
                    withContext(Dispatchers.IO) {
                        appPreferences.edit().clear().apply()
                        encryptedPreferences.edit().remove(AppPrefs.KW_PASSWORD).apply()
                        libraryQrCachePreferences.edit().clear().apply()
                    }
                    appDependencies.academicWidgets.clear()
                    finish()
                    startActivity(Intent(this@HomeActivity, LoginActivity::class.java))
                }
            }
            .setNegativeButton("취소") { _, _ -> }
        builder.show()
    }

    private fun showSessionExpiredDialog() {
        val builder = MaterialAlertDialogBuilder(this)
        builder.setTitle("인증 오류")
            .setMessage("로그인 후 일정 시간이 지나 세션이 만료되었어요. 앱을 재시작하면 정상적으로 정보가 표시될 거예요.")
            .setPositiveButton(
                "종료"
            ) { _, _ ->
                lifecycleScope.launch {
                    appDependencies.sessionKeepAlive.onSessionCleared()
                    appDependencies.sessionCoordinator.expire()
                    finish()
                }
            }
        builder.show()
    }

    fun showDatePicker(calendar: Calendar, isStart: Boolean) {
        val datePicker = MaterialDatePicker.Builder.datePicker()
            .setTitleText("날짜 선택")
            .setSelection(calendar.timeInMillis)
            .build()

        datePicker.show(supportFragmentManager, "DATE_PICKER")

        datePicker.addOnPositiveButtonClickListener { dateInMillis ->
            calendar.timeInMillis = dateInMillis
            showTimePicker(calendar, isStart)
        }
    }

    private fun showTimePicker(calendar: Calendar, isStart: Boolean) {
        val timePicker = MaterialTimePicker.Builder()
            .setTimeFormat(TimeFormat.CLOCK_24H)
            .setTitleText("시간 선택")
            .setHour(calendar.get(Calendar.HOUR_OF_DAY))
            .setMinute(calendar.get(Calendar.MINUTE))
            .build()

        timePicker.show(supportFragmentManager, "TIME_PICKER")

        timePicker.addOnPositiveButtonClickListener {
            calendar.set(Calendar.HOUR_OF_DAY, timePicker.hour)
            calendar.set(Calendar.MINUTE, timePicker.minute)

            val selectedDateTime =
                SimpleDateFormat("yyyy-MM-dd'T'HH:mm", Locale.getDefault()).format(calendar.time)
            webView.executeWebScript(
                LegacyWebScripts.call(
                    LegacyWebCallback.SET_DATE_TIME,
                    JavaScriptArgument.Text(selectedDateTime),
                    JavaScriptArgument.BooleanValue(isStart),
                ),
            )
        }
    }

    fun updateSecurityAndBrightness(enabled: Boolean) {
        runOnUiThread {
            val layoutParams = window.attributes
            if (enabled) {
                if (!isBrightnessCaptured) {
                    originalBrightness = layoutParams.screenBrightness
                    isBrightnessCaptured = true
                }
                layoutParams.screenBrightness = WindowManager.LayoutParams.BRIGHTNESS_OVERRIDE_FULL
                window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
            } else {
                if (isBrightnessCaptured) {
                    layoutParams.screenBrightness = originalBrightness
                    isBrightnessCaptured = false
                    originalBrightness = -1f
                }
                window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
            }
            window.attributes = layoutParams
        }
    }
}

class HomeBridgeDelegate(private val homeActivity: HomeActivity) {
    fun requestSearchData() = homeActivity.runOnUiThread {
        homeActivity.publishSearchData()
        homeActivity.webView.executeWebScript(LegacyWebScripts.call(LegacyWebCallback.RECEIVE_TOKEN, JavaScriptArgument.Text(homeActivity.sessionIdForOtherClass)))
    }
    fun setSearchOverlayOpen(open: Boolean) = homeActivity.runOnUiThread { homeActivity.isSearchOverlayOpen = open }
    fun openSearchBoard(kind: String, term: String, courseId: String, boardNo: String, masterNo: String) = homeActivity.runOnUiThread {
        homeActivity.openSearchBoard(kind, term, courseId, boardNo, masterNo)
    }
    fun changeTab(tab: String) {
        homeActivity.runOnUiThread {
            homeActivity.switchToTab(tab)
        }
    }

    fun evaluate(url: String, yearHakgi: String, subj: String) {
        homeActivity.runOnUiThread {
            homeActivity.openTaskRoute(url, subj, yearHakgi, homeActivity.sessionIdForOtherClass)
        }
    }

    fun openPage(url: String) {
        homeActivity.runOnUiThread {
            homeActivity.openWebRoute(url, homeActivity.sessionIdForOtherClass)
        }
    }

    fun openExternalPage(url: String) {
        homeActivity.runOnUiThread {
            homeActivity.openValidatedExternalDestination(url)
        }
    }

    fun completePageLoad() {
        homeActivity.runOnUiThread {
            homeActivity.webView.executeWebScript(
                LegacyWebScripts.call(
                    LegacyWebCallback.RECEIVE_TOKEN,
                    JavaScriptArgument.Text(homeActivity.sessionIdForOtherClass),
                ),
            )
            homeActivity.injectDataIntoWebView()
        }
    }

    fun openLibraryQR() {
        homeActivity.runOnUiThread {
            homeActivity.openLibraryQRModal()
        }
    }

    fun openLibraryQRSettingsModal() {
        homeActivity.runOnUiThread {
            val settingsModal = com.icecream.kwklasplus.modal.LibraryQRSettingsBottomSheetDialog()
            settingsModal.setOnSaveCompleteListener {
                homeActivity.requestIdCardQRValue()
            }
            settingsModal.show(homeActivity.supportFragmentManager, "LibraryQRSettingsModal")
        }
    }

    fun openLectureActivity(subj: String, subjName: String) {
        homeActivity.runOnUiThread {
            homeActivity.loadingDialog.show()
            homeActivity.openLectureActivity(homeActivity.sessionIdForOtherClass, subj, subjName)
        }
    }

    fun qrCheckIn(subjID: String, subjName: String) {
        homeActivity.runOnUiThread {
            homeActivity.openQRActivity(homeActivity.sessionIdForOtherClass, subjID, subjName)
        }
    }

    fun openDateTimePicker(currentDateTime: String?, isStart: Boolean) {
        val calendar = Calendar.getInstance()

        if (!currentDateTime.isNullOrEmpty()) {
            val dateFormat = SimpleDateFormat("yyyy-MM-dd'T'HH:mm", Locale.getDefault())
            dateFormat.parse(currentDateTime)?.let {
                calendar.time = it
            }
        }

        homeActivity.showDatePicker(calendar, isStart)
    }

    fun syncCalendar() {
        homeActivity.runOnUiThread {
            homeActivity.appDependencies.academicWidgets.refreshCalendarNow()
        }
    }

    fun openWebViewBottomSheet() {
        homeActivity.runOnUiThread {
            homeActivity.isOpenWebViewBottomSheet = true
            homeActivity.setCalendarBottomSheetImeHandling(true)
        }
    }

    fun closeWebViewBottomSheet() {
        homeActivity.runOnUiThread {
            if (homeActivity.isIdCardModalActive) {
                homeActivity.updateSecurityAndBrightness(false)
                homeActivity.isIdCardModalActive = false
            }
            homeActivity.isOpenWebViewBottomSheet = false
            homeActivity.setCalendarBottomSheetImeHandling(false)
            try {
                homeActivity.webView.layoutParams.height = ViewGroup.LayoutParams.MATCH_PARENT
            } catch (e: Exception) {
                e.printStackTrace()
            }
        }
    }

    fun openOptionsMenu() {
        homeActivity.runOnUiThread {
            homeActivity.main?.let {
                MenuBottomSheetDialog().show(
                    homeActivity.supportFragmentManager,
                    MenuBottomSheetDialog.TAG
                )
            }
        }
    }

    fun openYearHakgiBottomSheet() {
        homeActivity.runOnUiThread {
            homeActivity.openYearHakgiBottomSheetDialog()
        }
    }

    fun reload() {
        homeActivity.runOnUiThread {
            homeActivity.reload()
        }
    }

    fun performHapticFeedback(type: String) {
        homeActivity.runOnUiThread {
            homeActivity.appDependencies.haptics(homeActivity.window.decorView).performLegacy(type)
        }
    }

    fun requestIdCardQRValue() {
        homeActivity.runOnUiThread {
            homeActivity.requestIdCardQRValue()
        }
    }
}
