import SwiftUI
import WebKit

struct YouTubeTrailerPlayer: UIViewRepresentable {
    private static let playerOrigin = "https://www.youtube-nocookie.com/"
    let video: TMDBVideo

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.allowsInlineMediaPlayback = true
        configuration.mediaTypesRequiringUserActionForPlayback = []

        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.backgroundColor = .black
        webView.isOpaque = false
        webView.scrollView.isScrollEnabled = false
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        load(video, in: webView)
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        load(video, in: webView)
    }

    static func dismantleUIView(_ webView: WKWebView, coordinator: Coordinator) {
        webView.stopLoading()
        webView.navigationDelegate = nil
        webView.uiDelegate = nil
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    private func load(_ video: TMDBVideo, in webView: WKWebView) {
        guard let url = video.youtubeEmbedURL,
              webView.url?.absoluteString != url.absoluteString
        else { return }
        var request = URLRequest(url: url)
        request.setValue(Self.playerOrigin, forHTTPHeaderField: "Referer")
        webView.load(request)
    }

    static func allowsMainFrameNavigation(to url: URL) -> Bool {
        url.scheme == "https"
            && url.host?.lowercased() == "www.youtube-nocookie.com"
            && url.path.hasPrefix("/embed/")
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction,
            decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
        ) {
            guard let url = navigationAction.request.url, url.scheme == "https" else {
                decisionHandler(.cancel)
                return
            }

            if navigationAction.targetFrame == nil {
                decisionHandler(.cancel)
                return
            }

            if navigationAction.targetFrame?.isMainFrame == true,
               !YouTubeTrailerPlayer.allowsMainFrameNavigation(to: url) {
                decisionHandler(.cancel)
                return
            }

            decisionHandler(.allow)
        }

        func webView(
            _ webView: WKWebView,
            createWebViewWith configuration: WKWebViewConfiguration,
            for navigationAction: WKNavigationAction,
            windowFeatures: WKWindowFeatures
        ) -> WKWebView? {
            return nil
        }
    }
}
