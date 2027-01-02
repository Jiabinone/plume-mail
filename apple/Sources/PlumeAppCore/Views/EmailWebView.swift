import AppKit
import PlumeModels
import PlumeReaderKit
import SwiftUI
import WebKit

/// Sandboxed WKWebView for rendering sanitized email HTML with hardware-enforced remote content blocking.
package struct EmailWebView: NSViewRepresentable {
    package let html: String
    package let allowRemote: Bool
    package var forceLightPaper: Bool = false
    package var zoomLevel: Double = 1.0
    package var maxContentWidth: CGFloat? = nil
    package var mismatchedLinks: [MismatchedLink] = []
    package var scrollToOutlineAnchor: (anchorId: String, nonce: Int)? = nil
    package var highlightPassageQuote: (quote: String, nonce: Int)? = nil
    package var onInterceptSuspiciousLink: ((SuspiciousLinkWarning) -> Void)? = nil
    package var onSelectionChange: ((ReaderTextSelection?) -> Void)? = nil
    package var glossaryHighlights: [InlineGlossaryDescriptor] = []
    package var focusGlossaryTarget: InlineGlossaryFocusTarget? = nil
    package var onSelectGlossaryHit: ((InlineGlossaryClickEvent) -> Void)? = nil

    package init(
        html: String,
        allowRemote: Bool,
        forceLightPaper: Bool = false,
        zoomLevel: Double = 1.0,
        maxContentWidth: CGFloat? = nil,
        mismatchedLinks: [MismatchedLink] = [],
        scrollToOutlineAnchor: (anchorId: String, nonce: Int)? = nil,
        highlightPassageQuote: (quote: String, nonce: Int)? = nil,
        onInterceptSuspiciousLink: ((SuspiciousLinkWarning) -> Void)? = nil,
        onSelectionChange: ((ReaderTextSelection?) -> Void)? = nil,
        glossaryHighlights: [InlineGlossaryDescriptor] = [],
        focusGlossaryTarget: InlineGlossaryFocusTarget? = nil,
        onSelectGlossaryHit: ((InlineGlossaryClickEvent) -> Void)? = nil
    ) {
        self.html = html
        self.allowRemote = allowRemote
        self.forceLightPaper = forceLightPaper
        self.zoomLevel = zoomLevel
        self.maxContentWidth = maxContentWidth
        self.mismatchedLinks = mismatchedLinks
        self.scrollToOutlineAnchor = scrollToOutlineAnchor
        self.highlightPassageQuote = highlightPassageQuote
        self.onInterceptSuspiciousLink = onInterceptSuspiciousLink
        self.onSelectionChange = onSelectionChange
        self.glossaryHighlights = glossaryHighlights
        self.focusGlossaryTarget = focusGlossaryTarget
        self.onSelectGlossaryHit = onSelectGlossaryHit
    }

    private static let selectionMessageHandlerName = "plumeSelection"

    /// Read-only selection observer injected strictly in `WKContentWorld.defaultClient`
    /// while email content JavaScript remains disabled (`allowsContentJavaScript = false`).
    private static let selectionBridgeScript = """
    (function() {
      if (window.__plumeSelectionBridgeInstalled) { return; }
      window.__plumeSelectionBridgeInstalled = true;
      var debounceTimer = null;
      var lastWasCleared = true;
      var lastSignature = "";

      function clamp01(v) {
        if (!isFinite(v)) { return 0.5; }
        return Math.max(0, Math.min(1, v));
      }

      function findBlockAncestor(node) {
        var cur = node && node.nodeType === 1 ? node : (node ? node.parentElement : null);
        var blocks = { P:1, DIV:1, LI:1, BLOCKQUOTE:1, TD:1, TH:1, SECTION:1, ARTICLE:1, H1:1, H2:1, H3:1, H4:1, PRE:1 };
        while (cur && cur !== document.body) {
          if (blocks[cur.tagName]) { return cur; }
          cur = cur.parentElement;
        }
        return document.body;
      }

      function extractContext(range, selectedText) {
        try {
          var block = findBlockAncestor(range.commonAncestorContainer);
          var raw = (block && (block.innerText || block.textContent)) ? (block.innerText || block.textContent) : "";
          var normalized = raw.replace(/\\s+/g, " ").trim();
          if (normalized.length <= 400) { return normalized; }
          var idx = normalized.indexOf(selectedText.slice(0, 48));
          if (idx < 0) { return normalized.slice(0, 400); }
          var start = Math.max(0, idx - 120);
          return normalized.slice(start, start + 400);
        } catch (e) {
          return "";
        }
      }

      function postCleared() {
        if (lastWasCleared) { return; }
        lastWasCleared = true;
        lastSignature = "";
        if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.plumeSelection) {
          window.webkit.messageHandlers.plumeSelection.postMessage({ cleared: true });
        }
      }

      function emitSelection() {
        var sel = window.getSelection();
        if (!sel || sel.isCollapsed || sel.rangeCount === 0) {
          postCleared();
          return;
        }
        var text = (sel.toString() || "").replace(/\\u00A0/g, " ").trim();
        if (text.length < 2 || text.length > 1600) {
          postCleared();
          return;
        }
        var range = sel.getRangeAt(0);
        var rect = range.getBoundingClientRect();
        if ((!rect || (rect.width === 0 && rect.height === 0)) && range.getClientRects) {
          var rects = range.getClientRects();
          if (rects && rects.length > 0) { rect = rects[0]; }
        }
        var vw = Math.max(window.innerWidth || 1, 1);
        var vh = Math.max(window.innerHeight || 1, 1);
        var anchorX = rect ? clamp01((rect.left + rect.width * 0.5) / vw) : 0.5;
        var anchorY = rect ? clamp01(rect.top / vh) : 0.2;
        var context = extractContext(range, text);
        var sig = text + "|" + Math.round(anchorX * 40) + "|" + Math.round(anchorY * 40);
        if (!lastWasCleared && sig === lastSignature) { return; }
        lastWasCleared = false;
        lastSignature = sig;
        if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.plumeSelection) {
          window.webkit.messageHandlers.plumeSelection.postMessage({
            cleared: false,
            text: text,
            surroundingContext: context,
            anchorX: anchorX,
            anchorY: anchorY
          });
        }
      }

      function scheduleEmit() {
        if (debounceTimer) { clearTimeout(debounceTimer); }
        debounceTimer = setTimeout(emitSelection, 120);
      }

      document.addEventListener("mouseup", scheduleEmit, true);
      document.addEventListener("keyup", scheduleEmit, true);
      document.addEventListener("selectionchange", scheduleEmit, true);
      window.addEventListener("scroll", function() {
        if (debounceTimer) { clearTimeout(debounceTimer); }
        postCleared();
      }, { passive: true, capture: true });
    })();
    """

    private static let blockRemoteRuleJSON = """
    [{
        "trigger": { "url-filter": "^https?://.*" },
        "action": { "type": "block" }
    }]
    """

    @MainActor
    private static var cachedBlockRemoteRuleList: WKContentRuleList? = nil

    package func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    package func makeNSView(context: Context) -> EmailWebViewContainer {
        let config = WKWebViewConfiguration()
        config.defaultWebpagePreferences.allowsContentJavaScript = false
        config.websiteDataStore = .nonPersistent()
        let selectionScript = WKUserScript(
            source: Self.selectionBridgeScript,
            injectionTime: .atDocumentEnd,
            forMainFrameOnly: true,
            in: .defaultClient
        )
        config.userContentController.addUserScript(selectionScript)
        config.userContentController.add(
            WeakScriptMessageHandler(target: context.coordinator),
            contentWorld: .defaultClient,
            name: Self.selectionMessageHandlerName
        )
        config.userContentController.add(
            WeakScriptMessageHandler(target: context.coordinator),
            contentWorld: .defaultClient,
            name: Self.glossaryHitMessageHandlerName
        )

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = context.coordinator
        webView.setValue(false, forKey: "drawsBackground")
        let container = EmailWebViewContainer(webView: webView)
        context.coordinator.container = container
        updateLoadingAccessibility(in: container, context: context)

        let isDark = context.environment.colorScheme == .dark
        context.coordinator.lastHTML = html
        context.coordinator.lastAllowRemote = allowRemote
        context.coordinator.lastForceLightPaper = forceLightPaper
        context.coordinator.lastIsDark = isDark
        context.coordinator.lastMaxContentWidth = maxContentWidth
        context.coordinator.mismatchedLinks = mismatchedLinks
        context.coordinator.onInterceptSuspiciousLink = onInterceptSuspiciousLink
        context.coordinator.onSelectionChange = onSelectionChange
        context.coordinator.glossaryHighlights = glossaryHighlights
        context.coordinator.onSelectGlossaryHit = onSelectGlossaryHit
        webView.appearance = (isDark && forceLightPaper) ? NSAppearance(named: .aqua) : nil
        webView.pageZoom = zoomLevel
        loadContentAfterApplyingRules(into: webView, coordinator: context.coordinator, isDark: isDark)
        return container
    }

    package func updateNSView(_ container: EmailWebViewContainer, context: Context) {
        let webView = container.webView
        updateLoadingAccessibility(in: container, context: context)
        context.coordinator.mismatchedLinks = mismatchedLinks
        context.coordinator.onInterceptSuspiciousLink = onInterceptSuspiciousLink
        context.coordinator.onSelectionChange = onSelectionChange
        if abs(webView.pageZoom - zoomLevel) > 0.001 {
            webView.pageZoom = zoomLevel
        }
        let isDark = context.environment.colorScheme == .dark
        let contentChanged = context.coordinator.lastHTML != html
            || context.coordinator.lastAllowRemote != allowRemote
        let appearanceChanged = context.coordinator.lastForceLightPaper != forceLightPaper
            || context.coordinator.lastIsDark != isDark
            || context.coordinator.lastMaxContentWidth != maxContentWidth

        if contentChanged || appearanceChanged {
            let refreshRules = context.coordinator.lastAllowRemote != allowRemote
                || (!allowRemote && Self.cachedBlockRemoteRuleList == nil)
            context.coordinator.outlineHighlightTask?.cancel()
            context.coordinator.semanticHighlightTask?.cancel()
            context.coordinator.lastHTML = html
            context.coordinator.lastAllowRemote = allowRemote
            context.coordinator.lastForceLightPaper = forceLightPaper
            context.coordinator.lastIsDark = isDark
            context.coordinator.lastMaxContentWidth = maxContentWidth
            webView.appearance = (isDark && forceLightPaper) ? NSAppearance(named: .aqua) : nil
            loadContentAfterApplyingRules(
                into: webView, coordinator: context.coordinator, isDark: isDark, refreshRules: refreshRules
            )
        }

        if let target = scrollToOutlineAnchor,
           context.coordinator.lastScrollOutlineNonce != target.nonce {
            context.coordinator.lastScrollOutlineNonce = target.nonce
            scrollToOutlineAnchorIfNeeded(
                anchorId: target.anchorId,
                in: webView,
                coordinator: context.coordinator,
                reduceMotion: context.environment.accessibilityReduceMotion
            )
        }

        if let target = highlightPassageQuote,
           context.coordinator.lastHighlightPassageNonce != target.nonce {
            context.coordinator.lastHighlightPassageNonce = target.nonce
            highlightPassageQuoteIfNeeded(
                quote: target.quote,
                in: webView,
                coordinator: context.coordinator,
                reduceMotion: context.environment.accessibilityReduceMotion
            )
        }
        syncGlossaryStateInUpdate(
            webView: webView,
            coordinator: context.coordinator,
            reloadingPage: contentChanged || appearanceChanged,
            reduceMotion: context.environment.accessibilityReduceMotion
        )
    }

    package static func dismantleNSView(_ container: EmailWebViewContainer, coordinator: Coordinator) {
        coordinator.cancelLoading()
        coordinator.outlineHighlightTask?.cancel()
        coordinator.semanticHighlightTask?.cancel()
        coordinator.glossaryFocusTask?.cancel()
        coordinator.pendingFocusGlossaryTarget = nil
        coordinator.onSelectionChange = nil
        coordinator.onSelectGlossaryHit = nil
        let controller = container.webView.configuration.userContentController
        controller.removeScriptMessageHandler(forName: Self.selectionMessageHandlerName, contentWorld: .defaultClient)
        controller.removeScriptMessageHandler(forName: Self.glossaryHitMessageHandlerName, contentWorld: .defaultClient)
        controller.removeAllUserScripts()
        container.webView.navigationDelegate = nil
        container.webView.stopLoading()
    }

    private func updateLoadingAccessibility(in container: EmailWebViewContainer, context: Context) {
        container.reduceMotion = context.environment.accessibilityReduceMotion
        container.setProgressLabel(L10n.string("detail.body.loading", localeCode: context.environment.locale.identifier))
    }

    @MainActor
    private func loadContentAfterApplyingRules(
        into webView: WKWebView,
        coordinator: Coordinator,
        isDark: Bool,
        refreshRules: Bool = true
    ) {
        let generation = coordinator.beginLoading()
        let wrappedHTML = buildWrappedHTML(isDark: isDark)
        let load: @MainActor (WKContentRuleList?) -> Void = { [weak coordinator, weak webView] list in
            guard let coordinator, let webView, coordinator.loading.isPending(generation) else { return }
            // 换外观等常规刷新沿用已安装的规则，过期回调不能改动新邮件的内容控制器。
            if refreshRules {
                let controller = webView.configuration.userContentController
                controller.removeAllContentRuleLists()
                if let list { controller.add(list) }
            }
            let navigation = webView.loadHTMLString(wrappedHTML, baseURL: nil)
            coordinator.loading.track(navigation, for: generation)
            coordinator.updateLoadingFeedback()
        }
        if refreshRules {
            resolveContentRuleList(completion: load)
        } else {
            load(nil)
        }
    }

    @MainActor
    private func resolveContentRuleList(completion: @escaping @MainActor (WKContentRuleList?) -> Void) {
        guard !allowRemote else {
            completion(nil)
            return
        }
        if let cached = Self.cachedBlockRemoteRuleList {
            completion(cached)
            return
        }
        WKContentRuleListStore.default().compileContentRuleList(
            forIdentifier: "plume.block.remote",
            encodedContentRuleList: Self.blockRemoteRuleJSON
        ) { list, _ in
            Task { @MainActor in
                if let list { Self.cachedBlockRemoteRuleList = list }
                completion(list)
            }
        }
    }

    @MainActor
    private func scrollToOutlineAnchorIfNeeded(
        anchorId: String,
        in webView: WKWebView,
        coordinator: Coordinator,
        reduceMotion: Bool
    ) {
        guard let anchorIndex = ReaderOutlineExtractor.anchorIndex(from: anchorId) else { return }
        let safeAnchor = "\(ReaderOutlineExtractor.anchorPrefix)\(anchorIndex)"
        let behavior = reduceMotion ? "auto" : "smooth"
        let script = """
        (function() {
          var target = document.querySelector('[data-plume-outline="\(safeAnchor)"]');
          if (!target) { return false; }
          var active = document.querySelectorAll('.plume-outline-focus');
          for (var i = 0; i < active.length; i++) {
            active[i].classList.remove('plume-outline-focus');
          }
          target.scrollIntoView({ behavior: '\(behavior)', block: 'start' });
          target.classList.add('plume-outline-focus');
          return true;
        })();
        """
        coordinator.outlineHighlightTask?.cancel()
        let generation = coordinator.loadGeneration
        webView.evaluateJavaScript(script, in: nil, in: .defaultClient) { _ in
            coordinator.outlineHighlightTask?.cancel()
            coordinator.outlineHighlightTask = Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(1200))
                guard !Task.isCancelled, coordinator.loadGeneration == generation else { return }
                let clearScript = """
                (function() {
                  var active = document.querySelectorAll('.plume-outline-focus');
                  for (var i = 0; i < active.length; i++) {
                    active[i].classList.remove('plume-outline-focus');
                  }
                })();
                """
                webView.evaluateJavaScript(clearScript, in: nil, in: .defaultClient) { _ in }
            }
        }
    }

    private func buildWrappedHTML(isDark: Bool) -> String {
        let blockedImageCSS = allowRemote
            ? ""
            : "img[data-plume-blocked-src] { display: none !important; }"
        let useLightPaperFrame = isDark && forceLightPaper
        let renderDark = isDark && !forceLightPaper

        let colorSchemeValue = renderDark ? "dark" : "light"
        let textColor = renderDark ? "#F2F3F7" : "#1D1D1F"
        let secondaryTextColor = renderDark ? "#A1A6B5" : "#525560"
        let linkColor = renderDark ? "#6B8AFF" : "#3B5BDB"
        let quoteBorder = renderDark ? "rgba(107, 138, 255, 0.42)" : "rgba(59, 91, 219, 0.34)"
        let quoteBg = renderDark ? "rgba(255, 255, 255, 0.045)" : "rgba(22, 23, 28, 0.032)"
        let codeBg = renderDark ? "rgba(255, 255, 255, 0.08)" : "rgba(22, 23, 28, 0.055)"
        let codeBorder = renderDark ? "rgba(255, 255, 255, 0.11)" : "rgba(22, 23, 28, 0.09)"
        let hrColor = renderDark ? "rgba(255, 255, 255, 0.12)" : "rgba(22, 23, 28, 0.10)"
        let biBorder = renderDark ? "rgba(107, 138, 255, 0.72)" : "rgba(59, 91, 219, 0.68)"
        let biBg = renderDark ? "rgba(107, 138, 255, 0.11)" : "rgba(59, 91, 219, 0.065)"
        let outlineFocusBg = renderDark ? "rgba(107, 138, 255, 0.16)" : "rgba(59, 91, 219, 0.10)"
        let outlineFocusBorder = renderDark ? "rgba(107, 138, 255, 0.85)" : "rgba(59, 91, 219, 0.72)"
        let semanticFocusBg = renderDark ? "rgba(251, 191, 36, 0.16)" : "rgba(217, 119, 6, 0.12)"
        let semanticFocusRing = renderDark ? "rgba(167, 139, 250, 0.78)" : "rgba(108, 76, 230, 0.62)"

        let outerBodyPadding = useLightPaperFrame ? "16px 24px 28px 24px" : "18px 26px 34px 26px"
        let anchoredHTML = ReaderOutlineExtractor.injectOutlineAnchors(into: html)
        let effectiveHTML = renderDark ? EmailDarkModeAdapter.adaptHTMLForDarkMode(anchoredHTML) : anchoredHTML
        let innerContent = useLightPaperFrame
            ? "<div class=\"plume-paper-frame\">\(effectiveHTML)</div>"
            : effectiveHTML
        let bodyContent = maxContentWidth != nil
            ? "<div class=\"plume-width-frame\">\(innerContent)</div>"
            : innerContent

        let widthFrameCSS = maxContentWidth.map { w in
            """
              .plume-width-frame {
                max-width: \(Int(w))px;
                margin-left: auto;
                margin-right: auto;
              }
            """
        } ?? ""

        let paperFrameCSS = useLightPaperFrame ? """
          .plume-paper-frame {
            background: #FAF9F7;
            color: #1D1D1F;
            border-radius: 12px;
            padding: 22px 26px 26px 26px;
            border: 1px solid rgba(255, 255, 255, 0.14);
            box-shadow: 0 6px 22px rgba(0, 0, 0, 0.32);
          }
        """ : ""

        let wrapped = """
        <!doctype html>
        <html>
        <head>
        <meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <style>
          :root { color-scheme: \(colorSchemeValue); }
          html {
            background: transparent;
          }
          body {
            font-family: -apple-system, BlinkMacSystemFont, "SF Pro Text", "PingFang SC", "Hiragino Sans GB", sans-serif;
            font-size: 14px;
            line-height: 1.65;
            margin: 0;
            padding: \(outerBodyPadding);
            color: \(textColor);
            background: transparent;
            word-wrap: break-word;
            overflow-wrap: break-word;
            -webkit-font-smoothing: antialiased;
          }
          \(widthFrameCSS)
          \(paperFrameCSS)
          a {
            color: \(linkColor);
            text-decoration-thickness: 1px;
            text-underline-offset: 2px;
          }
          a:hover {
            opacity: 0.85;
          }
          p {
            margin: 0 0 0.85em 0;
          }
          h1, h2, h3, h4 {
            line-height: 1.3;
            letter-spacing: -0.015em;
          }
          img {
            max-width: 100%;
            height: auto;
            border-radius: 8px;
          }
          table {
            max-width: 100%;
          }
          hr {
            border: none;
            border-top: 1px solid \(hrColor);
            margin: 18px 0;
          }
          \(blockedImageCSS)
          blockquote {
            border-left: 3px solid \(quoteBorder);
            background: \(quoteBg);
            border-radius: 0 8px 8px 0;
            margin: 14px 0;
            padding: 10px 14px;
            color: \(secondaryTextColor);
          }
          blockquote > p:last-child {
            margin-bottom: 0;
          }
          code {
            font-family: ui-monospace, "SF Mono", Menlo, monospace;
            font-size: 12.5px;
            background: \(codeBg);
            border: 1px solid \(codeBorder);
            border-radius: 5px;
            padding: 1.5px 5px;
          }
          pre {
            font-family: ui-monospace, "SF Mono", Menlo, monospace;
            font-size: 12.5px;
            line-height: 1.55;
            background: \(codeBg);
            border: 1px solid \(codeBorder);
            border-radius: 8px;
            padding: 12px 14px;
            overflow-x: auto;
            margin: 14px 0;
          }
          pre code {
            background: transparent;
            border: none;
            padding: 0;
            border-radius: 0;
          }
          .plume-bi-tr-wrap {
            display: block;
            margin-top: 6px;
            margin-bottom: 4px;
          }
          .plume-bi-tr-block {
            display: inline-block;
            text-align: start;
            padding: 5px 11px;
            border-left: 2.5px solid \(biBorder);
            background: \(biBg);
            border-radius: 0 6px 6px 0;
            font-size: 0.94em;
            font-weight: 400;
            line-height: 1.55;
            color: inherit;
          }
          .plume-bi-tr-inline {
            opacity: 0.86;
            font-weight: 400;
            font-size: 0.92em;
            color: inherit;
          }
          [data-plume-outline] {
            scroll-margin-top: 18px;
            border-radius: 6px;
            transition: background-color 0.28s ease, box-shadow 0.28s ease;
          }
          .plume-outline-focus {
            background-color: \(outlineFocusBg);
            box-shadow: 0 0 0 5px \(outlineFocusBg), inset 3px 0 0 \(outlineFocusBorder);
          }
          .plume-semantic-find-focus {
            background-color: \(semanticFocusBg) !important;
            border-radius: 6px;
            box-shadow: 0 0 0 4px \(semanticFocusBg), inset 3px 0 0 \(semanticFocusRing);
            transition: background-color 0.28s ease, box-shadow 0.28s ease;
          }
          @media (prefers-reduced-motion: reduce) {
            [data-plume-outline],
            .plume-semantic-find-focus {
              transition: none;
            }
          }
          \(Self.glossaryHighlightCSS(renderDark: renderDark))
        </style>
        </head>
        <body>\(bodyContent)</body>
        </html>
        """
        return wrapped
    }

    private final class WeakScriptMessageHandler: NSObject, WKScriptMessageHandler {
        weak var target: (any WKScriptMessageHandler)?

        init(target: any WKScriptMessageHandler) {
            self.target = target
        }

        func userContentController(
            _ userContentController: WKUserContentController,
            didReceive message: WKScriptMessage
        ) {
            target?.userContentController(userContentController, didReceive: message)
        }
    }

    @MainActor
    package final class Coordinator: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
        var lastHTML: String = ""
        var lastAllowRemote: Bool = false
        var lastForceLightPaper: Bool = false
        var lastIsDark: Bool = false
        var lastMaxContentWidth: CGFloat? = nil
        var loadGeneration: Int { loading.generation }
        var lastScrollOutlineNonce: Int? = nil
        var outlineHighlightTask: Task<Void, Never>? = nil
        var lastHighlightPassageNonce: Int? = nil
        var semanticHighlightTask: Task<Void, Never>? = nil
        var mismatchedLinks: [MismatchedLink] = []
        var onInterceptSuspiciousLink: ((SuspiciousLinkWarning) -> Void)? = nil
        var onSelectionChange: ((ReaderTextSelection?) -> Void)? = nil
        var glossaryHighlights: [InlineGlossaryDescriptor] = []
        var lastGlossarySignature: String = ""
        var lastFocusGlossaryNonce: Int? = nil
        var pendingFocusGlossaryTarget: InlineGlossaryFocusTarget? = nil
        var pendingFocusReduceMotion: Bool = false
        var glossaryFocusTask: Task<Void, Never>? = nil
        var onSelectGlossaryHit: ((InlineGlossaryClickEvent) -> Void)? = nil

        package func userContentController(
            _ userContentController: WKUserContentController,
            didReceive message: WKScriptMessage
        ) {
            if EmailWebView.handleGlossaryScriptMessage(message, coordinator: self) { return }
            guard message.name == EmailWebView.selectionMessageHandlerName,
                  let body = message.body as? [String: Any] else {
                return
            }
            if (body["cleared"] as? Bool) == true {
                onSelectionChange?(nil)
                return
            }
            guard let rawText = body["text"] as? String,
                  let normalizedText = SelectionTranslateEngine.normalizeSelectionText(rawText) else {
                onSelectionChange?(nil)
                return
            }
            let rawContext = (body["surroundingContext"] as? String) ?? ""
            let anchorX = (body["anchorX"] as? Double) ?? 0.5
            let anchorY = (body["anchorY"] as? Double) ?? 0.2
            let selection = ReaderTextSelection(
                text: normalizedText,
                surroundingContext: SelectionTranslateEngine.normalizeContext(rawContext),
                normalizedAnchorX: anchorX,
                normalizedAnchorY: anchorY
            )
            onSelectionChange?(selection)
        }

        weak var container: EmailWebViewContainer?
        var loading = EmailWebViewLoading<WKNavigation>()
        private var loadingDelay: Task<Void, Never>?

        func beginLoading() -> Int {
            loadingDelay?.cancel()
            let generation = loading.begin()
            container?.showProgress(false)
            loadingDelay = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(250))
                guard let self, !Task.isCancelled else { return }
                loading.delayElapsed(for: generation)
                updateLoadingFeedback()
            }
            return generation
        }

        func cancelLoading() {
            loading.cancel()
            updateLoadingFeedback()
        }

        func updateLoadingFeedback() {
            if !loading.isPending(loadGeneration) {
                loadingDelay?.cancel()
                loadingDelay = nil
            }
            container?.showProgress(loading.isVisible)
        }

        private func finishLoading(_ navigation: WKNavigation?) {
            loading.finish(navigation)
            updateLoadingFeedback()
        }

        package func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
            finishLoading(navigation)
        }

        package func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            finishLoading(navigation)
            lastGlossarySignature = EmailWebView.descriptorsSignature(glossaryHighlights)
            EmailWebView.applyGlossaryHighlightsIfNeeded(descriptors: glossaryHighlights, in: webView)
            if let pending = pendingFocusGlossaryTarget {
                pendingFocusGlossaryTarget = nil
                lastFocusGlossaryNonce = pending.nonce
                EmailWebView.focusGlossaryHighlight(
                    target: pending,
                    in: webView,
                    coordinator: self,
                    reduceMotion: pendingFocusReduceMotion
                )
            }
        }

        package func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: any Error) {
            finishLoading(navigation)
        }

        package func webView(
            _ webView: WKWebView,
            didFailProvisionalNavigation navigation: WKNavigation!,
            withError error: any Error
        ) {
            finishLoading(navigation)
        }

        package func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
            loading.processTerminated()
            updateLoadingFeedback()
        }

        package func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction,
            decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void
        ) {
            let decision = EmailWebViewNavigationPolicy.decide(
                url: navigationAction.request.url,
                isLinkActivated: navigationAction.navigationType == .linkActivated,
                mismatchedLinks: mismatchedLinks
            )
            switch decision {
            case .allowInWebView:
                decisionHandler(.allow)
            case .openExternal(let url):
                NSWorkspace.shared.open(url)
                decisionHandler(.cancel)
            case .interceptSuspicious(let warning):
                onInterceptSuspiciousLink?(warning)
                decisionHandler(.cancel)
            case .cancel:
                decisionHandler(.cancel)
            }
        }
    }
}
