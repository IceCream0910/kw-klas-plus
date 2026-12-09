import Foundation
import Shared
import WebKit
import XCTest
@testable import kw_klas_plus

final class IosHomeHostTests: XCTestCase {
    @MainActor
    func testDeployedDemoAlertReturnsToJavaScriptWithoutBlockingWebInput() throws {
        XCTAssertTrue(DemoSession.shared.begin(accountId: "0000000000", password: "KlasplusDemo!123"))
        defer { DemoSession.shared.end() }
        let holder = WebViewHolder()
        defer { holder.dispose() }
        try loadHTML(holder.webView, """
            <html><body><button id="next" onclick="window.clicked=true">Next</button></body></html>
            """, baseURL: URL(string: "https://klasplus.yuntae.in/lectureHome")!)
        let resumed = expectation(description: "배포 웹의 alert 이후 JS 실행과 클릭 복원")
        holder.webView.evaluateJavaScript("""
            alert('데모 모드에서는 학교 페이지를 사용할 수 없어요.');
            document.getElementById('next').click(); window.clicked;
            """) { value, error in
                XCTAssertNil(error)
                XCTAssertEqual(value as? Bool, true)
                XCTAssertNil(holder.javaScriptAlertMessage)
                resumed.fulfill()
            }
        wait(for: [resumed], timeout: 10)
    }

    @MainActor
    func testContextualLockSetupSynchronizesSettingsCallbackAndVisibilityReload() throws {
        let coordinator = makeHomeCoordinator()
        let holder = WebViewHolder()
        defer { holder.dispose(); coordinator.dispose() }
        try loadHTML(holder.webView, """
            <html><body><script>
            window.settingsReloads = 0;
            window.onAppLockSettingChanged = value => { window.lockSettings = value; };
            document.addEventListener('visibilitychange', () => { window.settingsReloads += 1; });
            </script></body></html>
            """, baseURL: URL(string: "https://klasplus.yuntae.in/settings")!)
        coordinator.attachSettingsWebView(holder)
        coordinator.synchronizeLockSettings(AppLockSettings(enabled: true, biometricEnabled: true, hasPassword: true))
        let synced = expectation(description: "잠금 상태와 기존 Web 설정 재조회 동기화")
        holder.webView.evaluateJavaScript("({settings: window.lockSettings, reloads: window.settingsReloads})") { value, error in
            XCTAssertNil(error)
            let result = value as? [String: Any]
            let settings = result?["settings"] as? [String: Any]
            XCTAssertEqual(settings?["enabled"] as? Bool, true)
            XCTAssertEqual(settings?["biometric"] as? Bool, true)
            XCTAssertEqual(settings?["hasPassword"] as? Bool, true)
            XCTAssertEqual(result?["reloads"] as? Int, 1)
            synced.fulfill()
        }
        wait(for: [synced], timeout: 5)
    }

    func testWebViewUserAgentUsesIosAppToken() {
        let token = WebViewHolder.iosAppUserAgentToken
        XCTAssertTrue(token.hasPrefix("iOSApp_v"), token)
        XCTAssertNotNil(Int(token.dropFirst("iOSApp_v".count)), token)

        let holder = WebViewHolder.withLegacyBridge(
            surface: .home,
            handler: AcceptingBridgeCommandHandler()
        )
        defer { holder.dispose() }
        let userAgent = holder.webView.value(forKey: "userAgent") as? String ?? ""
        XCTAssertTrue(userAgent.contains(token), userAgent)
        XCTAssertFalse(userAgent.contains("AndroidApp_v"), userAgent)
        XCTAssertEqual(holder.webView.scrollView.contentInsetAdjustmentBehavior, .never)
        XCTAssertEqual(holder.webView.scrollView.contentInset, .zero)
    }

    func testWebViewHolderKeepsViewportAndIdentityPoliciesStable() {
        let holder = WebViewHolder.withLegacyBridge(
            surface: .home,
            handler: AcceptingBridgeCommandHandler()
        )
        defer { holder.dispose() }

        let first = holder.webView
        let second = holder.webView
        XCTAssertTrue(first === second)
        XCTAssertEqual(first.scrollView.keyboardDismissMode, .interactive)
        XCTAssertFalse(first.isOpaque)
        XCTAssertEqual(first.backgroundColor, .clear)
        XCTAssertEqual(first.scrollView.backgroundColor, .clear)
        XCTAssertTrue(WebSurfaceViewportScript.source.contains("visualViewport"))
        XCTAssertTrue(WebSurfaceViewportScript.source.contains("klas-visual-viewport-height"))
        XCTAssertTrue(WebSurfaceViewportScript.source.contains("__klasPlusViewportPublishing"))
        XCTAssertTrue(WebSurfaceLayoutPolicy.product.extendsUnderHomeIndicator)
        XCTAssertFalse(WebSurfaceLayoutPolicy.embedded.extendsUnderHomeIndicator)
    }

    func testJavaScriptAlertCompletionStaysOnThePresentingHolder() {
        let primary = WebViewHolder()
        let secondary = WebViewHolder()
        defer {
            primary.dispose()
            secondary.dispose()
        }

        var primaryConfirmed = false
        var secondaryConfirmed = false
        primary.presentJavaScriptAlert(message: "ui") { primaryConfirmed = true }
        secondary.presentJavaScriptAlert(message: "klas") { secondaryConfirmed = true }

        primary.confirmJavaScriptAlert()
        XCTAssertTrue(primaryConfirmed)
        XCTAssertNil(primary.javaScriptAlertMessage)
        XCTAssertFalse(secondaryConfirmed)
        XCTAssertEqual(secondary.javaScriptAlertMessage, "klas")

        secondary.confirmJavaScriptAlert()
        XCTAssertTrue(secondaryConfirmed)
        XCTAssertNil(secondary.javaScriptAlertMessage)
    }

    func testJavaScriptAlertPresentationKeepsStickyHolderUntilDismissed() {
        let primary = WebViewHolder()
        let secondary = WebViewHolder()
        defer {
            primary.dispose()
            secondary.dispose()
        }
        primary.presentJavaScriptAlert(message: "ui") {}
        secondary.presentJavaScriptAlert(message: "klas") {}

        let first = WebJavaScriptAlertPresentation.holder(
            primary: primary,
            secondary: secondary,
            secondaryEnabled: true,
            sticky: nil
        )
        XCTAssertTrue(first === primary)

        let sticky = WebJavaScriptAlertPresentation.holder(
            primary: primary,
            secondary: secondary,
            secondaryEnabled: true,
            sticky: primary
        )
        XCTAssertTrue(sticky === primary)

        primary.confirmJavaScriptAlert()
        let queued = WebJavaScriptAlertPresentation.holder(
            primary: primary,
            secondary: secondary,
            secondaryEnabled: true,
            sticky: primary
        )
        XCTAssertTrue(queued === secondary)
    }

    func testJavaScriptAlertPresentationIgnoresDisabledSecondary() {
        let primary = WebViewHolder()
        let secondary = WebViewHolder()
        defer {
            primary.dispose()
            secondary.dispose()
        }
        secondary.presentJavaScriptAlert(message: "klas") {}

        XCTAssertNil(
            WebJavaScriptAlertPresentation.holder(
                primary: primary,
                secondary: secondary,
                secondaryEnabled: false,
                sticky: nil
            )
        )

        primary.presentJavaScriptAlert(message: "ui") {}
        let visible = WebJavaScriptAlertPresentation.holder(
            primary: primary,
            secondary: secondary,
            secondaryEnabled: false,
            sticky: nil
        )
        XCTAssertTrue(visible === primary)
    }

    func testJavaScriptAlertSuppressionCompletesWithoutPresenting() {
        let holder = WebViewHolder()
        defer { holder.dispose() }

        var suppressedCount = 0
        var presented = false
        holder.suppressJavaScriptAlertContaining = LectureScreenModel.bootstrapLectureErrorMarker
        holder.onSuppressedJavaScriptAlert = { suppressedCount += 1 }

        holder.presentJavaScriptAlert(message: "오류가 발생하였습니다.") { presented = true }
        XCTAssertEqual(suppressedCount, 1)
        XCTAssertTrue(presented)
        XCTAssertNil(holder.javaScriptAlertMessage)

        presented = false
        holder.presentJavaScriptAlert(message: "다른 안내") { presented = true }
        XCTAssertEqual(suppressedCount, 1)
        XCTAssertEqual(holder.javaScriptAlertMessage, "다른 안내")
        XCTAssertFalse(presented)
        holder.confirmJavaScriptAlert()
        XCTAssertTrue(presented)
    }

    func testJavaScriptConfirmAnswersCompleteHandler() {
        let holder = WebViewHolder()
        defer { holder.dispose() }

        var answered: Bool?
        holder.presentJavaScriptConfirm(message: "수강하시겠습니까?") { answered = $0 }
        XCTAssertEqual(holder.javaScriptConfirmMessage, "수강하시겠습니까?")
        holder.answerJavaScriptConfirm(true)
        XCTAssertEqual(answered, true)
        XCTAssertNil(holder.javaScriptConfirmMessage)

        holder.presentJavaScriptConfirm(message: "취소 테스트") { answered = $0 }
        holder.answerJavaScriptConfirm(false)
        XCTAssertEqual(answered, false)
        XCTAssertNil(holder.javaScriptConfirmMessage)
    }

    func testJavaScriptConfirmPresentationIgnoresDisabledSecondary() {
        let primary = WebViewHolder()
        let secondary = WebViewHolder()
        defer {
            primary.dispose()
            secondary.dispose()
        }
        secondary.presentJavaScriptConfirm(message: "klas") { _ in }

        XCTAssertNil(
            WebJavaScriptConfirmPresentation.holder(
                primary: primary,
                secondary: secondary,
                secondaryEnabled: false,
                sticky: nil
            )
        )

        primary.presentJavaScriptConfirm(message: "ui") { _ in }
        let visible = WebJavaScriptConfirmPresentation.holder(
            primary: primary,
            secondary: secondary,
            secondaryEnabled: false,
            sticky: nil
        )
        XCTAssertTrue(visible === primary)
    }

    func testBootstrapLectureErrorMatcher() {
        XCTAssertTrue(LectureScreenModel.isBootstrapLectureError("오류가 발생하였습니다."))
        XCTAssertFalse(LectureScreenModel.isBootstrapLectureError("다른 안내"))
    }

    @MainActor
    func testLectureConsumesNativeBackWhenKlasOverlayHasNoHistory() {
        let coordinator = makeHomeCoordinator()
        defer { coordinator.dispose() }
        let model = LectureScreenModel(
            subjectId: "TEST001",
            subjectName: "테스트강의",
            yearSemester: "2026,1",
            sessionToken: SecretValue.companion.of(value: "session"),
            coordinator: coordinator
        )
        defer {
            model.uiHolder.dispose()
            model.klasHolder.dispose()
        }

        XCTAssertFalse(model.consumesNativeBack)
        model.showingKlas = true
        XCTAssertTrue(model.consumesNativeBack)
        XCTAssertFalse(model.klasHolder.navigationState.canGoBack)
    }

    @MainActor
    func testOpenLectureWindowExpiryEndsSuppressionWithoutSecondCall() {
        let coordinator = makeHomeCoordinator()
        defer { coordinator.dispose() }
        let model = LectureScreenModel(
            subjectId: "TEST001",
            subjectName: "테스트강의",
            yearSemester: "2026,1",
            sessionToken: SecretValue.companion.of(value: "session"),
            coordinator: coordinator
        )
        defer {
            model.uiHolder.dispose()
            model.klasHolder.dispose()
        }

        model.handleKlasNavigation(
            WebNavigationState(loadPhase: .ready(url: "https://klas.kw.ac.kr/std/cmn/frame/Frame.do"))
        )
        XCTAssertEqual(model.bootstrap, .opening)
        XCTAssertEqual(
            model.klasHolder.suppressJavaScriptAlertContaining,
            LectureScreenModel.bootstrapLectureErrorMarker
        )

        model.handleOpenLectureWindowExpired()
        XCTAssertEqual(model.bootstrap, .finished)
        XCTAssertNil(model.klasHolder.suppressJavaScriptAlertContaining)
    }

    @MainActor
    func testWebContentTerminationResetsLectureBootstrapBeforeLctrumHome() {
        let coordinator = makeHomeCoordinator()
        defer { coordinator.dispose() }
        let model = LectureScreenModel(
            subjectId: "TEST001",
            subjectName: "테스트강의",
            yearSemester: "2026,1",
            sessionToken: SecretValue.companion.of(value: "session"),
            coordinator: coordinator
        )
        defer {
            model.uiHolder.dispose()
            model.klasHolder.dispose()
        }
        _ = model.klasHolder.webView

        model.handleKlasNavigation(
            WebNavigationState(loadPhase: .ready(url: "https://klas.kw.ac.kr/std/cmn/frame/Frame.do"))
        )
        XCTAssertEqual(model.bootstrap, .opening)

        model.klasHolder.handleWebContentProcessDidTerminate()
        XCTAssertEqual(model.bootstrap, .idle)
        XCTAssertNil(model.klasHolder.suppressJavaScriptAlertContaining)

        model.handleKlasNavigation(
            WebNavigationState(loadPhase: .ready(url: "https://klas.kw.ac.kr/std/cmn/frame/Frame.do"))
        )
        XCTAssertEqual(model.bootstrap, .opening)
    }

    @MainActor
    func testWebContentTerminationDoesNotResetAfterLectureHome() {
        let coordinator = makeHomeCoordinator()
        defer { coordinator.dispose() }
        let model = LectureScreenModel(
            subjectId: "TEST001",
            subjectName: "테스트강의",
            yearSemester: "2026,1",
            sessionToken: SecretValue.companion.of(value: "session"),
            coordinator: coordinator
        )
        defer {
            model.uiHolder.dispose()
            model.klasHolder.dispose()
        }

        model.handleKlasNavigation(
            WebNavigationState(loadPhase: .ready(url: "https://klas.kw.ac.kr/std/cmn/frame/Frame.do"))
        )
        model.handleKlasNavigation(
            WebNavigationState(loadPhase: .ready(url: "https://klas.kw.ac.kr/std/lis/evltn/LctrumHomeStdPage.do"))
        )
        XCTAssertEqual(model.bootstrap, .finished)

        model.prepareLectureBootstrapAfterWebContentTermination()
        XCTAssertEqual(model.bootstrap, .finished)
    }

    func testWindowWidthClassKeepsResponsiveBoundaries() {
        XCTAssertEqual(AppWindowWidthClass.classify(width: 599), .compact)
        XCTAssertEqual(AppWindowWidthClass.classify(width: 600), .medium)
        XCTAssertEqual(AppWindowWidthClass.classify(width: 839), .medium)
        XCTAssertEqual(AppWindowWidthClass.classify(width: 840), .expanded)
    }

    @MainActor
    func testHomeTabUrlsMatchAndroid() {
        let base = KlasUrls.shared.KLAS_PLUS_BASE
        XCTAssertEqual(
            ProductWebUrls.shared.homeTab(tab: "feed", yearHakgi: "2026,1"),
            "\(base)/feed?yearHakgi=2026,1"
        )
        XCTAssertEqual(
            ProductWebUrls.shared.homeTab(tab: "timetable", yearHakgi: "2026,1"),
            "\(base)/timetableTab?yearHakgi=2026,1"
        )
        XCTAssertEqual(
            ProductWebUrls.shared.homeTab(tab: "menu", yearHakgi: "2026,1"),
            "\(base)/profile"
        )
        XCTAssertEqual(
            HomeCoordinator.homeTab(fromUrl: "https://klasplus.yuntae.in/timetableTab?yearHakgi=2026,1"),
            "timetable"
        )
        XCTAssertEqual(
            HomeCoordinator.homeTab(fromUrl: "https://klasplus.yuntae.in/feed?yearHakgi=2026,1", fallback: "menu"),
            "feed"
        )
        XCTAssertEqual(
            HomeCoordinator.homeTab(fromUrl: "https://klasplus.yuntae.in/calendar?yearHakgi=2026,1"),
            "calendar"
        )
        XCTAssertEqual(
            HomeCoordinator.homeTab(fromUrl: "https://klasplus.yuntae.in/profile"),
            "menu"
        )
        XCTAssertEqual(
            ProductWebUrls.shared.boardList(title: "공지"),
            "\(base)/boardList?title=%EA%B3%B5%EC%A7%80"
        )
        XCTAssertEqual(
            ProductWebUrls.shared.task(path: "/std/lis/evltn/TaskStdPage.do"),
            "https://klas.kw.ac.kr/std/lis/evltn/TaskStdPage.do"
        )
    }

    @MainActor
    func testRetryAfterBootstrapFailureAttachesHomeHolder() {
        let suite = "com.icecream.kwklasplus.test.home.retry.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        defer { defaults.removePersistentDomain(forName: suite) }

        let coordinator = HomeCoordinator(
            authRuntime: IosAuthRuntime.companion.create(defaults: defaults),
            onLogout: {}
        )
        coordinator.handleBootstrap(HomeBootstrapResultFailure(message: "temporary failure"))
        XCTAssertEqual(coordinator.bootstrapPhase, .failed("temporary failure"))

        coordinator.handleRefresh(
            HomeBootstrapResultReady(
                sessionToken: SecretValue.companion.of(value: "session"),
                yearHakgi: "2026,1",
                yearHakgiListJoined: "2026,1",
                timetableJson: "{}",
                deadlineJson: "[]",
                promptYearHakgiChange: false
            )
        )

        XCTAssertEqual(coordinator.bootstrapPhase, .ready)
        XCTAssertNotNil(coordinator.homeHolder)
        coordinator.dispose()
        XCTAssertNil(coordinator.homeHolder)
    }

    @MainActor
    func testEmptyTermsKeepsSessionTokenForNotReady() {
        let coordinator = makeHomeCoordinator()
        defer { coordinator.dispose() }
        XCTAssertNil(coordinator.sessionToken)

        coordinator.handleBootstrap(
            HomeBootstrapResultEmptyTerms(
                sessionToken: SecretValue.companion.of(value: "empty-session")
            )
        )

        XCTAssertEqual(coordinator.bootstrapPhase, .emptyTerms)
        XCTAssertEqual(coordinator.sessionToken?.reveal(), "empty-session")
    }

    @MainActor
    func testHomeNavigationCompletionAndFailureClearLoadingWithoutFailingBootstrap() {
        let coordinator = makeHomeCoordinator()
        defer { coordinator.dispose() }
        coordinator.handleBootstrap(Self.readyHomeResult())

        XCTAssertEqual(coordinator.bootstrapPhase, .ready)
        XCTAssertTrue(coordinator.isPageLoading)

        coordinator.handleHomeNavigation(
            WebNavigationState(
                loadPhase: .ready(url: ProductWebUrls.shared.homeTab(tab: "feed", yearHakgi: "2026,1"))
            )
        )
        XCTAssertFalse(coordinator.isPageLoading)
        XCTAssertEqual(coordinator.bootstrapPhase, .ready)

        coordinator.isPageLoading = true
        coordinator.handleHomeNavigation(
            WebNavigationState(
                loadPhase: .failed(url: ProductWebUrls.shared.homeTab(tab: "feed", yearHakgi: "2026,1"), category: .network)
            )
        )
        XCTAssertFalse(coordinator.isPageLoading)
        XCTAssertEqual(coordinator.bootstrapPhase, .ready)
        XCTAssertEqual(
            HomeCoordinator.pageLoadFailureMessage(for: .network),
            "네트워크 연결을 확인해 주세요."
        )
        XCTAssertEqual(
            HomeCoordinator.pageLoadFailureMessage(for: .tls),
            "보안 연결에 실패했습니다."
        )
        XCTAssertEqual(
            HomeCoordinator.pageLoadFailureMessage(for: .http),
            "페이지를 불러오지 못했습니다."
        )
    }

    @MainActor
    func testReloadCurrentTabBypassesSameTabGuard() {
        let coordinator = makeHomeCoordinator()
        defer { coordinator.dispose() }
        coordinator.handleBootstrap(Self.readyHomeResult())
        XCTAssertEqual(coordinator.currentTab, "feed")

        coordinator.isPageLoading = false
        coordinator.reloadCurrentTab()

        XCTAssertEqual(coordinator.currentTab, "feed")
        XCTAssertTrue(coordinator.isPageLoading)
        XCTAssertEqual(coordinator.bootstrapPhase, .ready)
    }

    @MainActor
    func testReloadOverlayEndsAfterNavigationCompletesOrFails() {
        let coordinator = makeHomeCoordinator()
        defer { coordinator.dispose() }
        coordinator.handleBootstrap(Self.readyHomeResult())
        coordinator.isPageLoading = false

        coordinator.reloadCurrentTab(usingOverlay: true)
        XCTAssertEqual(coordinator.refreshPhase, .loadingPage)
        XCTAssertFalse(coordinator.isPageLoading)
        XCTAssertEqual(coordinator.currentTab, "feed")

        coordinator.handleHomeNavigation(
            WebNavigationState(loadPhase: .ready(url: ProductWebUrls.shared.homeTab(tab: "feed", yearHakgi: "2026,1")))
        )
        XCTAssertEqual(coordinator.refreshPhase, .idle)

        coordinator.reloadCurrentTab(usingOverlay: true)
        coordinator.handleHomeNavigation(
            WebNavigationState(loadPhase: .failed(url: nil, category: .network))
        )
        XCTAssertEqual(coordinator.refreshPhase, .idle)
        XCTAssertFalse(coordinator.isPageLoading)
    }

    func testReceivedDataCallbacksUseLegacyArgumentCounts() {
        XCTAssertTrue(IosWebCallbacks.shared.receivedData(token: "t", subjectId: "s").reveal().contains("window.receivedData"))
        let three = IosWebCallbacks.shared.receivedData(token: "t", subjectId: "s", yearHakgi: "2026,1").reveal()
        XCTAssertTrue(three.contains("\"2026,1\""))
        let four = IosWebCallbacks.shared.receivedData(
            token: "t",
            subjectId: "s",
            yearHakgi: "2026,1",
            path: "board-path"
        ).reveal()
        XCTAssertTrue(four.contains("\"board-path\""))
    }

    @MainActor
    func testCompletePageLoadInjectsReceiveToken() throws {
        let host = RecordingHomeHost()
        let holder = WebViewHolder.withLegacyBridge(
            surface: .home,
            handler: IosHomeLegacyBridgeCommandHandler(host: host)
        )
        defer { holder.dispose() }

        let html = """
        <!doctype html><html><body>
        <script>
        window.__token = null;
        window.receiveToken = function(value) { window.__token = value; };
        </script>
        </body></html>
        """
        try loadHTML(holder.webView, html, baseURL: URL(string: "https://klasplus.yuntae.in/")!, timeout: 15)
        let expectation = expectation(description: "token")
        holder.evaluate(IosWebCallbacks.shared.receiveToken(token: "session-token")) { _ in
            holder.webView.evaluateJavaScript("window.__token") { result, _ in
                XCTAssertEqual(result as? String, "session-token")
                expectation.fulfill()
            }
        }
        waitForExpectations(timeout: 15)
    }

    @MainActor
    func testNativeApiContextOmitsSessionFromCallback() throws {
        let holder = WebViewHolder.withLegacyBridge(
            surface: .home,
            handler: IosHomeLegacyBridgeCommandHandler(host: RecordingHomeHost())
        )
        defer { holder.dispose() }
        let html = """
        <!doctype html><html><body><script>
        window.__klasNativeApi = true;
        window.__token = 'unset';
        window.receiveToken = function(value) { window.__token = value; };
        </script></body></html>
        """
        try loadHTML(holder.webView, html, baseURL: URL(string: "https://klasplus.yuntae.in/")!, timeout: 15)
        let done = expectation(description: "native context")
        holder.evaluate(IosWebCallbacks.shared.receiveToken(token: "must-not-reach-web")) { _ in
            holder.webView.evaluateJavaScript("window.__token === null") { result, _ in
                XCTAssertEqual(result as? Bool, true)
                done.fulfill()
            }
        }
        waitForExpectations(timeout: 15)
    }

    @MainActor
    func testRequestIdCardQRValueDoesNotShowUnavailableToast() async {
        let suite = "com.icecream.kwklasplus.test.idcard.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        defer { defaults.removePersistentDomain(forName: suite) }
        let coordinator = HomeCoordinator(
            authRuntime: IosAuthRuntime.companion.create(defaults: defaults),
            onLogout: {}
        )
        coordinator.requestIdCardQRValue()
        try? await Task.sleep(nanoseconds: 150_000_000)
        XCTAssertNil(coordinator.toastMessage)
        coordinator.endIdCardModalIfNeeded()
    }

    func testStudentIdQrURLDetection() {
        XCTAssertTrue(
            IdCardQrWebProbe.isStudentIdQrURL(
                URL(string: "https://klas.kw.ac.kr/path/myidv2_main.php?menu=qid")!
            )
        )
        XCTAssertFalse(
            IdCardQrWebProbe.isStudentIdQrURL(
                URL(string: "https://klas.kw.ac.kr/mst/sys/optrn/MyNumberQrStdPage.do")!
            )
        )
    }

    func testCloseBottomSheetScriptName() {
        XCTAssertTrue(
            KlasWebAutomationScripts.shared.closeBottomSheet().reveal().contains("window.closeWebViewBottomSheet")
        )
    }

    @MainActor
    func testIdCardModalDisablesBackForwardGesturesAndRestoresOnDismiss() {
        let suite = "com.icecream.kwklasplus.test.home.modal.gestures.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        defer { defaults.removePersistentDomain(forName: suite) }

        let runtime = IosAuthRuntime.companion.create(defaults: defaults)
        let coordinator = HomeCoordinator(authRuntime: runtime, onLogout: {})

        coordinator.handleBootstrap(Self.readyHomeResult())

        guard let homeHolder = coordinator.homeHolder else {
            XCTFail("homeHolder must be attached")
            return
        }

        XCTAssertTrue(homeHolder.webView.allowsBackForwardNavigationGestures)

        coordinator.requestIdCardQRValue()
        XCTAssertFalse(homeHolder.webView.allowsBackForwardNavigationGestures)

        coordinator.endIdCardModalIfNeeded()
        XCTAssertTrue(homeHolder.webView.allowsBackForwardNavigationGestures)
    }

    @MainActor
    func testNativeOverlaysAndSettingsRouteWithoutSession() {
        let suite = "com.icecream.kwklasplus.test.home.overlays.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        defer { defaults.removePersistentDomain(forName: suite) }

        let runtime = IosAuthRuntime.companion.create(defaults: defaults)
        let coordinator = HomeCoordinator(authRuntime: runtime, onLogout: {})

        coordinator.openLecture(subjectId: "TEST001", subjectName: "테스트강의")
        coordinator.openBoardList(
            path: "/std/lis/sport/spt/NoticeStdPage.do",
            title: "공지",
            subjectId: "TEST001",
            yearSemester: "2026,1"
        )
        coordinator.openTask(
            path: "/std/lis/evltn/TaskStdPage.do",
            subjectId: "TEST001",
            yearSemester: "2026,1"
        )
        XCTAssertEqual(coordinator.path.count, 0)

        coordinator.openSettings()
        XCTAssertEqual(coordinator.path.count, 1)

        coordinator.presentYearHakgiPicker(isUpdate: true)
        coordinator.showOptionsMenu = true
        coordinator.openDateTimePicker(currentDateTime: nil, isStart: true)
        XCTAssertTrue(coordinator.showYearHakgiPicker)
        XCTAssertTrue(coordinator.yearHakgiPickerIsUpdate)
        XCTAssertTrue(coordinator.showOptionsMenu)
        XCTAssertTrue(coordinator.showDatePicker)
        coordinator.dispose()
    }

    @MainActor
    func testProductMenuLinkUsesConfiguredWebViewOrigin() {
        let coordinator = makeHomeCoordinator()
        defer { coordinator.dispose() }

        let origin = "http://127.0.0.1:3210"
        let route = "/grade?tab=%ED%95%99%EA%B8%B0#summary"
        let product = "https://klasplus.yuntae.in" + route
        #if DEBUG
        XCTAssertEqual(HomeCoordinator.productWebURL(product, configuredBase: origin), origin + route)
        #else
        XCTAssertEqual(HomeCoordinator.productWebURL(product, configuredBase: origin), product)
        #endif
        XCTAssertEqual(HomeCoordinator.productWebURL(product, configuredBase: "https://klasplus.yuntae.in"), product)

        let external = "https://klas.kw.ac.kr/std/cps/inqire/AtnlcScreStdPage.do"
        XCTAssertEqual(HomeCoordinator.productWebURL(external, configuredBase: origin), external)
        coordinator.openWeb(url: product)
        XCTAssertEqual(coordinator.path.count, 1)
    }

    @MainActor
    func testUniversityNoticeOpenPagePushesInAppLink() {
        let coordinator = makeHomeCoordinator()
        defer { coordinator.dispose() }
        let notice = "https://www.kw.ac.kr/ko/life/notice.jsp?mode=view"

        coordinator.openWeb(url: notice)
        XCTAssertEqual(coordinator.path.count, 1)

        coordinator.openWeb(url: "javascript:alert(1)")
        XCTAssertEqual(coordinator.path.count, 1)
    }

    @MainActor
    private func makeHomeCoordinator() -> HomeCoordinator {
        let suite = "com.icecream.kwklasplus.test.home.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return HomeCoordinator(
            authRuntime: IosAuthRuntime.companion.create(defaults: defaults),
            onLogout: {}
        )
    }

    private static func readyHomeResult() -> HomeBootstrapResultReady {
        HomeBootstrapResultReady(
            sessionToken: SecretValue.companion.of(value: "session"),
            yearHakgi: "2026,1",
            yearHakgiListJoined: "2026,1",
            timetableJson: "{}",
            deadlineJson: "[]",
            promptYearHakgiChange: false
        )
    }

    private func loadHTML(
        _ webView: WKWebView,
        _ html: String,
        baseURL: URL,
        timeout: TimeInterval = 15
    ) throws {
        let expectation = XCTestExpectation(description: "load")
        let waiter = FinishWaiter(expectation: expectation)
        let originalDelegate = webView.navigationDelegate
        webView.navigationDelegate = waiter
        defer {
            webView.navigationDelegate = originalDelegate
        }
        webView.loadHTMLString(html, baseURL: baseURL)
        let result = withExtendedLifetime(waiter) {
            XCTWaiter.wait(for: [expectation], timeout: timeout)
        }
        guard result == .completed else {
            throw NSError(
                domain: "IosHomeHostTests",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "HTML load timed out after \(timeout)s"]
            )
        }
    }
}

private final class FinishWaiter: NSObject, WKNavigationDelegate {
    private let expectation: XCTestExpectation
    init(expectation: XCTestExpectation) { self.expectation = expectation }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { expectation.fulfill() }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        expectation.fulfill()
    }
    func webView(
        _ webView: WKWebView,
        didFailProvisionalNavigation navigation: WKNavigation!,
        withError error: Error
    ) {
        expectation.fulfill()
    }
}

private final class RecordingHomeHost: HomeBridgeHost {
    func requestSearchData() {}
    func setSearchOverlayOpen(open: Bool) {}
    func openSearchBoard(kind: String, term: String, courseId: String, boardNo: String, masterNo: String) {}
    func changeTab(tab: String) {}
    func evaluate(url: String, yearHakgi: String, subj: String) {}
    func openPage(url: String) {}
    func openExternalPage(url: String) {}
    func completePageLoad() {}
    func openLibraryQR() {}
    func openLibraryQRSettingsModal() {}
    func openLectureActivity(subj: String, subjName: String) {}
    func qrCheckIn(subjId: String, subjName: String) {}
    func openDateTimePicker(currentDateTime: String?, isStart: Bool) {}
    func syncCalendar() {}
    func openWebViewBottomSheet() {}
    func closeWebViewBottomSheet() {}
    func openOptionsMenu() {}
    func openYearHakgiBottomSheet() {}
    func reload() {}
    func performHapticFeedback(type: String) {}
    func requestIdCardQRValue() {}
}
