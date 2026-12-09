import SwiftUI

struct PushedWebStack: View {
    @ObservedObject var holder: WebViewHolder
    var showsPageLoading: Bool = true
    var consumesNativeBack: Bool = false
    var onBack: () -> Void

    var body: some View {
        ZStack {
            WebViewContainer(webView: holder.webView)
                .webSurfaceLayout()
                .accessibilityHidden(
                    showsPageLoadingOverlay
                        || holder.isFailed
                        || holder.javaScriptAlertMessage != nil
                        || holder.downloadProgress != nil
                )
            if showsPageLoadingOverlay {
                KlasLoadingView(message: "불러오는 중")
            } else if case let .failed(_, category) = holder.navigationState.loadPhase {
                HomeFailureView(
                    message: HomeCoordinator.pageLoadFailureMessage(for: category),
                    onRetry: { holder.reload() }
                )
            }
        }
        .webSurfaceTopBackground(dimmedBy: holder)
        .navigationTitle("")
        .navigationBarBackButtonHidden(true)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button(action: onBack) {
                    Image(systemName: "chevron.left")
                }
            }
            if holder.shareableFileURL != nil {
                ToolbarItem(placement: .klasPinnedTrailing) {
                    Button(action: { holder.shareCurrentFile() }) {
                        Image(systemName: "square.and.arrow.up")
                    }
                    .accessibilityIdentifier("pdf_share_button")
                    .accessibilityLabel("공유")
                }
            }
        }
        .floatingWebBack(holder: holder, onBack: onBack)
        .webJavaScriptAlert(holder)
        .webDownloadOverlay(holder)
        .interactivePopGesture(
            consumesNativeBack: consumesNativeBack,
            onConsumeBack: onBack
        )
    }

    private var showsPageLoadingOverlay: Bool {
        showsPageLoading && holder.isLoading && holder.downloadProgress == nil
    }
}

extension WebViewHolder {
    var isLoading: Bool {
        if case .loading = navigationState.loadPhase { return true }
        return false
    }

    var isFailed: Bool {
        if case .failed = navigationState.loadPhase { return true }
        return false
    }
}
