import Foundation
import Shared
import SwiftUI
import UIKit
import WebKit

enum HomeDestination: Hashable {
    case lecture(subjectId: String, subjectName: String, yearSemester: String)
    case boardList(path: String, title: String, subjectId: String, yearSemester: String)
    case boardView(
        path: String,
        boardNumber: String,
        masterNumber: String,
        subjectId: String,
        yearSemester: String
    )
    case task(path: String, subjectId: String, yearSemester: String)
    case lecturePlan(subjectId: String)
    case video(subjectId: String, yearSemester: String)
    case link(url: String)
    case settings
}

enum HomeBootstrapPhase: Equatable {
    case loading
    case ready
    case emptyTerms
    case sessionExpired
    case failed(String)
}

enum HomeRefreshPhase: Equatable {
    case idle
    case fetching
    case loadingPage
}

enum QrAttendancePhase: Equatable {
    case idle
    case preparing
    case authenticating
    case result(title: String, message: String)
}

@MainActor
final class HomeCoordinator: ObservableObject {
    @Published var path = NavigationPath() {
        didSet {
            if !path.isEmpty {
                endIdCardModalIfNeeded()
            }
        }
    }
    @Published private(set) var bootstrapPhase: HomeBootstrapPhase = .loading
    @Published private(set) var homeHolder: WebViewHolder?
    @Published var isPageLoading = true
    @Published private(set) var refreshPhase: HomeRefreshPhase = .idle
    @Published var isWebBottomSheetOpen = false
    let contextualSetup: ContextualSetup
    @Published var isSearchOverlayOpen = false
    @Published var toastMessage: String?
    @Published var showYearHakgiPicker = false
    @Published var yearHakgiPickerIsUpdate = false
    @Published var showOptionsMenu = false
    @Published var showDatePicker = false
    @Published var datePickerDate = Date()
    @Published var datePickerIsStart = true
    @Published var showLogoutConfirm = false
    @Published var theme = "system"
    @Published var qrPhase: QrAttendancePhase = .idle
    @Published var isPresentingQrScanner = false
    var isVideoScreenPresented = false
    var libraryQr: LibraryQrController? {
        didSet {
            libraryQr?.onWebIdCardRefreshNeeded = { [weak self] in
                self?.requestIdCardQRValue()
            }
        }
    }

    let homeRuntime: IosHomeRuntime
    let mediaMetadataRepository: MediaMetadataRepository
    let onLogout: () -> Void

    private(set) var sessionToken: SecretValue?
    private(set) var yearHakgi = ""
    private(set) var yearHakgiList: [String] = []
    private(set) var timetableJson = ""
    private(set) var deadlineJson = ""
    private var deadlineInjectionVersion = 0
    @Published private(set) var currentTab = "" {
        didSet {
            if currentTab == "menu" && oldValue != "menu" {
                contextualSetup.offer(.library, configured: libraryService.hasConfiguredCredentials())
            }
        }
    }

    private let routeFactory = AppRouteFactory(
        webPolicy: ExternalNavigationPolicy(maximumLength: 2048)
    )
    private let navigator = IosExternalNavigator.companion.system()
    private static let dateTimeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd'T'HH:mm"
        return f
    }()

    private let haptics = IosHaptics()
    private let qrScanner: IosQrScanner?
    private let attendanceRepository: AttendanceRepository
    private var qrScanCompletion: ((QrScanResult) -> Void)?
    private let prepareCheckInOverride: ((QrPreparationRequest, SecretValue) async -> QrPreparationResult)?
    private let checkInOverride: ((QrAttendancePayload, SecretValue, SecretValue) async -> QrCheckInResult)?
    private let qrScanLaunchGuard = QrScanLaunchGuard()
    private let libraryService: IosLibraryService
    private let idCardQrRepository: IdCardQrRepository
    private var homeHost: HomeBridgeHostAdapter?
    private var toastTask: Task<Void, Never>?
    private var qrTask: Task<Void, Never>?
    private var didStart = false
    private var releaseQrGuardOnDismiss = false
    private var idCardProbe: IdCardQrFetcher?
    @Published private(set) var isIdCardModalActive = false
    private var idCardOriginalBrightness: CGFloat?
    private var resignActiveObserver: NSObjectProtocol?
    private weak var settingsWebHolder: WebViewHolder?
    private var pendingWidgetTab: String?

    var colorScheme: ColorScheme? {
        switch theme {
        case "dark": return .dark
        case "light": return .light
        default: return nil
        }
    }

    var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
    }

    init(
        authRuntime: IosAuthRuntime,
        onLogout: @escaping () -> Void,
        qrScanner: IosQrScanner? = nil,
        attendanceRepository: AttendanceRepository? = nil,
        prepareCheckIn: ((QrPreparationRequest, SecretValue) async -> QrPreparationResult)? = nil,
        checkIn: ((QrAttendancePayload, SecretValue, SecretValue) async -> QrCheckInResult)? = nil,
        contextualSetup: ContextualSetup? = nil
    ) {
        self.contextualSetup = contextualSetup ?? ContextualSetup()
        let dependencies = authRuntime.dependencies
        self.homeRuntime = IosHomeRuntime.companion.create(
            dependencies: dependencies,
            academicWidgets: IosAcademicWidgets.companion.create(
                dependencies: dependencies,
                tokenEncryptor: IosRsaLoginTokenEncryptor(),
                reloader: IosAcademicWidgetReloader()
            )
        )
        self.mediaMetadataRepository = dependencies.mediaMetadataRepository
        self.libraryService = dependencies.libraryService
        self.idCardQrRepository = dependencies.idCardQrRepository
        self.onLogout = onLogout
        self.theme = homeRuntime.currentTheme()
        self.qrScanner = qrScanner
        self.attendanceRepository = attendanceRepository ?? dependencies.attendanceRepository
        self.prepareCheckInOverride = prepareCheckIn
        self.checkInOverride = checkIn
    }

    func start() {
        guard !didStart else { return }
        didStart = true
        bootstrapPhase = .loading
        homeRuntime.bootstrapHome(userAgent: Self.platformUserAgent()) { [weak self] result in
            Task { @MainActor in
                self?.handleBootstrap(result)
            }
        }
        resignActiveObserver = NotificationCenter.default.addObserver(
            forName: UIApplication.willResignActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.handleAppWillResignActive()
            }
        }
    }

    deinit {
        if let resignActiveObserver {
            NotificationCenter.default.removeObserver(resignActiveObserver)
        }
    }

    func switchToTab(_ tab: String) {
        if currentTab == tab && !currentTab.isEmpty { return }
        isSearchOverlayOpen = false
        if Self.homeTab(fromUrl: homeHolder?.webView.url?.absoluteString ?? "") == tab {
            currentTab = tab
            return
        }
        currentTab = tab
        isPageLoading = true
        let url = ProductWebUrls.shared.homeTab(tab: tab, yearHakgi: yearHakgi)
        homeHolder?.load(url)
        if !yearHakgi.isEmpty {
            homeHolder?.evaluate(IosWebCallbacks.shared.setLocalStorage(key: "currentYearHakgi", value: yearHakgi))
        }
        _ = haptics.performLegacy(contractName: "CLOCK_TICK")
    }

    func selectNativeTab(_ tab: String) {
        guard currentTab != tab,
              ["feed", "timetable", "calendar", "menu"].contains(tab),
              let holder = homeHolder else { return }
        let url = ProductWebUrls.shared.homeTab(tab: tab, yearHakgi: yearHakgi)
        currentTab = tab
        holder.evaluate(IosWebCallbacks.shared.navigateHomeTabIfAvailable(tab: tab)) { [weak self, weak holder] result in
            Task { @MainActor in
                guard let self, let holder,
                      self.homeHolder === holder,
                      self.currentTab == tab else { return }
                if (result as? Bool) != true {
                    holder.load(url)
                }
            }
        }
        _ = haptics.performLegacy(contractName: "CLOCK_TICK")
    }

    func openWidgetTab(_ tab: String) {
        if bootstrapPhase != .ready {
            pendingWidgetTab = tab
            return
        }
        currentTab = ""
        switchToTab(tab)
    }

    func onForeground() {
        guard bootstrapPhase == .ready else { return }
        homeRuntime.onForeground(userAgent: Self.platformUserAgent())
        if currentTab == "feed" { injectHomeTabData() }
    }

    func reloadCurrentTab(usingOverlay: Bool = false) {
        guard let holder = homeHolder else { return }
        let tab = currentTab.isEmpty ? "feed" : currentTab
        currentTab = tab
        if usingOverlay {
            refreshPhase = .loadingPage
        } else {
            isPageLoading = true
        }
        if !yearHakgi.isEmpty {
            holder.evaluate(IosWebCallbacks.shared.setLocalStorage(key: "currentYearHakgi", value: yearHakgi))
        }
        holder.load(ProductWebUrls.shared.homeTab(tab: tab, yearHakgi: yearHakgi))
    }

    func handleHomeNavigation(_ state: WebNavigationState) {
        switch state.loadPhase {
        case .ready(let url):
            if refreshPhase == .loadingPage {
                refreshPhase = .idle
            }
            if isPageLoading && url.hasPrefix("\(KlasUrls.shared.KLAS_PLUS_BASE)/") {
                injectHomePageLoad()
            }
        case .failed:
            refreshPhase = .idle
            isPageLoading = false
        case .idle, .loading, .disposed:
            break
        }
    }

    static func pageLoadFailureMessage(for category: WebNavFailureCategory) -> String {
        switch category {
        case .network:
            return "네트워크 연결을 확인해 주세요."
        case .tls:
            return "보안 연결에 실패했습니다."
        case .http, .cancelled, .unknown:
            return "페이지를 불러오지 못했습니다."
        }
    }

    func injectHomePageLoad() {
        guard let holder = homeHolder, let token = sessionToken else { return }
        currentTab = Self.homeTab(fromUrl: holder.webView.url?.absoluteString ?? "", fallback: currentTab)
        holder.evaluate(IosWebCallbacks.shared.receiveToken(token: token.reveal()))
        injectHomeTabData()
        isPageLoading = false
        if refreshPhase == .loadingPage {
            refreshPhase = .idle
        }
    }

    func injectHomeTabData() {
        guard let holder = homeHolder else { return }
        holder.evaluate(IosWebCallbacks.shared.setLocalStorage(key: "currentYearHakgi", value: yearHakgi))
        switch currentTab {
        case "feed":
            deadlineInjectionVersion += 1
            let version = deadlineInjectionVersion
            let term = yearHakgi
            let navigation = holder.navigationGeneration
            homeRuntime.refreshFeed(yearHakgi: term, userAgent: Self.platformUserAgent()) { [weak self, weak holder] status, json in
                guard let self, let holder, self.homeHolder === holder,
                      self.deadlineInjectionVersion == version, holder.navigationGeneration == navigation,
                      self.currentTab == "feed", self.yearHakgi == term else { return }
                if status == "READY" {
                    IosReminderRuntime.shared.readConsentState { [weak self] state in
                        self?.contextualSetup.offer(.notifications, configured: state?.enabled == true)
                    }
                }
                if status == "SESSION_EXPIRED" {
                    self.bootstrapPhase = .sessionExpired
                    return
                }
                if !json.isEmpty { self.deadlineJson = json }
                holder.evaluate(NativeHomeTabScripts.shared.deadlineFeed(status: status, json: json)) { [weak self, weak holder] result in
                    guard let self, let holder, self.homeHolder === holder,
                          self.deadlineInjectionVersion == version, holder.navigationGeneration == navigation,
                          self.currentTab == "feed", self.yearHakgi == term, result as? Bool != true else { return }
                    SentryTelemetry.recordDeadlineDeliveryFailure()
                }
                holder.evaluate(IosWebCallbacks.shared.receiveSearchData(json: self.homeRuntime.searchDataJson()))
                if status == "PARTIAL" { self.showToast("일부 할 일을 불러오지 못했어요.") }
                if status == "FAILED" { self.showToast("할 일을 불러오지 못했어요. 화면을 당겨 다시 시도해 주세요.") }
            }
            holder.evaluate(IosWebCallbacks.shared.receiveTimetable(json: timetableJson))
            if let token = sessionToken {
                holder.evaluate(IosWebCallbacks.shared.setLocalStorage(key: "klasSessionToken", value: token.reveal()))
            }
        case "timetable":
            holder.evaluate(
                IosWebCallbacks.shared.updateYearHakgiButtonText(
                    value: homeRuntime.yearHakgiButtonText(value: yearHakgi)
                )
            )
            if timetableJson.isEmpty {
                showToast("시간표를 불러오는데 실패했습니다.")
            } else {
                holder.evaluate(IosWebCallbacks.shared.receiveTimetable(json: timetableJson))
            }
        case "calendar":
            holder.evaluate(
                IosWebCallbacks.shared.updateYearHakgiButtonText(
                    value: homeRuntime.yearHakgiButtonText(value: yearHakgi)
                )
            )
            if let token = sessionToken {
                holder.evaluate(IosWebCallbacks.shared.setLocalStorage(key: "klasSessionToken", value: token.reveal()))
            }
        default:
            break
        }
    }

    /// Android `HomeActivity.getCurrentTab()` 패리티. 웹 `router.push`는 Native `changeTab`을 부르지 않는다.
    static func homeTab(fromUrl url: String, fallback: String = "") -> String {
        if url.contains("timetable") { return "timetable" }
        if url.contains("calendar") { return "calendar" }
        if url.contains("profile") { return "menu" }
        if url.contains("feed") { return "feed" }
        return fallback
    }

    func openLecture(subjectId: String, subjectName: String) {
        guard let token = sessionToken else { return }
        let resolution = routeFactory.lecture(
            subjectId: subjectId,
            subjectName: subjectName,
            yearSemester: yearHakgi,
            session: token
        )
        if resolution is AppRouteResolutionAccepted {
            path.append(HomeDestination.lecture(
                subjectId: subjectId,
                subjectName: subjectName,
                yearSemester: yearHakgi
            ))
        }
    }

    func openTask(path: String, subjectId: String, yearSemester: String) {
        if path.contains("OnlineCntntsStdPage.do") {
            openOnlineLectureList(subjectId: subjectId, yearSemester: yearSemester)
            return
        }
        guard let token = sessionToken else { return }
        let resolution = routeFactory.task(
            path: path,
            subjectId: subjectId,
            yearSemester: yearSemester,
            session: token
        )
        if resolution is AppRouteResolutionAccepted {
            self.path.append(HomeDestination.task(
                path: path,
                subjectId: subjectId,
                yearSemester: yearSemester
            ))
        }
    }

    private(set) var activeVideoModel: VideoScreenModel?

    func videoModel(subjectId: String, yearSemester: String) -> VideoScreenModel {
        if let existing = activeVideoModel,
           existing.subjectId == subjectId && existing.yearSemester == yearSemester {
            return existing
        }
        let newModel = VideoScreenModel(
            subjectId: subjectId,
            yearSemester: yearSemester,
            sessionToken: sessionToken,
            coordinator: self
        )
        activeVideoModel = newModel
        return newModel
    }

    func clearActiveVideoModelIfIdle() {
        if let active = activeVideoModel, !active.isInPictureInPicture {
            activeVideoModel = nil
        }
    }

    func openVideo(subjectId: String, yearSemester: String, replacingCurrent: Bool = false) {
        guard let token = sessionToken else { return }
        let resolution = routeFactory.video(
            subjectId: subjectId,
            yearSemester: yearSemester,
            session: token
        )
        guard resolution is AppRouteResolutionAccepted else { return }
        if replacingCurrent, path.count > 0 {
            path.removeLast()
        }
        path.append(HomeDestination.video(subjectId: subjectId, yearSemester: yearSemester))
    }

    func openOnlineLectureList(subjectId: String, yearSemester: String, replacingCurrent: Bool = false) {
        if let active = activeVideoModel {
            if !active.isInPictureInPicture {
                activeVideoModel = nil
            } else if active.subjectId == subjectId && active.yearSemester == yearSemester {
                active.isPlayerVisible = false
            }
        }
        openVideo(subjectId: subjectId, yearSemester: yearSemester, replacingCurrent: replacingCurrent)
    }

    func openWeb(url: String) {
        if DemoSession.shared.active && DemoWebScripts.shared.isSchoolUrl(url: url) {
            showToast("데모 모드에서는 학교 페이지를 사용할 수 없어요.")
            return
        }
        let resolution = routeFactory.web(url: url, session: sessionToken)
        guard resolution is AppRouteResolutionAccepted else { return }

        path.append(HomeDestination.link(url: Self.productWebURL(url)))
    }

    static func productWebURL(_ url: String, configuredBase: String = KlasUrls.shared.KLAS_PLUS_BASE) -> String {
        #if DEBUG
        guard let base = URLComponents(string: configuredBase),
              base.scheme == "http", let host = base.host,
              base.user == nil, base.password == nil,
              var product = URLComponents(string: url),
              product.scheme?.lowercased() == "https",
              product.host?.lowercased() == "klasplus.yuntae.in",
              product.port == nil || product.port == 443,
              product.user == nil, product.password == nil else { return url }

        product.scheme = base.scheme
        product.host = host
        product.port = base.port
        return product.string ?? url
        #else
        return url
        #endif
    }

    func openExternal(url: String) {
        if DemoSession.shared.active && DemoWebScripts.shared.isSchoolUrl(url: url) {
            showToast("데모 모드에서는 학교 페이지를 사용할 수 없어요.")
            return
        }
        _ = navigator.openValidated(rawValue: url)
    }

    func openBoardList(path: String, title: String, subjectId: String, yearSemester: String) {
        guard let token = sessionToken else { return }
        let resolution = routeFactory.boardList(
            path: path,
            title: title,
            subjectId: subjectId,
            yearSemester: yearSemester,
            session: token
        )
        if resolution is AppRouteResolutionAccepted {
            self.path.append(HomeDestination.boardList(
                path: path,
                title: title,
                subjectId: subjectId,
                yearSemester: yearSemester
            ))
        }
    }

    func openBoardView(
        path: String,
        boardNumber: String,
        masterNumber: String,
        subjectId: String,
        yearSemester: String
    ) {
        guard let token = sessionToken else { return }
        let resolution = routeFactory.boardView(
            path: path,
            boardNumber: boardNumber,
            masterNumber: masterNumber,
            subjectId: subjectId,
            yearSemester: yearSemester,
            session: token
        )
        if resolution is AppRouteResolutionAccepted {
            self.path.append(HomeDestination.boardView(
                path: path,
                boardNumber: boardNumber,
                masterNumber: masterNumber,
                subjectId: subjectId,
                yearSemester: yearSemester
            ))
        }
    }

    func openLecturePlan(subjectId: String) {
        guard let token = sessionToken else { return }
        let resolution = routeFactory.lecturePlan(subjectId: subjectId, session: token)
        if resolution is AppRouteResolutionAccepted {
            path.append(HomeDestination.lecturePlan(subjectId: subjectId))
        }
    }

    func openSettings() {
        showOptionsMenu = false
        path.append(HomeDestination.settings)
    }

    func synchronizeLockSettings(_ settings: AppLockSettings) {
        settingsWebHolder?.evaluate(IosWebCallbacks.shared.appLockSettingChanged(settings: settings))
        settingsWebHolder?.evaluate(IosWebCallbacks.shared.requestSettingsReload())
    }

    func attachSettingsWebView(_ holder: WebViewHolder) {
        settingsWebHolder = holder
    }

    func selectYearHakgi(_ value: String) {
        yearHakgi = value
        homeRuntime.saveYearHakgi(value: value)
        showYearHakgiPicker = false
        reloadHome()
        let script = IosWebCallbacks.shared.receiveYearHakgi(value: value)
        homeHolder?.evaluate(script)
        settingsWebHolder?.evaluate(script)
    }

    func applyTheme(_ type: String) {
        guard ["light", "dark", "system"].contains(type) else { return }
        theme = type
        homeRuntime.saveTheme(value: type)
    }

    func reloadHome() {
        if bootstrapPhase == .ready && homeHolder != nil {
            refreshPhase = .fetching
        } else {
            isPageLoading = true
        }
        homeRuntime.refreshHome(yearHakgi: yearHakgi, userAgent: Self.platformUserAgent()) { [weak self] result in
            Task { @MainActor in
                self?.handleRefresh(result)
            }
        }
    }

    func confirmDatePicker() {
        let value = Self.dateTimeFormatter.string(from: datePickerDate)
        homeHolder?.evaluate(IosWebCallbacks.shared.setDateTime(value: value, isStart: datePickerIsStart))
        showDatePicker = false
    }

    func presentUnavailable() {
        showToast("곧 지원 예정입니다.")
    }

    func requestIdCardQRValue() {
        if DemoSession.shared.active {
            homeHolder?.evaluate(IosWebCallbacks.shared.receiveIdCardQRValue(libraryQR: "KLASPLUS-DEMO-NOT-VALID", idCardQR: "KLASPLUS-DEMO-NOT-VALID"))
            return
        }
        contextualSetup.dismiss()
        isIdCardModalActive = true
        captureIdCardBrightness()
        UIScreen.main.brightness = 1.0
        homeHolder?.webView.allowsBackForwardNavigationGestures = false

        let state = IdCardQrRequestState()
        let notifyWeb: () -> Void = { [weak self] in
            self?.homeHolder?.evaluate(
                IosWebCallbacks.shared.receiveIdCardQRValue(
                    libraryQR: state.libraryQR,
                    idCardQR: state.studentQR
                )
            )
        }

        libraryService.getLibraryQrData { result in
            state.libraryQR = (result as? LibraryQrResultSuccess)?.data.values["qr_code"] ?? ""
            notifyWeb()
        }

        idCardProbe?.cancel()
        let probe = IdCardQrFetcher(repository: idCardQrRepository) { [weak self] value in
            state.studentQR = value
            notifyWeb()
            self?.idCardProbe = nil
        }
        idCardProbe = probe
        probe.start()
    }

    func handleAppWillResignActive() {
        guard isIdCardModalActive else { return }
        restoreIdCardBrightness()
    }

    func endIdCardModalIfNeeded() {
        guard isIdCardModalActive else { return }
        isIdCardModalActive = false
        idCardProbe?.cancel()
        idCardProbe = nil
        restoreIdCardBrightness()
        if !isWebBottomSheetOpen && !isSearchOverlayOpen {
            homeHolder?.webView.allowsBackForwardNavigationGestures = true
        }
    }

    private func captureIdCardBrightness() {
        if idCardOriginalBrightness == nil {
            idCardOriginalBrightness = UIScreen.main.brightness
        }
    }

    private func restoreIdCardBrightness() {
        if let idCardOriginalBrightness {
            UIScreen.main.brightness = idCardOriginalBrightness
        }
        idCardOriginalBrightness = nil
    }

    func startQrCheckIn(
        subjectId: String,
        subjectName: String,
        yearHakgi: String,
        requireParsedTerm: Bool
    ) {
        guard qrScanLaunchGuard.tryAcquire() else { return }
        guard let session = sessionToken,
              !subjectId.isEmpty,
              !subjectName.isEmpty else {
            qrScanLaunchGuard.release()
            showToast(
                requireParsedTerm
                    ? "QR출석을 위한 정보를 불러오지 못했어요. 다시 시도해주세요."
                    : "출석 정보를 확인하지 못했습니다."
            )
            return
        }
        guard let term = yearAndSemester(from: yearHakgi, requireParsedTerm: requireParsedTerm) else {
            qrScanLaunchGuard.release()
            showToast("QR출석을 위한 정보를 불러오지 못했어요. 다시 시도해주세요.")
            return
        }
        qrPhase = .preparing
        qrTask = Task { @MainActor in
            var scannerLaunched = false
            defer {
                if !scannerLaunched {
                    if qrPhase == .preparing { qrPhase = .idle }
                    qrScanLaunchGuard.release()
                }
            }
            let request = QrPreparationRequest(
                year: term.year,
                semester: term.semester,
                subjectId: subjectId,
                subjectName: subjectName
            )
            let prepared = await prepareAttendance(request, session: session)
            guard !Task.isCancelled else { return }
            if let success = prepared as? QrPreparationResultSuccess {
                qrPhase = .idle
                scannerLaunched = true
                await scanAndCheckIn(payload: success.payload, session: session)
                return
            }
            if prepared is QrPreparationResultUnsupportedSubject {
                showToast("QR출석이 지원되지 않는 강의입니다.")
                return
            }
            if prepared is QrPreparationResultSessionExpired {
                presentQrSessionExpired()
                return
            }
            showToast("출석 정보를 불러오지 못했습니다. 잠시 후 다시 시도해주세요.")
        }
    }

    func dismissQrAlert() {
        qrPhase = .idle
        if releaseQrGuardOnDismiss {
            qrScanLaunchGuard.release()
            releaseQrGuardOnDismiss = false
        }
    }

    var usesOverlayQrScanner: Bool { qrScanner == nil }

    func finishQrScan(_ result: QrScanResult) {
        guard qrScanCompletion != nil || isPresentingQrScanner else { return }
        isPresentingQrScanner = false
        let completion = qrScanCompletion
        qrScanCompletion = nil
        completion?(result)
    }

    var qrAlertTitle: String {
        if case let .result(title, _) = qrPhase { return title }
        return ""
    }

    var qrAlertMessage: String {
        if case let .result(_, message) = qrPhase { return message }
        return ""
    }

    var isQrAlertPresented: Bool {
        if case .result = qrPhase { return true }
        return false
    }

    func dispose() {
        isSearchOverlayOpen = false
        qrTask?.cancel()
        qrTask = nil
        qrScanLaunchGuard.release()
        qrPhase = .idle
        finishQrScan(QrScanResultCancelled())
        let holder = homeHolder
        homeHolder = nil
        holder?.dispose()
        activeVideoModel = nil
    }

    func presentLogoutConfirm() {
        showOptionsMenu = false
        Task { @MainActor in
            showLogoutConfirm = true
        }
    }

    func confirmLogout() {
        homeHolder?.evaluate(IosWebCallbacks.shared.resetSearch())
        isSearchOverlayOpen = false
        homeRuntime.logout { [weak self] in
            Task { @MainActor in
                self?.dispose()
                self?.onLogout()
            }
        }
    }

    func openOfficialAppStore() {
        openAppStore(id: "1510521632")
    }

    func openLibraryAppStore() {
        openAppStore(id: "1192646132")
    }

    private func openAppStore(id: String) {
        showOptionsMenu = false
        guard let storeURL = URL(string: "https://apps.apple.com/kr/app/id\(id)") else { return }
        UIApplication.shared.open(storeURL) { [weak self] opened in
            guard !opened else { return }
            Task { @MainActor in
                self?.showToast("App Store를 열 수 없습니다.")
            }
        }
    }

    func showToast(_ message: String) {
        withAnimation(.easeInOut(duration: 0.2)) {
            toastMessage = message
        }
        ToastBanner.show(message)
        UIAccessibility.post(notification: .announcement, argument: message)
        toastTask?.cancel()
        toastTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            withAnimation(.easeInOut(duration: 0.2)) {
                if toastMessage == message {
                    toastMessage = nil
                }
            }
        }
    }

    func performHaptic(_ type: String) {
        _ = haptics.performLegacy(contractName: type)
    }

    func presentYearHakgiPicker(isUpdate: Bool = false) {
        yearHakgiPickerIsUpdate = isUpdate
        showYearHakgiPicker = true
    }

    func openDateTimePicker(currentDateTime: String?, isStart: Bool) {
        datePickerIsStart = isStart
        if let currentDateTime, !currentDateTime.isEmpty {
            if let parsed = Self.dateTimeFormatter.date(from: currentDateTime) {
                datePickerDate = parsed
            }
        } else {
            datePickerDate = Date()
        }
        showDatePicker = true
    }

    func handleBootstrap(_ result: HomeBootstrapResult) {
        if let ready = result as? HomeBootstrapResultReady {
            applyReady(ready)
            attachHomeHolder()
            let tab = pendingWidgetTab ?? "feed"
            pendingWidgetTab = nil
            switchToTab(tab)
            bootstrapPhase = .ready
            if ready.promptYearHakgiChange {
                presentYearHakgiPicker(isUpdate: true)
            }
            return
        }
        if let empty = result as? HomeBootstrapResultEmptyTerms {
            sessionToken = empty.sessionToken
            bootstrapPhase = .emptyTerms
            return
        }
        if result is HomeBootstrapResultSessionExpired {
            bootstrapPhase = .sessionExpired
            return
        }
        if let failure = result as? HomeBootstrapResultFailure {
            bootstrapPhase = .failed(failure.message)
        }
    }

    func handleRefresh(_ result: HomeBootstrapResult) {
        if let ready = result as? HomeBootstrapResultReady {
            applyReady(ready)
            // 초기 bootstrap 실패 후 재시도에서는 아직 Home holder가 없으므로 새로 연결.
            if homeHolder == nil {
                attachHomeHolder()
                currentTab = ""
                let tab = pendingWidgetTab ?? "feed"
                pendingWidgetTab = nil
                switchToTab(tab)
            } else {
                reloadCurrentTab(usingOverlay: refreshPhase == .fetching)
            }
            bootstrapPhase = .ready
            return
        }
        if let empty = result as? HomeBootstrapResultEmptyTerms {
            refreshPhase = .idle
            sessionToken = empty.sessionToken
            bootstrapPhase = .emptyTerms
            return
        }
        if result is HomeBootstrapResultSessionExpired {
            refreshPhase = .idle
            bootstrapPhase = .sessionExpired
            return
        }
        isPageLoading = false
        refreshPhase = .idle
        if let failure = result as? HomeBootstrapResultFailure {
            showToast(failure.message)
        }
    }

    private func applyReady(_ ready: HomeBootstrapResultReady) {
        sessionToken = ready.sessionToken
        yearHakgi = ready.yearHakgi
        yearHakgiList = ready.yearHakgiListJoined.split(separator: "&").map(String.init)
        timetableJson = ready.timetableJson
        deadlineJson = ready.deadlineJson
    }

    private func attachHomeHolder() {
        homeHolder?.dispose()
        let adapter = HomeBridgeHostAdapter(coordinator: self)
        homeHost = adapter
        let holder = WebViewHolder.withLegacyBridge(
            surface: .home,
            handler: IosHomeLegacyBridgeCommandHandler(host: adapter)
        )
        homeHolder = holder
    }

    static func platformUserAgent() -> String {
        (WKWebView().value(forKey: "userAgent") as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .nilIfEmpty ?? "Mozilla/5.0"
    }

    private func scanAndCheckIn(payload: QrAttendancePayload, session: SecretValue) async {
        let scan = await performScan()
        guard !Task.isCancelled else {
            qrScanLaunchGuard.release()
            return
        }
        if scan is QrScanResultCancelled {
            qrScanLaunchGuard.release()
            return
        }
        if scan is QrScanResultPermissionRequired {
            presentQrResult(
                title: "QR 스캔 실패",
                message: "카메라 권한을 허용해주세요."
            )
            return
        }
        if let failed = scan as? QrScanResultFailed {
            presentQrResult(
                title: "QR 스캔 실패",
                message: scannerFailureMessage(failed.reason)
            )
            return
        }
        guard let success = scan as? QrScanResultSuccess else {
            qrScanLaunchGuard.release()
            return
        }
        qrPhase = .authenticating
        let checked = await submitCheckIn(payload: payload, session: session, scanned: SecretValue.companion.of(value: success.value))
        guard !Task.isCancelled else {
            qrScanLaunchGuard.release()
            qrPhase = .idle
            return
        }
        if checked is QrCheckInResultSuccess {
            _ = haptics.performLegacy(contractName: "CONFIRM")
            presentQrResult(title: "출석 체크 성공", message: "정상적으로 출석 처리 되었습니다.")
            return
        }
        if let rejected = checked as? QrCheckInResultRejected {
            _ = haptics.performLegacy(contractName: "REJECT")
            presentQrResult(
                title: "출석 체크 실패",
                message: rejectedMessages(rejected)
            )
            return
        }
        presentQrResult(title: "오류 발생", message: "출석 체크 중 오류가 발생했습니다. \(checkInErrorMessage(checked))")
    }

    private func performScan() async -> QrScanResult {
        if let qrScanner {
            isPresentingQrScanner = true
            defer { isPresentingQrScanner = false }
            return await qrScanner.scan()
        }
        return await withCheckedContinuation { continuation in
            qrScanCompletion = { continuation.resume(returning: $0) }
            isPresentingQrScanner = true
        }
    }

    private func presentQrResult(title: String, message: String) {
        releaseQrGuardOnDismiss = true
        qrPhase = .result(title: title, message: message)
    }

    private func presentQrSessionExpired() {
        path = NavigationPath()
        qrPhase = .idle
        bootstrapPhase = .sessionExpired
    }

    private func prepareAttendance(
        _ request: QrPreparationRequest,
        session: SecretValue
    ) async -> QrPreparationResult {
        if let prepareCheckInOverride {
            return await prepareCheckInOverride(request, session)
        }
        return await withCheckedContinuation { continuation in
            attendanceRepository.prepareCheckIn(
                session: session,
                userAgent: klasUserAgent(),
                request: request,
                completionHandler: { result, _ in
                    continuation.resume(returning: result ?? QrPreparationResultNetworkFailure.shared)
                }
            )
        }
    }

    private func submitCheckIn(
        payload: QrAttendancePayload,
        session: SecretValue,
        scanned: SecretValue
    ) async -> QrCheckInResult {
        if let checkInOverride {
            return await checkInOverride(payload, session, scanned)
        }
        return await withCheckedContinuation { continuation in
            attendanceRepository.checkIn(
                session: session,
                userAgent: klasUserAgent(),
                payload: payload,
                scannedCode: scanned,
                completionHandler: { result, _ in
                    continuation.resume(returning: result ?? QrCheckInResultNetworkFailure.shared)
                }
            )
        }
    }

    private func klasUserAgent() -> KlasUserAgent {
        KlasUserAgent.companion.fromPlatform(value: Self.platformUserAgent())
    }

    private func yearAndSemester(
        from yearHakgi: String,
        requireParsedTerm: Bool
    ) -> (year: String, semester: String)? {
        if let term = AcademicTermKey.companion.parse(value: yearHakgi) {
            return (term.year, term.semester)
        }
        if requireParsedTerm { return nil }
        let now = Date()
        let calendar = Calendar.current
        let year = String(calendar.component(.year, from: now))
        let month = calendar.component(.month, from: now)
        let semester = month < 8 ? "1" : "2"
        return (year, semester)
    }

    private func scannerFailureMessage(_ reason: String) -> String {
        switch reason {
        case "scanner_camera_permission_required":
            return "카메라 권한을 허용해주세요."
        case "scanner_unavailable":
            return "이 기기에서는 카메라를 사용할 수 없습니다."
        default:
            return "QR 스캔 중 오류가 발생했습니다: \(reason)"
        }
    }

    private func checkInErrorMessage(_ result: QrCheckInResult) -> String {
        if result is QrCheckInResultSessionExpired {
            return "로그인 세션이 만료되었습니다. 앱을 재시작한 후 다시 시도해보세요."
        }
        if result is QrCheckInResultTimeout {
            return "서버 응답 시간이 초과되었습니다."
        }
        if result is QrCheckInResultNetworkFailure {
            return "네트워크 연결을 확인해주세요."
        }
        if let http = result as? QrCheckInResultHttpFailure {
            return "서버 오류: \(http.statusCode)"
        }
        if result is QrCheckInResultEmptyResponse {
            return "응답 내용이 비어있습니다."
        }
        return "서버 응답을 처리하지 못했습니다."
    }

    private func rejectedMessages(_ rejected: QrCheckInResultRejected) -> String {
        let values = rejected.messages as? [String] ?? (rejected.messages as? NSArray as? [String]) ?? []
        return values.joined(separator: " ")
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}

final class HomeBridgeHostAdapter: HomeBridgeHost {
    func requestSearchData() {
        Task { @MainActor in
            guard let coordinator else { return }
            coordinator.homeHolder?.evaluate(IosWebCallbacks.shared.receiveSearchData(json: coordinator.homeRuntime.searchDataJson()))
            if let token = coordinator.sessionToken {
                coordinator.homeHolder?.evaluate(IosWebCallbacks.shared.receiveToken(token: token.reveal()))
            }
        }
    }

    func setSearchOverlayOpen(open: Bool) {
        Task { @MainActor in
            coordinator?.isSearchOverlayOpen = open
            coordinator?.homeHolder?.webView.allowsBackForwardNavigationGestures = !(open || coordinator?.isWebBottomSheetOpen == true)
        }
    }

    func openSearchBoard(kind: String, term: String, courseId: String, boardNo: String, masterNo: String) {
        Task { @MainActor in
            guard let coordinator, coordinator.homeRuntime.canOpenSearchCourse(term: term, courseId: courseId),
                  boardNo.range(of: "^[0-9]{1,20}$", options: .regularExpression) != nil,
                  masterNo.range(of: "^[0-9A-Za-z_-]{1,64}$", options: .regularExpression) != nil else { return }
            let paths = ["notice": "d052b8f845784c639f036b102fdc3023", "material": "6972896bfe72408eb72926780e85d041"]
            guard let path = paths[kind] else { return }
            coordinator.openBoardView(path: path, boardNumber: boardNo, masterNumber: masterNo, subjectId: courseId, yearSemester: term)
        }
    }
    weak var coordinator: HomeCoordinator?

    init(coordinator: HomeCoordinator) {
        self.coordinator = coordinator
    }

    func changeTab(tab: String) {
        Task { @MainActor in coordinator?.switchToTab(tab) }
    }

    func evaluate(url: String, yearHakgi: String, subj: String) {
        Task { @MainActor in coordinator?.openTask(path: url, subjectId: subj, yearSemester: yearHakgi) }
    }

    func openPage(url: String) {
        Task { @MainActor in coordinator?.openWeb(url: url) }
    }

    func openExternalPage(url: String) {
        Task { @MainActor in coordinator?.openExternal(url: url) }
    }

    func completePageLoad() {
        Task { @MainActor in coordinator?.injectHomePageLoad() }
    }

    func openLibraryQR() {
        Task { @MainActor in coordinator?.libraryQr?.presentQrFromApp() }
    }

    func openLibraryQRSettingsModal() {
        Task { @MainActor in coordinator?.libraryQr?.presentSettingsFromWebIdCard() }
    }

    func openLectureActivity(subj: String, subjName: String) {
        Task { @MainActor in coordinator?.openLecture(subjectId: subj, subjectName: subjName) }
    }

    func qrCheckIn(subjId: String, subjName: String) {
        Task { @MainActor in
            coordinator?.startQrCheckIn(
                subjectId: subjId,
                subjectName: subjName,
                yearHakgi: coordinator?.yearHakgi ?? "",
                requireParsedTerm: false
            )
        }
    }

    func openDateTimePicker(currentDateTime: String?, isStart: Bool) {
        Task { @MainActor in coordinator?.openDateTimePicker(currentDateTime: currentDateTime, isStart: isStart) }
    }

    func syncCalendar() {
        Task { @MainActor in
            coordinator?.homeRuntime.requestCalendarSync(userAgent: HomeCoordinator.platformUserAgent())
        }
    }

    func openWebViewBottomSheet() {
        Task { @MainActor in
            coordinator?.isWebBottomSheetOpen = true
            coordinator?.homeHolder?.webView.allowsBackForwardNavigationGestures = false
        }
    }

    func closeWebViewBottomSheet() {
        Task { @MainActor in
            coordinator?.endIdCardModalIfNeeded()
            coordinator?.isWebBottomSheetOpen = false
            coordinator?.homeHolder?.webView.allowsBackForwardNavigationGestures = coordinator?.isSearchOverlayOpen != true
        }
    }

    func openOptionsMenu() {
        Task { @MainActor in coordinator?.showOptionsMenu = true }
    }

    func openYearHakgiBottomSheet() {
        Task { @MainActor in coordinator?.presentYearHakgiPicker() }
    }

    func reload() {
        Task { @MainActor in coordinator?.reloadHome() }
    }

    func performHapticFeedback(type: String) {
        Task { @MainActor in coordinator?.performHaptic(type) }
    }

    func requestIdCardQRValue() {
        Task { @MainActor in coordinator?.requestIdCardQRValue() }
    }
}

private final class IdCardQrRequestState {
    var libraryQR = "pending"
    var studentQR = "pending"
}
