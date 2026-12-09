import Combine
import Shared
import SwiftUI
import WebKit
import XCTest
@testable import kw_klas_plus

@MainActor
final class WebSheetDimmingTests: XCTestCase {
    func testNestedSheetsMatchOverlayOpacityAndNavigationClearsDimming() async throws {
        continueAfterFailure = false
        let host = LinkHostAdapter()
        let holder = WebViewHolder.withLegacyBridge(
            surface: .linkView,
            handler: IosLinkLegacyBridgeCommandHandler(host: host)
        )
        defer { holder.dispose() }

        let origin = try XCTUnwrap(URL(string: KlasUrls.shared.KLAS_PLUS_BASE))
        let ready = expectation(description: "웹 문서 로드")
        let navigation = holder.$navigationState.first { state in
            if case .ready = state.loadPhase { return true }
            return false
        }.sink { _ in ready.fulfill() }
        defer { navigation.cancel() }

        holder.loadHTML("""
            <style>.vaul-overlay { background-color: rgba(0, 0, 0, 0.4); }</style>
            <div id="first" class="vaul-overlay" data-vaul-overlay data-state="closed"></div>
            <div id="second" class="vaul-overlay" data-vaul-overlay data-state="closed"></div>
            """, baseURL: origin)
        await fulfillment(of: [ready], timeout: 10)

        try await changeOverlay(in: holder, script: "first.dataset.state = 'open'", expected: 0.4)
        try await changeOverlay(in: holder, script: "second.dataset.state = 'open'", expected: 0.64)
        try await changeOverlay(in: holder, script: "second.remove()", expected: 0.4)
        try await changeOverlay(in: holder, script: "first.dataset.state = 'closed'", expected: 0)
        try await changeOverlay(in: holder, script: "first.dataset.state = 'open'", expected: 0.4)

        holder.navigationDidStart(url: origin.absoluteString + "/grade")
        XCTAssertEqual(holder.webSheetDimOpacity, 0)
    }

    func testNativeDimStopsAtTheWebViewTop() async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let oldKeyWindow = scene.keyWindow
        let window = UIWindow(windowScene: scene)
        let holder = WebViewHolder()
        defer {
            window.isHidden = true
            oldKeyWindow?.makeKey()
            holder.dispose()
        }
        let root = UIHostingController(
            rootView: WebViewContainer(webView: holder.webView).webSurfaceTopBackground(dimmedBy: holder)
        )
        window.rootViewController = root
        window.makeKeyAndVisible()
        holder.setWebSheetDimOpacity(0.4)
        try await Task.sleep(for: .milliseconds(500))

        func findScrim(in view: UIView) -> WebSheetTopScrimView? {
            if let scrim = view as? WebSheetTopScrimView { return scrim }
            return view.subviews.lazy.compactMap { findScrim(in: $0) }.first
        }

        let scrim = try XCTUnwrap(findScrim(in: root.view))
        scrim.layoutIfNeeded()
        let fill = try XCTUnwrap(scrim.layer.sublayers?.first)
        XCTAssertGreaterThan(fill.frame.height, 0)
        XCTAssertEqual(fill.frame.maxY, holder.webView.convert(holder.webView.bounds, to: scrim).minY, accuracy: 0.5)
    }

    private func changeOverlay(in holder: WebViewHolder, script: String, expected: Double) async throws {
        let updated = expectation(description: "상단 dim \(expected)")
        let changes = holder.$webSheetDimOpacity.dropFirst().first {
            abs($0 - expected) < 0.001
        }.sink { _ in updated.fulfill() }
        defer { changes.cancel() }

        _ = try await holder.webView.evaluateJavaScript(script + "; void 0;")
        await fulfillment(of: [updated], timeout: 5)
    }
}
