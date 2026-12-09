import Foundation
import Shared
import UIKit
import WebKit

// WKWebView 생성·보존·해제와 navigation/cookie store 연결
final class WebViewHolder: NSObject, ObservableObject {
    let creationID = UUID()

    @Published private(set) var isDisposed = false
    @Published private(set) var navigationState = WebNavigationState() {
        didSet { onNavigationStateChange?(navigationState) }
    }
    @Published private(set) var lastExternalURL: String?
    @Published var javaScriptAlertMessage: String?
    @Published var javaScriptConfirmMessage: String?
    @Published private(set) var downloadProgress: DownloadProgressState?
    @Published private(set) var downloadErrorMessage: String?
    @Published private(set) var shareableFileURL: URL?
    @Published private(set) var webSheetDimOpacity = 0.0

    private var _webView: WKWebView?
    private(set) var navigationGeneration = 0
    private var bridgeAdapter: IosBridgeMessageAdapter?
    private let webSheetDimmingObserver = WebSheetDimmingObserver()
    private var javaScriptAlertCompletion: (() -> Void)?
    private var javaScriptConfirmCompletion: ((Bool) -> Void)?
    private lazy var navigationRelay = NavigationRelay(owner: self)
    private lazy var uiRelay = UIRelay(owner: self)
    private let trustedOrigins = TrustedOriginPolicy(trustedOrigins: TrustedOriginPolicy.companion.DEFAULT_TRUSTED_ORIGINS)
    private let klasContentOrigins = KlasContentOriginPolicy()
    private let fileTransferPolicy = FileTransferPolicy.companion.create()
    private let navigator: IosExternalNavigator
    private let filePicker: IosFilePicker
    private let fileTransfer: IosFileTransfer
    private let allowsInAppWeb: Bool
    private let allowsVideoContentHosts: Bool
    private var activeDownloadTask: Task<Void, Never>?
    private var loadingLocalPdf = false
    private var webContentTerminationRetryUsed = false
    private var pendingDocumentStartScripts: [WKUserScript] = []
    var onNavigationStateChange: ((WebNavigationState) -> Void)?

    static var websiteDataStore: WKWebsiteDataStore { .default() }
    private static var demoRules: WKContentRuleList?

    static func prepareDemoNetworkRules(completion: @escaping (Bool) -> Void) {
        if demoRules != nil { completion(true); return }
        let rules = #"[{"trigger":{"url-filter":"^https?://([^/]+\\.)?kw\\.ac\\.kr[/:]"},"action":{"type":"block"}}]"#
        WKContentRuleListStore.default().compileContentRuleList(forIdentifier: "klasplus-demo-network", encodedContentRuleList: rules) { list, _ in
            DispatchQueue.main.async {
                demoRules = list
                completion(list != nil)
            }
        }
    }

    /// 웹 `bottomNav.js`가 `iOSApp_v숫자`로 앱 WebView를 구분한다. Android `AndroidApp_v`와 별개 토큰이다.
    static var iosAppUserAgentToken: String {
        let build = Bundle.main.object(forInfoDictionaryKey: kCFBundleVersionKey as String) as? String ?? "1"
        let digits = build.split(whereSeparator: { !$0.isNumber }).first.flatMap { Int($0) } ?? 1
        return "iOSApp_v\(max(digits, 1))"
    }

    init(
        navigator: IosExternalNavigator = IosExternalNavigator.companion.system(),
        filePicker: IosFilePicker = IosFilePicker(),
        fileTransfer: IosFileTransfer = IosFileTransfer(),
        allowsInAppWeb: Bool = false,
        allowsVideoContentHosts: Bool = false
    ) {
        self.navigator = navigator
        self.filePicker = filePicker
        self.fileTransfer = fileTransfer
        self.allowsInAppWeb = allowsInAppWeb
        self.allowsVideoContentHosts = allowsVideoContentHosts
        super.init()
        webSheetDimmingObserver.owner = self
        fileTransfer.onProgress = { [weak self] fileName, fraction in
            self?.downloadProgress = DownloadProgressState(fileName: fileName, fraction: fraction)
        }
        fileTransfer.onCompletedFile = { [weak self] url in
            self?.handleCompletedFile(url)
        }
    }

    var webView: WKWebView {
        if let existing = _webView {
            return existing
        }
        precondition(!isDisposed, "disposed WebViewHolder는 WKWebView를 다시 생성하지 않는다")
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = DemoSession.shared.active ? .nonPersistent() : Self.websiteDataStore
        if DemoSession.shared.active {
            if let rules = Self.demoRules { configuration.userContentController.add(rules) }
            configuration.userContentController.addUserScript(WKUserScript(
                source: DemoWebScripts.shared.install().reveal(), injectionTime: .atDocumentStart, forMainFrameOnly: true
            ))
        }
        configuration.applicationNameForUserAgent = Self.iosAppUserAgentToken
        if allowsVideoContentHosts {
            configuration.allowsInlineMediaPlayback = true
            configuration.mediaTypesRequiringUserActionForPlayback = []
            configuration.allowsPictureInPictureMediaPlayback = true
            configuration.preferences.javaScriptCanOpenWindowsAutomatically = true
        }
        for script in pendingDocumentStartScripts {
            configuration.userContentController.addUserScript(script)
        }
        configuration.userContentController.addUserScript(
            WKUserScript(
                source: WebSurfaceViewportScript.source,
                injectionTime: .atDocumentEnd,
                forMainFrameOnly: true
            )
        )
        WebSurfaceZoomPolicy.install(on: configuration)
        bridgeAdapter?.install(into: configuration)
        if bridgeAdapter != nil {
            webSheetDimmingObserver.install(on: configuration.userContentController)
        }
        let created = WKWebView(frame: .zero, configuration: configuration)
        created.isOpaque = false
        created.backgroundColor = .clear
        created.scrollView.backgroundColor = .clear
        created.underPageBackgroundColor = UIColor(KlasTheme.background)
        created.navigationDelegate = navigationRelay
        created.uiDelegate = uiRelay
        created.allowsBackForwardNavigationGestures = true
        Self.configureWebScrollView(created.scrollView)
        WebSurfaceZoomPolicy.configure(created)
        _webView = created
        return created
    }

    /// SwiftUI가 safe area를 이미 적용한다. WKWebView가 inset을 또 넣으면
    /// 캘린더처럼 `dvh`/`position:fixed` 페이지에서 스크롤 시 visual viewport가 줄어 bottomNav가 올라간다.
    static func configureWebScrollView(_ scrollView: UIScrollView) {
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.automaticallyAdjustsScrollIndicatorInsets = false
        scrollView.contentInset = .zero
        scrollView.scrollIndicatorInsets = .zero
        scrollView.keyboardDismissMode = .interactive
    }

    /// WKWebView 생성 전에만 호출. 매 문서 로드 시작 시 localStorage 등을 심는다.
    func addDocumentStartScript(_ script: WebScript, forMainFrameOnly: Bool = true) {
        addDocumentStartScriptSource(script.reveal(), forMainFrameOnly: forMainFrameOnly)
    }

    func addDocumentStartScriptSource(_ source: String, forMainFrameOnly: Bool = true) {
        precondition(_webView == nil, "document-start script는 WKWebView 생성 전에 설치해야 한다")
        pendingDocumentStartScripts.append(
            WKUserScript(
                source: source,
                injectionTime: .atDocumentStart,
                forMainFrameOnly: forMainFrameOnly
            )
        )
    }

    /// WKWebView 생성 전에만 호출
    func installBridge(
        surface: BridgeSurface,
        handler: BridgeCommandHandler,
        synchronousHandler: SynchronousBridgeCommandHandler? = nil,
        bridgeTimeoutMillis: Int32 = KlasNativeBridgeScripts.shared.DEFAULT_BRIDGE_TIMEOUT_MILLIS
    ) {
        precondition(_webView == nil, "bridge는 WKWebView 생성 전에 설치해야 한다")
        bridgeAdapter?.dispose()
        bridgeAdapter = IosBridgeMessageAdapter(
            surface: surface,
            handler: handler,
            synchronousHandler: synchronousHandler,
            bridgeTimeoutMillis: bridgeTimeoutMillis
        )
    }

    static func withLegacyBridge(
        surface: BridgeSurface,
        handler: BridgeCommandHandler,
        synchronousHandler: SynchronousBridgeCommandHandler? = nil
    ) -> WebViewHolder {
        let holder = WebViewHolder(
            allowsInAppWeb: surface == .linkView,
            allowsVideoContentHosts: surface == .video
        )
        holder.installBridge(
            surface: surface,
            handler: handler,
            synchronousHandler: synchronousHandler
        )
        return holder
    }

    func evaluate(_ script: WebScript, completion: ((Any?) -> Void)? = nil) {
        guard !isDisposed else {
            completion?(nil)
            return
        }
        if script.hasNativeApiAlternative() {
            let view = webView
            let documentURL = view.url
            let generation = navigationGeneration
            view.evaluateJavaScript("window.__klasNativeApi === true") { [weak self, weak view] enabled, _ in
                guard self?.isDisposed == false, self?.navigationGeneration == generation, let view, view.url == documentURL else { completion?(nil); return }
                view.evaluateJavaScript(script.revealForNativeApi(enabled: enabled as? Bool == true)) { result, _ in completion?(result) }
            }
        } else {
            webView.evaluateJavaScript(script.reveal()) { result, _ in completion?(result) }
        }
    }

    func evaluateRaw(_ source: String, completion: ((Any?) -> Void)? = nil) {
        guard !isDisposed else {
            completion?(nil)
            return
        }
        webView.evaluateJavaScript(source) { result, _ in
            completion?(result)
        }
    }

    var autoDismissJavaScriptAlerts: Bool = false
    var autoDismissJavaScriptConfirms: Bool = false
    var suppressJavaScriptAlertContaining: String?
    var onSuppressedJavaScriptAlert: (() -> Void)?
    var onJavaScriptAlertReceived: ((String) -> Void)?
    var onWebContentProcessDidTerminate: (() -> Void)?
    var onWindowCloseRequested: (() -> Void)?

    func confirmJavaScriptAlert() {
        let completion = javaScriptAlertCompletion
        javaScriptAlertCompletion = nil
        javaScriptAlertMessage = nil
        completion?()
    }

    func presentJavaScriptAlert(message: String, completion: @escaping () -> Void) {
        if DemoSession.shared.active && message == "데모 모드에서는 학교 페이지를 사용할 수 없어요." {
            completion()
            Task { @MainActor in ToastBanner.show(message) }
            return
        }
        onJavaScriptAlertReceived?(message)
        if autoDismissJavaScriptAlerts {
            completion()
            return
        }
        if let marker = suppressJavaScriptAlertContaining, message.contains(marker) {
            completion()
            onSuppressedJavaScriptAlert?()
            return
        }
        javaScriptAlertCompletion?()
        javaScriptAlertCompletion = completion
        javaScriptAlertMessage = message
    }

    func presentJavaScriptConfirm(message: String, completion: @escaping (Bool) -> Void) {
        if autoDismissJavaScriptConfirms {
            completion(true)
            return
        }
        javaScriptConfirmCompletion?(false)
        javaScriptConfirmCompletion = completion
        javaScriptConfirmMessage = message
    }

    func answerJavaScriptConfirm(_ confirmed: Bool) {
        let completion = javaScriptConfirmCompletion
        javaScriptConfirmCompletion = nil
        javaScriptConfirmMessage = nil
        completion?(confirmed)
    }

    func load(_ urlString: String) {
        guard !isDisposed else { return }
        guard let url = URL(string: urlString) else {
            navigationState = WebNavigationState(
                loadPhase: .failed(url: urlString, category: .unknown),
                canGoBack: _webView?.canGoBack ?? false,
                canGoForward: _webView?.canGoForward ?? false
            )
            return
        }
        loadRequest(URLRequest(url: url))
    }

    func loadRequest(_ request: URLRequest) {
        guard !isDisposed else { return }
        webContentTerminationRetryUsed = false
        webView.load(request)
    }

    func loadHTML(_ html: String, baseURL: URL) {
        guard !isDisposed else { return }
        webView.loadHTMLString(html, baseURL: baseURL)
    }

    func reload() {
        guard !isDisposed, _webView != nil else { return }
        webContentTerminationRetryUsed = false
        webView.reload()
    }

    func stopLoading() {
        guard !isDisposed, let view = _webView else { return }
        view.stopLoading()
    }

    @discardableResult
    func goBack() -> Bool {
        guard !isDisposed, let view = _webView, view.canGoBack else { return false }
        view.goBack()
        publishNavigationFlags(from: view)
        return true
    }

    @discardableResult
    func goForward() -> Bool {
        guard !isDisposed, let view = _webView, view.canGoForward else { return false }
        view.goForward()
        publishNavigationFlags(from: view)
        return true
    }

    func shareCurrentFile() {
        guard let shareableFileURL else { return }
        presentShareSheet(url: shareableFileURL, deleteWhenDone: false)
    }

    func cancelDownload() {
        fileTransfer.cancel()
        clearDownload()
    }

    func clearDownloadError() {
        downloadErrorMessage = nil
    }

    func setWebSheetDimOpacity(_ opacity: Double) {
        guard webSheetDimOpacity != opacity else { return }
        webSheetDimOpacity = opacity
    }

    func dispose() {
        guard !isDisposed else { return }
        isDisposed = true
        setWebSheetDimOpacity(0)
        activeDownloadTask?.cancel()
        activeDownloadTask = nil
        onSuppressedJavaScriptAlert = nil
        onJavaScriptAlertReceived = nil
        onWebContentProcessDidTerminate = nil
        onNavigationStateChange = nil
        bridgeAdapter?.dispose()
        bridgeAdapter = nil
        cancelDownload()
        clearInlinePdf()
        javaScriptAlertCompletion?()
        javaScriptAlertCompletion = nil
        javaScriptAlertMessage = nil
        javaScriptConfirmCompletion?(false)
        javaScriptConfirmCompletion = nil
        javaScriptConfirmMessage = nil
        guard let view = _webView else {
            navigationState = WebNavigationState(loadPhase: .disposed)
            return
        }
        webSheetDimmingObserver.remove(from: view.configuration.userContentController)
        view.stopLoading()
        view.navigationDelegate = nil
        view.uiDelegate = nil
        view.removeFromSuperview()
        _webView = nil
        navigationState = WebNavigationState(loadPhase: .disposed)
    }

    func handleDecidePolicy(urlString: String, isMainFrame: Bool) -> Bool {
        guard !isDisposed else { return false }
        if DemoSession.shared.active && DemoWebScripts.shared.isSchoolUrl(url: urlString) {
            if isMainFrame { javaScriptAlertMessage = "데모 모드에서는 학교 페이지를 사용할 수 없어요." }
            return false
        }
        guard isMainFrame else { return true }
        if let url = URL(string: urlString), IosDownloadFileStore.isStoredFile(url) {
            return true
        }

        if trustedOrigins.isTrustedUrl(url: urlString) {
            return true
        }
        if isAllowedInAppWeb(urlString) {
            return true
        }
        if isAllowedVideoContent(urlString) {
            return true
        }

        openExternal(urlString)
        return false
    }

    func handleCreateWindow(urlString: String?) {
        guard let urlString, !urlString.isEmpty, let url = URL(string: urlString) else { return }
        handleCreateWindow(request: URLRequest(url: url))
    }

    func handleCreateWindow(request: URLRequest) {
        guard !isDisposed else { return }
        let urlString = request.url?.absoluteString ?? ""
        guard !urlString.isEmpty, urlString != "about:blank" else { return }
        if trustedOrigins.isTrustedUrl(url: urlString) || isAllowedInAppWeb(urlString) || isAllowedVideoContent(urlString) {
            loadRequest(request)
        } else {
            openExternal(urlString)
        }
    }

    func navigationDidStart(url: String?) {
        navigationGeneration += 1
        setWebSheetDimOpacity(0)
        bridgeAdapter?.resetForNavigation()
        guard !isDisposed, let view = _webView else { return }
        if loadingLocalPdf {
            loadingLocalPdf = false
        } else {
            clearInlinePdf()
        }
        let phase: WebLoadPhase = url.map { .loading(url: $0) } ?? .loading(url: view.url?.absoluteString ?? "")
        navigationState = WebNavigationState(
            loadPhase: phase,
            canGoBack: view.canGoBack,
            canGoForward: view.canGoForward
        )
    }

    @MainActor
    fileprivate func navigationDidFinish(url: String?) {
        guard !isDisposed, let view = _webView else { return }
        webContentTerminationRetryUsed = false
        let finished = url ?? view.url?.absoluteString ?? ""
        navigationState = WebNavigationState(
            loadPhase: .ready(url: finished),
            canGoBack: view.canGoBack,
            canGoForward: view.canGoForward
        )
        webSheetDimmingObserver.refresh(from: view)
        if let script = pageReadyScript(for: finished) {
            evaluate(script)
        }
    }

    func pageReadyScript(for url: String) -> WebScript? {
        guard allowsInAppWeb, url.contains("notice.jsp") else { return nil }
        return KlasWebAutomationScripts.shared.makeNoticeScrollable()
    }

    func handleNavigationResponse(
        _ response: URLResponse,
        isMainFrame: Bool,
        canShowMIMEType: Bool
    ) -> WKNavigationResponsePolicy {
        guard !isDisposed else { return .cancel }
        if isMainFrame,
           let httpResponse = response as? HTTPURLResponse,
           (400...599).contains(httpResponse.statusCode) {
            guard let view = _webView else { return .cancel }
            navigationState = WebNavigationState(
                loadPhase: .failed(url: response.url?.absoluteString, category: .http),
                canGoBack: view.canGoBack,
                canGoForward: view.canGoForward
            )
            return .cancel
        }

        if let url = response.url, IosDownloadFileStore.isStoredFile(url) {
            return .allow
        }

        // PDF는 공유 시트로 보내지 않는다. attachment/octet-stream은 받아서 웹뷰에 연다.
        if looksLikePdf(response) {
            let request = makeDownloadRequest(response)
            let accepted = fileTransferPolicy.validate(request: request) is FileTransferValidationAccepted
            if canShowInWebView(response, canShowMIMEType: canShowMIMEType), accepted {
                return .allow
            }
            if accepted {
                startDownload(request)
            }
            restoreCommittedNavigationIfLoading()
            return .cancel
        }

        if isDownloadCandidate(response, canShowMIMEType: canShowMIMEType) {
            if isAcceptedDownload(response) {
                startDownload(makeDownloadRequest(response))
            }
            restoreCommittedNavigationIfLoading()
            return .cancel
        }
        clearInlinePdf()
        return .allow
    }

    private func looksLikePdf(_ response: URLResponse) -> Bool {
        if DownloadMetadata.shared.looksLikePdf(
            mimeType: response.mimeType,
            contentDisposition: (response as? HTTPURLResponse)?.value(forHTTPHeaderField: "Content-Disposition"),
            url: response.url?.absoluteString
        ) {
            return true
        }
        return (response.suggestedFilename ?? "").lowercased().hasSuffix(".pdf")
    }

    private func canShowInWebView(_ response: URLResponse, canShowMIMEType: Bool) -> Bool {
        guard canShowMIMEType else { return false }
        let disposition = (response as? HTTPURLResponse)?.value(forHTTPHeaderField: "Content-Disposition")?.lowercased() ?? ""
        if disposition.contains("attachment") { return false }
        let mime = response.mimeType?
            .split(separator: ";", maxSplits: 1, omittingEmptySubsequences: true)
            .first
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
        if mime == "application/octet-stream" { return false }
        return true
    }

    private func clearInlinePdf() {
        if let local = shareableFileURL {
            Self.removeDownloadDirectory(for: local)
        }
        shareableFileURL = nil
    }

    func isDownloadCandidate(_ response: URLResponse, canShowMIMEType: Bool) -> Bool {
        let disposition = (response as? HTTPURLResponse)?.value(forHTTPHeaderField: "Content-Disposition")
        return fileTransferPolicy.shouldTreatAsDownload(
            mimeType: response.mimeType,
            contentDisposition: disposition,
            canShowMimeType: canShowMIMEType,
            url: response.url?.absoluteString
        )
    }

    func isAcceptedDownload(_ response: URLResponse) -> Bool {
        fileTransferPolicy.validate(request: makeDownloadRequest(response)) is FileTransferValidationAccepted
    }

    private func makeDownloadRequest(_ response: URLResponse) -> FileTransferRequest {
        FileTransferRequest(
            url: response.url?.absoluteString ?? "",
            suggestedFileName: response.suggestedFilename,
            mimeType: response.mimeType,
            userAgent: _webView?.value(forKey: "userAgent") as? String,
            contentDisposition: (response as? HTTPURLResponse)?.value(forHTTPHeaderField: "Content-Disposition")
        )
    }

    func navigationDidFail(url: String?, error: Error) {
        guard !isDisposed, let view = _webView else { return }
        let nsError = error as NSError
        if nsError.domain == NSURLErrorDomain, nsError.code == NSURLErrorCancelled {
            restoreCommittedNavigationIfLoading()
            return
        }
        // 다운로드, 외부 이동으로 내비게이션을 끊으면 WebKit이 102를 남긴다.
        if nsError.code == 102,
           nsError.domain == "WebKitErrorDomain" || nsError.domain == WKError.errorDomain {
            restoreCommittedNavigationIfLoading()
            return
        }
        setWebSheetDimOpacity(0)
        let category: WebNavFailureCategory
        switch nsError.code {
        case NSURLErrorSecureConnectionFailed,
             NSURLErrorServerCertificateUntrusted,
             NSURLErrorServerCertificateHasBadDate,
             NSURLErrorServerCertificateHasUnknownRoot,
             NSURLErrorClientCertificateRejected,
             NSURLErrorClientCertificateRequired:
            category = .tls
        case NSURLErrorBadServerResponse:
            category = .http
        default:
            category = .network
        }
        navigationState = WebNavigationState(
            loadPhase: .failed(url: url ?? view.url?.absoluteString, category: category),
            canGoBack: view.canGoBack,
            canGoForward: view.canGoForward
        )
    }

    func handleWebContentProcessDidTerminate() {
        guard !isDisposed, let view = _webView else { return }
        navigationGeneration += 1
        setWebSheetDimOpacity(0)
        if webContentTerminationRetryUsed {
            navigationState = WebNavigationState(
                loadPhase: .failed(url: view.url?.absoluteString, category: .unknown),
                canGoBack: view.canGoBack,
                canGoForward: view.canGoForward
            )
            return
        }
        webContentTerminationRetryUsed = true
        onWebContentProcessDidTerminate?()
        view.reload()
    }

    private func startDownload(_ request: FileTransferRequest) {
        guard activeDownloadTask == nil else { return }
        activeDownloadTask = Task { @MainActor [weak self] in
            guard let self else { return }
            defer { self.activeDownloadTask = nil }
            let result = await self.fileTransfer.download(request: request)
            self.handleDownloadResult(result)
        }
    }

    private func restoreCommittedNavigationIfLoading() {
        guard !isDisposed, let view = _webView else { return }
        guard case .loading = navigationState.loadPhase else { return }
        let url = view.url?.absoluteString ?? ""
        navigationState = WebNavigationState(
            loadPhase: url.isEmpty ? .idle : .ready(url: url),
            canGoBack: view.canGoBack,
            canGoForward: view.canGoForward
        )
        Task { @MainActor [weak self, weak view] in
            guard let view else { return }
            self?.webSheetDimmingObserver.refresh(from: view)
        }
    }

    private func handleCompletedFile(_ url: URL) {
        if url.pathExtension.lowercased() == "pdf" {
            openLocalPdf(url)
            return
        }
        presentShareSheet(url: url, deleteWhenDone: true)
    }

    private func openLocalPdf(_ url: URL) {
        if let previous = shareableFileURL, previous != url {
            Self.removeDownloadDirectory(for: previous)
        }
        shareableFileURL = url
        loadingLocalPdf = true
        webView.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
    }

    private func handleDownloadResult(_ result: PlatformActionResult) {
        clearDownload()
        if result is PlatformActionResultFailed {
            downloadErrorMessage = "다운로드에 실패했습니다."
        }
    }

    fileprivate func handleOpenPanel(allowMultiple: Bool, completionHandler: @escaping ([URL]?) -> Void) {
        filePicker.pickForWeb(
            allowMultiple: allowMultiple,
            from: _webView?.klas_presentingViewController,
            completion: completionHandler
        )
    }

    private func openExternal(_ raw: String) {
        let result = navigator.openValidated(rawValue: raw)
        if result is PlatformActionResultSuccess {
            lastExternalURL = raw
        }
    }

    private func isAllowedInAppWeb(_ raw: String) -> Bool {
        guard allowsInAppWeb else { return false }
        return klasContentOrigins.isTrustedUrl(url: raw)
    }

    private func isAllowedVideoContent(_ raw: String) -> Bool {
        guard allowsVideoContentHosts else { return false }
        return klasContentOrigins.isTrustedVideoUrl(url: raw)
    }

    private func presentShareSheet(url: URL, deleteWhenDone: Bool) {
        guard FileManager.default.fileExists(atPath: url.path) else {
            if deleteWhenDone {
                Self.removeDownloadDirectory(for: url)
            }
            downloadErrorMessage = "다운로드에 실패했습니다."
            return
        }
        // 진행 overlay가 내려간 다음 런루프에서 올려야 iPhone에서 sheet가 가려지지 않는다.
        DispatchQueue.main.async { [weak self] in
            self?.presentActivityController(for: url, deleteWhenDone: deleteWhenDone)
        }
    }

    private func presentActivityController(for url: URL, deleteWhenDone: Bool) {
        let activity = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        if deleteWhenDone {
            activity.completionWithItemsHandler = { _, _, _, _ in
                Self.removeDownloadDirectory(for: url)
            }
        }
        if let popover = activity.popoverPresentationController, let webView = _webView {
            popover.sourceView = webView
            popover.sourceRect = CGRect(x: webView.bounds.midX, y: webView.bounds.midY, width: 1, height: 1)
        }
        var presenter = _webView?.klas_presentingViewController ?? UIView.klas_keyWindowRootViewController
        while let presented = presenter?.presentedViewController {
            presenter = presented
        }
        guard let presenter else {
            if deleteWhenDone {
                Self.removeDownloadDirectory(for: url)
            }
            downloadErrorMessage = "다운로드에 실패했습니다."
            return
        }
        presenter.present(activity, animated: true)
    }

    private static func removeDownloadDirectory(for fileURL: URL) {
        try? FileManager.default.removeItem(at: fileURL.deletingLastPathComponent())
    }

    private func publishNavigationFlags(from view: WKWebView) {
        var next = navigationState
        next.canGoBack = view.canGoBack
        next.canGoForward = view.canGoForward
        navigationState = next
    }

    private func clearDownload() {
        downloadProgress = nil
    }
}

private final class NavigationRelay: NSObject, WKNavigationDelegate {
    weak var owner: WebViewHolder?

    init(owner: WebViewHolder) {
        self.owner = owner
    }

    func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationAction: WKNavigationAction,
        preferences: WKWebpagePreferences,
        decisionHandler: @escaping (WKNavigationActionPolicy, WKWebpagePreferences) -> Void
    ) {
        let urlString = navigationAction.request.url?.absoluteString ?? ""
        let isMainFrame = navigationAction.targetFrame?.isMainFrame ?? true
        let allow = owner?.handleDecidePolicy(urlString: urlString, isMainFrame: isMainFrame) ?? false
        decisionHandler(allow ? .allow : .cancel, preferences)
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        owner?.navigationDidStart(url: webView.url?.absoluteString)
    }

    func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationResponse: WKNavigationResponse,
        decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void
    ) {
        let policy = owner?.handleNavigationResponse(
            navigationResponse.response,
            isMainFrame: navigationResponse.isForMainFrame,
            canShowMIMEType: navigationResponse.canShowMIMEType
        ) ?? .cancel
        decisionHandler(policy)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        owner?.navigationDidFinish(url: webView.url?.absoluteString)
    }

    func webView(
        _ webView: WKWebView,
        didFail navigation: WKNavigation!,
        withError error: Error
    ) {
        owner?.navigationDidFail(url: webView.url?.absoluteString, error: error)
    }

    func webView(
        _ webView: WKWebView,
        didFailProvisionalNavigation navigation: WKNavigation!,
        withError error: Error
    ) {
        owner?.navigationDidFail(url: webView.url?.absoluteString, error: error)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        owner?.handleWebContentProcessDidTerminate()
    }
}

private final class UIRelay: NSObject, WKUIDelegate {
    weak var owner: WebViewHolder?

    init(owner: WebViewHolder) {
        self.owner = owner
    }

    func webView(
        _ webView: WKWebView,
        createWebViewWith configuration: WKWebViewConfiguration,
        for navigationAction: WKNavigationAction,
        windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        owner?.handleCreateWindow(request: navigationAction.request)
        return nil
    }

    func webView(
        _ webView: WKWebView,
        runJavaScriptAlertPanelWithMessage message: String,
        initiatedByFrame frame: WKFrameInfo,
        completionHandler: @escaping () -> Void
    ) {
        owner?.presentJavaScriptAlert(message: message, completion: completionHandler)
    }

    func webView(
        _ webView: WKWebView,
        runJavaScriptConfirmPanelWithMessage message: String,
        initiatedByFrame frame: WKFrameInfo,
        completionHandler: @escaping (Bool) -> Void
    ) {
        owner?.presentJavaScriptConfirm(message: message, completion: completionHandler)
    }

    func webViewDidClose(_ webView: WKWebView) {
        owner?.onWindowCloseRequested?()
    }

    @available(iOS 18.4, *)
    func webView(
        _ webView: WKWebView,
        runOpenPanelWith parameters: WKOpenPanelParameters,
        initiatedByFrame frame: WKFrameInfo,
        completionHandler: @escaping ([URL]?) -> Void
    ) {
        owner?.handleOpenPanel(allowMultiple: parameters.allowsMultipleSelection, completionHandler: completionHandler)
    }
}
