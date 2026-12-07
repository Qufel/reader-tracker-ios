import SwiftUI
import WebKit

struct YouTubeTrailerPlayer: UIViewRepresentable {
    let video: TMDBVideo

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.allowsInlineMediaPlayback = true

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

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    private func load(_ video: TMDBVideo, in webView: WKWebView) {
        guard let url = video.youtubeEmbedURL,
              webView.url?.absoluteString != url.absoluteString
        else { return }
        webView.load(URLRequest(url: url))
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction,
            decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
        ) {
            guard navigationAction.request.url?.scheme == "https" else {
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
            guard navigationAction.request.url?.scheme == "https" else { return nil }
            webView.load(navigationAction.request)
            return nil
        }
    }
}
