import SwiftUI
import WebKit

struct WebSurfaceLayoutPolicy: Equatable {
    var extendsUnderHomeIndicator: Bool

    static let product = WebSurfaceLayoutPolicy(extendsUnderHomeIndicator: true)
    static let embedded = WebSurfaceLayoutPolicy(extendsUnderHomeIndicator: false)
}

enum WebSurfaceViewportScript {
    static let source = """
    (function() {
      if (window.__klasPlusViewportPolicyInstalled) { return; }
      window.__klasPlusViewportPolicyInstalled = true;
      function publishViewport() {
        if (window.__klasPlusViewportPublishing) { return; }
        window.__klasPlusViewportPublishing = true;
        try {
          var viewport = window.visualViewport;
          var height = viewport ? viewport.height : window.innerHeight;
          var offsetTop = viewport ? viewport.offsetTop : 0;
          document.documentElement.style.setProperty('--klas-visual-viewport-height', height + 'px');
          document.documentElement.style.setProperty('--klas-visual-viewport-offset-top', offsetTop + 'px');
          window.dispatchEvent(new Event('resize'));
        } finally {
          window.__klasPlusViewportPublishing = false;
        }
      }
      if (window.visualViewport) {
        window.visualViewport.addEventListener('resize', publishViewport);
        window.visualViewport.addEventListener('scroll', publishViewport);
      }
      window.addEventListener('resize', publishViewport);
      publishViewport();
    })();
    """
}

enum WebSurfaceZoomPolicy {
    static let source = #"""
    (function() {
      if (document.contentType === 'application/pdf') { return; }
      function lockScale() {
        var metas = document.querySelectorAll('meta[name="viewport"]');
        if (!metas.length) {
          var created = document.createElement('meta');
          created.name = 'viewport';
          document.head.appendChild(created);
          metas = [created];
        }
        metas.forEach(function(meta) {
          var kept = (meta.getAttribute('content') || '').split(',').map(function(part) {
            return part.trim();
          }).filter(function(part) {
            return part && !/^(initial-scale|minimum-scale|maximum-scale|user-scalable)\s*=/i.test(part);
          });
          if (!kept.some(function(part) { return /^width\s*=/i.test(part); })) {
            kept.unshift('width=device-width');
          }
          kept.push('initial-scale=1', 'minimum-scale=1', 'maximum-scale=1', 'user-scalable=no');
          var content = kept.join(', ');
          if (meta.getAttribute('content') !== content) {
            meta.setAttribute('content', content);
          }
        });
      }
      lockScale();
      new MutationObserver(lockScale).observe(document.head, {
        childList: true,
        subtree: true,
        attributes: true,
        attributeFilter: ['content']
      });
    })();
    """#

    static func install(on configuration: WKWebViewConfiguration) {
        configuration.ignoresViewportScaleLimits = false
        configuration.userContentController.addUserScript(
            WKUserScript(source: source, injectionTime: .atDocumentEnd, forMainFrameOnly: true)
        )
    }

    static func configure(_ webView: WKWebView) {
        webView.scrollView.pinchGestureRecognizer?.isEnabled = false
    }
}

// 이미 생성된 WKWebView를 SwiftUI에 표시
struct WebViewContainer: UIViewRepresentable {
    let webView: WKWebView
    let accessibilityIdentifier: String?

    init(webView: WKWebView, accessibilityIdentifier: String? = nil) {
        self.webView = webView
        self.accessibilityIdentifier = accessibilityIdentifier
    }

    func makeUIView(context: Context) -> WKWebView {
        if let accessibilityIdentifier {
            webView.accessibilityIdentifier = accessibilityIdentifier
        }
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {
        // SwiftUI 재렌더링에서 WKWebView를 재생성 하지 않음
    }
}

extension View {
    func webSurfaceLayout(_ policy: WebSurfaceLayoutPolicy = .product) -> some View {
        Group {
            if policy.extendsUnderHomeIndicator {
                self.ignoresSafeArea(.container, edges: .bottom)
            } else {
                self
            }
        }
    }

    func webSurfaceTopBackground(dimmedBy holder: WebViewHolder? = nil) -> some View {
        self.background(KlasTheme.background.ignoresSafeArea(.container, edges: .top))
            .overlay {
                if let holder {
                    WebSheetTopDimming(holder: holder)
                }
            }
    }
}
