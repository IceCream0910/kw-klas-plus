import Foundation
import Shared
import WebKit

final class WebSheetDimmingObserver: NSObject, WKScriptMessageHandler {
    private static let name = "klasWebSheetDimming"
    private static let contentWorld = WKContentWorld.world(name: name)
    weak var owner: WebViewHolder?
    private var revision = 0

    func install(on controller: WKUserContentController) {
        guard let data = try? JSONEncoder().encode(KlasUrls.shared.KLAS_PLUS_BASE) else { return }
        let origin = String(decoding: data, as: UTF8.self)
        controller.add(self, contentWorld: Self.contentWorld, name: Self.name)
        controller.addUserScript(WKUserScript(
            source: Self.source(productOrigin: origin),
            injectionTime: .atDocumentEnd,
            forMainFrameOnly: true,
            in: Self.contentWorld
        ))
    }

    func remove(from controller: WKUserContentController) {
        controller.removeScriptMessageHandler(forName: Self.name, contentWorld: Self.contentWorld)
    }

    @MainActor
    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.name == Self.name,
              message.frameInfo.isMainFrame,
              IosBridgeMessageAdapter.originString(from: message.frameInfo.securityOrigin) == KlasUrls.shared.KLAS_PLUS_BASE,
              let view = message.webView else { return }
        // 늦게 도착한 메시지로 이전 문서의 dim을 재적용하지 않도록 현재 문서에서 다시 읽는다.
        refresh(from: view)
    }

    @MainActor
    func refresh(from view: WKWebView) {
        guard let owner, !owner.isDisposed,
              case .ready = owner.navigationState.loadPhase,
              let url = view.url,
              let origin = URL(string: KlasUrls.shared.KLAS_PLUS_BASE),
              url.scheme == origin.scheme, url.host == origin.host, url.port == origin.port
        else { return }

        revision += 1
        let request = revision
        let generation = owner.navigationGeneration
        view.evaluateJavaScript("globalThis.klasWebSheetOpacity?.() ?? 0", in: nil, in: Self.contentWorld) { [weak self, weak view] result in
            guard let self, let owner = self.owner, !owner.isDisposed,
                  owner.navigationGeneration == generation, self.revision == request, view?.url == url,
                  case .ready = owner.navigationState.loadPhase,
                  case let .success(value) = result,
                  let opacity = value as? Double, (0...1).contains(opacity)
            else { return }
            owner.setWebSheetDimOpacity(opacity)
        }
    }

    private static func source(productOrigin: String) -> String {
        #"""
        (() => {
          if (window.top !== window || location.origin !== \#(productOrigin) || !document.body) return;

          const selector = '.vaul-overlay[data-vaul-overlay]';
          function opacity() {
            let remaining = 1;
            for (const overlay of document.querySelectorAll(selector)) {
              if (overlay.dataset.state !== 'open' ||
                  (overlay.dataset.vaulSnapPoints === 'true' && overlay.dataset.vaulSnapPointsOverlay !== 'true')) continue;
              const tint = getComputedStyle(overlay).backgroundColor;
              const alpha = tint.match(/^rgba\(\s*0\s*,\s*0\s*,\s*0\s*,\s*([\d.]+)\s*\)$/);
              remaining *= 1 - Number(alpha?.[1] ?? 0);
            }
            return 1 - remaining;
          }

          globalThis.klasWebSheetOpacity = opacity;
          let previous = 0;
          function publish() {
            const current = opacity();
            if (current === previous) return;
            previous = current;
            window.webkit.messageHandlers.klasWebSheetDimming.postMessage(null);
          }

          function containsOverlay(node) {
            return node instanceof Element && (node.matches(selector) || node.querySelector(selector));
          }

          new MutationObserver(records => {
            if (records.some(record => record.type === 'attributes'
              ? record.target.matches(selector)
              : Array.from(record.addedNodes).some(containsOverlay) ||
                Array.from(record.removedNodes).some(containsOverlay))) publish();
          }).observe(document.body, {
            childList: true,
            subtree: true,
            attributes: true,
            attributeFilter: ['data-state', 'data-vaul-snap-points', 'data-vaul-snap-points-overlay']
          });

          publish();
        })();
        """#
    }
}
