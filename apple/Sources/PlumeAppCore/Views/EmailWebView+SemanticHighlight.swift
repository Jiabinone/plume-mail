import Foundation
import WebKit

extension EmailWebView {
    /// Safely locates a verbatim quote inside the rendered email DOM using `WKContentWorld.defaultClient`
    /// while untrusted email content JavaScript remains strictly disabled (`allowsContentJavaScript = false`).
    /// Smoothly scrolls the matching block to center (respecting Reduce Motion), pulses `.plume-semantic-find-focus`,
    /// and clears the transient highlight cleanly after 2.4 seconds.
    @MainActor
    func highlightPassageQuoteIfNeeded(
        quote: String,
        in webView: WKWebView,
        coordinator: Coordinator,
        reduceMotion: Bool
    ) {
        let normalizedQuote = quote
            .replacingOccurrences(of: "\u{00A0}", with: " ")
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard normalizedQuote.count >= 4,
              let encodedData = try? JSONSerialization.data(withJSONObject: [normalizedQuote]),
              let jsonArrayLiteral = String(data: encodedData, encoding: .utf8) else {
            return
        }

        let behavior = reduceMotion ? "auto" : "smooth"
        let script = """
        (function() {
          var rawNeedle = (\(jsonArrayLiteral))[0];
          if (!rawNeedle || !document.body) { return false; }

          function clearHighlights() {
            var active = document.querySelectorAll('.plume-semantic-find-focus');
            for (var i = 0; i < active.length; i++) {
              active[i].classList.remove('plume-semantic-find-focus');
            }
          }

          function normalize(str) {
            return (str || '').replace(/\\u00A0/g, ' ').replace(/\\s+/g, ' ').trim().toLowerCase();
          }

          function findSemanticBlock(node) {
            var cur = node && node.nodeType === 1 ? node : (node ? node.parentElement : null);
            var blocks = {
              P:1, LI:1, BLOCKQUOTE:1, TD:1, TH:1, PRE:1,
              H1:1, H2:1, H3:1, H4:1, H5:1, H6:1,
              DIV:1, SECTION:1, ARTICLE:1
            };
            var fallback = cur || document.body;
            while (cur && cur !== document.body) {
              if (blocks[cur.tagName] && !cur.classList.contains('plume-paper-frame') && !cur.classList.contains('plume-width-frame')) {
                var txtLen = (cur.textContent || '').trim().length;
                if (txtLen > 0 && txtLen < 4000) {
                  return cur;
                }
              }
              cur = cur.parentElement;
            }
            return fallback;
          }

          clearHighlights();
          var needle = normalize(rawNeedle);
          if (needle.length < 4) { return false; }

          var walker = document.createTreeWalker(
            document.body,
            NodeFilter.SHOW_TEXT,
            {
              acceptNode: function(node) {
                if (!node || !node.parentElement) { return NodeFilter.FILTER_REJECT; }
                var tag = node.parentElement.tagName;
                if (tag === 'SCRIPT' || tag === 'STYLE' || tag === 'NOSCRIPT') {
                  return NodeFilter.FILTER_REJECT;
                }
                if (!node.nodeValue || !node.nodeValue.trim()) {
                  return NodeFilter.FILTER_SKIP;
                }
                return NodeFilter.FILTER_ACCEPT;
              }
            }
          );

          var segments = [];
          var combined = '';
          var current = walker.nextNode();
          while (current) {
            var piece = normalize(current.nodeValue);
            if (piece.length > 0) {
              if (combined.length > 0) { combined += ' '; }
              var start = combined.length;
              combined += piece;
              segments.push({ node: current, start: start, end: combined.length });
            }
            current = walker.nextNode();
          }

          if (!combined.length) { return false; }

          var candidates = [needle];
          if (needle.length > 72) { candidates.push(needle.slice(0, 72)); }
          if (needle.length > 36) { candidates.push(needle.slice(0, 36)); }
          if (needle.length > 20) { candidates.push(needle.slice(0, 20)); }
          if (needle.length > 36) {
            var mid = Math.floor(needle.length * 0.35);
            candidates.push(needle.slice(mid, mid + 32));
          }

          var matchOffset = -1;
          for (var c = 0; c < candidates.length; c++) {
            var probe = candidates[c].trim();
            if (probe.length < 4) { continue; }
            var idx = combined.indexOf(probe);
            if (idx >= 0) {
              matchOffset = idx;
              break;
            }
          }

          if (matchOffset < 0) { return false; }

          var matchedNode = null;
          for (var s = 0; s < segments.length; s++) {
            if (matchOffset >= segments[s].start && matchOffset <= segments[s].end) {
              matchedNode = segments[s].node;
              break;
            }
          }
          if (!matchedNode) { matchedNode = segments[0].node; }

          var targetBlock = findSemanticBlock(matchedNode);
          if (!targetBlock) { return false; }

          targetBlock.scrollIntoView({ behavior: '\(behavior)', block: 'center' });
          targetBlock.classList.add('plume-semantic-find-focus');
          return true;
        })();
        """

        coordinator.semanticHighlightTask?.cancel()
        let generation = coordinator.loadGeneration
        webView.evaluateJavaScript(script, in: nil, in: .defaultClient) { _ in
            coordinator.semanticHighlightTask?.cancel()
            coordinator.semanticHighlightTask = Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(2400))
                guard !Task.isCancelled, coordinator.loadGeneration == generation else { return }
                let clearScript = """
                (function() {
                  var active = document.querySelectorAll('.plume-semantic-find-focus');
                  for (var i = 0; i < active.length; i++) {
                    active[i].classList.remove('plume-semantic-find-focus');
                  }
                })();
                """
                webView.evaluateJavaScript(clearScript, in: nil, in: .defaultClient) { _ in }
            }
        }
    }
}
