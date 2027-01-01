import Foundation
import PlumeModels

extension MessageExportHelper {
    // MARK: - Printable Light-Paper HTML Rendering

    /// Renders a self-contained HTML5 document styled for light-paper printing and PDF export.
    ///
    /// Every metadata field (subject, sender, recipients, cc, labels, attachment filenames) is
    /// strictly HTML-escaped to prevent XSS. Never emits `<script>` tags.
    public static func renderPrintableHTML(
        detail: MessageDetail,
        labels: [String] = [],
        localeCode: String = "en",
        allowRemote: Bool = false
    ) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        let htmlLang = isZh ? "zh-Hans" : "en"
        let summary = detail.summary

        let fromLabel = isZh ? "发件人" : "From"
        let toLabel = isZh ? "收件人" : "To"
        let ccLabel = isZh ? "抄送" : "Cc"
        let dateLabel = isZh ? "日期" : "Date"
        let labelsTitle = isZh ? "标签" : "Labels"
        let attachmentsTitle = isZh ? "附件" : "Attachments"
        let noSubjectText = isZh ? "(无主题)" : "(No Subject)"

        let rawSubject = summary.subject.trimmingCharacters(in: .whitespacesAndNewlines)
        let escapedSubject = htmlEscape(rawSubject.isEmpty ? noSubjectText : rawSubject)
        let escapedFrom = htmlEscape(formatDisplayAddress(summary.from))
        let escapedTo = summary.to.map { htmlEscape(formatDisplayAddress($0)) }.joined(separator: ", ")
        let escapedCc = detail.cc.map { htmlEscape(formatDisplayAddress($0)) }.joined(separator: ", ")
        let escapedDate = htmlEscape(formatRFC2822Date(timestamp: summary.dateTs))

        let cleanLabels = labels
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        var metaRows: [String] = []
        metaRows.append("<tr><th>\(fromLabel)</th><td>\(escapedFrom)</td></tr>")
        if !escapedTo.isEmpty {
            metaRows.append("<tr><th>\(toLabel)</th><td>\(escapedTo)</td></tr>")
        }
        if !escapedCc.isEmpty {
            metaRows.append("<tr><th>\(ccLabel)</th><td>\(escapedCc)</td></tr>")
        }
        metaRows.append("<tr><th>\(dateLabel)</th><td>\(escapedDate)</td></tr>")
        if !cleanLabels.isEmpty {
            let chips = cleanLabels
                .map { "<span class=\"label-chip\">\(htmlEscape($0))</span>" }
                .joined(separator: " ")
            metaRows.append("<tr><th>\(labelsTitle)</th><td>\(chips)</td></tr>")
        }

        let attachmentsHTML: String
        if detail.attachments.isEmpty {
            attachmentsHTML = ""
        } else {
            let chips = detail.attachments.map { att in
                let escapedName = htmlEscape(att.filename)
                let size = htmlEscape(formatByteSize(att.sizeBytes))
                return "<span class=\"attachment-chip\">\(escapedName) <span class=\"attachment-size\">(\(size))</span></span>"
            }.joined(separator: "\n")
            attachmentsHTML = """
            <section class="attachments-bar">
              <div class="attachments-title">\(attachmentsTitle) (\(detail.attachments.count))</div>
              <div class="attachments-list">
                \(chips)
              </div>
            </section>
            """
        }

        let bodyHTML: String
        if let sanitized = nonEmpty(detail.sanitizedHtml) {
            // Defensively strip any <script> blocks even if upstream already sanitized.
            let scriptFree = replacingRegex(
                in: sanitized,
                pattern: "<script\\b[^>]*>[\\s\\S]*?</script\\s*>",
                with: "",
                options: [.caseInsensitive]
            )
            bodyHTML = "<div class=\"email-body\">\(scriptFree)</div>"
        } else {
            let plain: String
            if !detail.textBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                plain = detail.textBody
            } else if let rawHtml = nonEmpty(detail.htmlBody) {
                plain = stripHTMLToPlainText(rawHtml)
            } else {
                plain = ""
            }
            bodyHTML = "<pre class=\"plain-body\">\(htmlEscape(plain))</pre>"
        }

        let blockedImageCSS = allowRemote
            ? ""
            : "img[data-plume-blocked-src] { display: none !important; }"

        return """
        <!DOCTYPE html>
        <html lang="\(htmlLang)">
        <head>
          <meta charset="utf-8">
          <meta name="viewport" content="width=device-width, initial-scale=1.0">
          <title>\(escapedSubject)</title>
          <style>
            :root {
              color-scheme: light only;
            }
            * {
              box-sizing: border-box;
            }
            html, body {
              margin: 0;
              padding: 0;
              background: #ffffff;
              color: #1c1917;
              font-family: -apple-system, BlinkMacSystemFont, "SF Pro Text", "PingFang SC", "Helvetica Neue", sans-serif;
              font-size: 13.5px;
              line-height: 1.6;
              -webkit-font-smoothing: antialiased;
            }
            .page {
              max-width: 760px;
              margin: 0 auto;
              padding: 28px 32px;
              background: #ffffff;
            }
            .header-card {
              background: #fafaf9;
              border: 1px solid #e7e5e4;
              border-radius: 10px;
              padding: 18px 20px;
              margin-bottom: 18px;
              break-inside: avoid;
            }
            .subject {
              margin: 0 0 12px 0;
              font-size: 19px;
              font-weight: 600;
              line-height: 1.35;
              color: #1c1917;
              word-break: break-word;
            }
            .meta-table {
              width: 100%;
              border-collapse: collapse;
              font-size: 12.5px;
            }
            .meta-table th {
              text-align: left;
              vertical-align: top;
              width: 74px;
              padding: 3px 10px 3px 0;
              color: #78716c;
              font-weight: 500;
              white-space: nowrap;
            }
            .meta-table td {
              padding: 3px 0;
              color: #292524;
              word-break: break-word;
            }
            .label-chip {
              display: inline-block;
              padding: 1px 8px;
              margin: 1px 4px 1px 0;
              border-radius: 999px;
              background: #f5f5f4;
              border: 1px solid #d6d3d1;
              color: #44403c;
              font-size: 11px;
              font-weight: 500;
            }
            .attachments-bar {
              margin: 0 0 16px 0;
              padding: 10px 14px;
              background: #fafaf9;
              border: 1px solid #e7e5e4;
              border-radius: 8px;
              break-inside: avoid;
            }
            .attachments-title {
              font-size: 11.5px;
              font-weight: 600;
              color: #57534e;
              margin-bottom: 6px;
            }
            .attachments-list {
              display: flex;
              flex-wrap: wrap;
              gap: 6px;
            }
            .attachment-chip {
              display: inline-block;
              padding: 3px 9px;
              border-radius: 6px;
              background: #ffffff;
              border: 1px solid #d6d3d1;
              font-size: 11.5px;
              color: #1c1917;
            }
            .attachment-size {
              color: #78716c;
            }
            .divider {
              border: 0;
              border-top: 1px solid #e7e5e4;
              margin: 0 0 20px 0;
            }
            .email-body {
              color: #1c1917;
              word-wrap: break-word;
              overflow-wrap: break-word;
            }
            .email-body img {
              max-width: 100%;
              height: auto;
            }
            \(blockedImageCSS)
            .email-body table {
              max-width: 100%;
            }
            .plain-body {
              margin: 0;
              white-space: pre-wrap;
              word-break: break-word;
              font-family: -apple-system, BlinkMacSystemFont, "SF Pro Text", "PingFang SC", "Helvetica Neue", sans-serif;
              font-size: 13.5px;
              line-height: 1.65;
              color: #1c1917;
            }
            @media print {
              @page {
                margin: 14mm;
              }
              html, body {
                background: #ffffff !important;
                color: #1c1917 !important;
              }
              .page {
                max-width: none;
                padding: 0;
              }
            }
          </style>
        </head>
        <body>
          <main class="page">
            <header class="header-card">
              <h1 class="subject">\(escapedSubject)</h1>
              <table class="meta-table">
                \(metaRows.joined(separator: "\n        "))
              </table>
            </header>
            \(attachmentsHTML)
            <hr class="divider">
            \(bodyHTML)
          </main>
        </body>
        </html>
        """
    }
}
