import Shared
import SwiftUI
import WebKit

extension View {
    func floatingWebBack(
        holder: WebViewHolder,
        enabled: Bool = true,
        onBack: @escaping () -> Void
    ) -> some View {
        modifier(FloatingWebBack(holder: holder, enabled: enabled, onBack: onBack))
    }
}

private struct FloatingWebBack: ViewModifier {
    @ObservedObject var holder: WebViewHolder
    let enabled: Bool
    let onBack: () -> Void

    @State private var documentURL: URL?
    @State private var layout: Layout?

    private var readyURL: URL? {
        guard enabled, !holder.isDisposed, holder.shareableFileURL == nil,
              case let .ready(loadedURL) = holder.navigationState.loadPhase,
              let loaded = URL(string: loadedURL),
              let documentURL, loaded.path == documentURL.path,
              Self.matchesProductOrigin(documentURL) else { return nil }
        return documentURL
    }

    func body(content: Content) -> some View {
        let activeLayout = layout.flatMap { $0.url == readyURL ? $0 : nil }

        content
            .overlay(alignment: .topLeading) {
                if let activeLayout {
                    backButton
                        .padding(.leading, 16)
                        .padding(.top, 4)
                        .frame(maxWidth: activeLayout.maxWidth, alignment: .leading)
                        .frame(maxWidth: .infinity, alignment: .center)
                }
            }
            .toolbar(activeLayout == nil ? .visible : .hidden, for: .navigationBar)
            .onReceive(holder.webView.publisher(for: \.url)) { documentURL = $0 }
            .task(id: readyURL) {
                guard let url = readyURL else {
                    layout = nil
                    return
                }
                let generation = holder.navigationGeneration
                let view = holder.webView
                let result = try? await view.callAsyncJavaScript(
                    "return window.klasEnableFloatingBack?.(expectedURL) ?? null",
                    arguments: ["expectedURL": url.absoluteString],
                    in: nil,
                    contentWorld: .page
                )
                guard !Task.isCancelled, holder.navigationGeneration == generation,
                      view.url == url, !holder.isDisposed else { return }
                guard let width = result as? Double, width.isFinite, (320...2048).contains(width) else {
                    layout = nil
                    return
                }
                layout = Layout(url: url, maxWidth: CGFloat(width))
            }
    }

    private var backButton: some View {
        let button = Button(action: onBack) {
            Image(systemName: "chevron.left")
                .font(.system(size: 19, weight: .semibold))
                .foregroundStyle(KlasTheme.primary)
        }

        return Group {
            if #available(iOS 26.0, *) {
                button
                    .buttonStyle(.glass)
                    .buttonBorderShape(.circle)
            } else {
                button
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.capsule)
            }
        }
        .tint(KlasTheme.primary)
        .controlSize(.large)
        .hoverEffect(.highlight)
        .frame(width: 44, height: 44)
        .accessibilityLabel("뒤로")
        .accessibilityIdentifier("floating_web_back")
    }

    private static func matchesProductOrigin(_ url: URL) -> Bool {
        guard let product = URL(string: KlasUrls.shared.KLAS_PLUS_BASE) else { return false }
        return url.scheme == product.scheme && url.host == product.host && url.port == product.port
            && url.user == nil && url.password == nil
    }

    private struct Layout {
        let url: URL
        let maxWidth: CGFloat
    }
}

