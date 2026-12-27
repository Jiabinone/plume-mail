import AppKit
import SwiftUI
import WebKit

/// Sandboxed WKWebView for rendering sanitized email HTML with hardware-enforced remote content blocking.
struct EmailWebView: NSViewRepresentable {
    let html: String
    let allowRemote: Bool

    private static let blockRemoteRuleJSON = """
    [{
        "trigger": { "url-filter": "^https?://.*" },
        "action": { "type": "block" }
    }]
    """

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.defaultWebpagePreferences.allowsContentJavaScript = false
        config.websiteDataStore = .nonPersistent()

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = context.coordinator
        webView.setValue(false, forKey: "drawsBackground")
        applyContentRules(to: webView, allowRemote: allowRemote)
        loadWrappedHTML(into: webView)
        return webView
    }

    func updateNSView(_ webView: WKWebView, context: Context) {
        if context.coordinator.lastHTML != html || context.coordinator.lastAllowRemote != allowRemote {
            context.coordinator.lastHTML = html
            context.coordinator.lastAllowRemote = allowRemote
            applyContentRules(to: webView, allowRemote: allowRemote)
            loadWrappedHTML(into: webView)
        }
    }

    private func applyContentRules(to webView: WKWebView, allowRemote: Bool) {
        let controller = webView.configuration.userContentController
        controller.removeAllContentRuleLists()
        guard !allowRemote else { return }
        WKContentRuleListStore.default().compileContentRuleList(
            forIdentifier: "plume.block.remote",
            encodedContentRuleList: Self.blockRemoteRuleJSON
        ) { list, _ in
            if let list {
                controller.add(list)
            }
        }
    }

    private func loadWrappedHTML(into webView: WKWebView) {
        let wrapped = """
        <!doctype html>
        <html>
        <head>
        <meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <style>
          :root { color-scheme: light dark; }
          body {
            font-family: -apple-system, BlinkMacSystemFont, "SF Pro Text", "PingFang SC", sans-serif;
            font-size: 14px;
            line-height: 1.65;
            margin: 0;
            padding: 8px 4px 24px 4px;
            color: #1d1d1f;
            background: transparent;
            word-wrap: break-word;
          }
          @media (prefers-color-scheme: dark) {
            body { color: #f5f5f7; }
            a { color: #4da3ff; }
          }
          img { max-width: 100%; height: auto; border-radius: 6px; }
          img[data-plume-blocked-src] {
            display: inline-block;
            padding: 6px 10px;
            border: 1px dashed rgba(128,128,128,0.45);
            border-radius: 6px;
            font-size: 12px;
            color: gray;
          }
          blockquote {
            border-left: 3px solid rgba(128,128,128,0.35);
            margin: 12px 0;
            padding-left: 12px;
            opacity: 0.85;
          }
          pre, code {
            font-family: ui-monospace, "SF Mono", Menlo, monospace;
            font-size: 12.5px;
          }
        </style>
        </head>
        <body>\(html)</body>
        </html>
        """
        webView.loadHTMLString(wrapped, baseURL: nil)
    }

    final class Coordinator: NSObject, WKNavigationDelegate {
        var lastHTML: String = ""
        var lastAllowRemote: Bool = false

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction,
            decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void
        ) {
            if navigationAction.navigationType == .linkActivated,
               let url = navigationAction.request.url,
               let scheme = url.scheme?.lowercased(),
               ["http", "https", "mailto"].contains(scheme) {
                NSWorkspace.shared.open(url)
                decisionHandler(.cancel)
                return
            }
            decisionHandler(.allow)
        }
    }
}
