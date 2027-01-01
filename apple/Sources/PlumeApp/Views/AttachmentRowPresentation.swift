import Foundation
import PlumeAppCore
import PlumeModels
import SwiftUI

struct AttachmentRowPresentation {
    let sender: String
    let compactSender: String
    let fullSender: String
    let size: String
    let fullDate: String
    let compactDate: String

    var fullMetadata: String {
        [fullSender, size, fullDate].filter { !$0.isEmpty }.joined(separator: ", ")
    }

    init(item: IndexedAttachmentItem, locale: Locale, now: Date = .now, calendar: Calendar = .current) {
        let name = item.senderName.trimmingCharacters(in: .whitespacesAndNewlines)
        let address = item.senderAddr.trimmingCharacters(in: .whitespacesAndNewlines)
        sender = name.isEmpty ? address : name
        if let qualifier = name.range(of: #" \([^()]+\)$"#, options: .regularExpression) {
            compactSender = String(name[..<qualifier.lowerBound])
        } else {
            compactSender = sender
        }
        if !name.isEmpty, !address.isEmpty, !name.localizedCaseInsensitiveContains(address) {
            fullSender = "\(name) <\(address)>"
        } else {
            fullSender = sender
        }
        size = item.formattedSize(locale: locale)

        // 判断年份和显示日期使用同一时区，避免元旦前后的日期省错年份。
        let date = item.messageDate
        let style = Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone)
            .month(.abbreviated).day()
        fullDate = date.formatted(style.year())
        compactDate = calendar.isDate(date, equalTo: now, toGranularity: .year)
            ? date.formatted(style)
            : fullDate
    }
}

struct AttachmentRowMetadataView: View {
    let presentation: AttachmentRowPresentation
    let accountColor: Color

    @Environment(\.plumePalette) private var palette

    var body: some View {
        ViewThatFits(in: .horizontal) {
            // 在标准窄栏统一省略当年年份，避免同一天的条目使用两种日期格式。
            inline(sender: presentation.sender, date: presentation.fullDate)
                .frame(minWidth: 240)
            inline(sender: presentation.sender, date: presentation.compactDate)
            inline(sender: presentation.compactSender, date: presentation.compactDate)
            VStack(alignment: .leading, spacing: 3) {
                if !presentation.compactSender.isEmpty {
                    source(presentation.compactSender)
                }
                details(date: presentation.compactDate)
            }
        }
        .help(presentation.fullMetadata)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: presentation.fullMetadata))
    }

    private func inline(sender: String, date: String) -> some View {
        HStack(spacing: 5) {
            if !sender.isEmpty {
                source(sender)
                    .fixedSize(horizontal: true, vertical: false)
                Text("·")
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
            }
            details(date: date)
        }
    }

    private func source(_ sender: String) -> some View {
        HStack(spacing: 5) {
            Circle()
                .fill(accountColor)
                .frame(width: 6, height: 6)
            Text(verbatim: sender)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(1)
                .truncationMode(.middle)
        }
    }

    private func details(date: String) -> some View {
        HStack(spacing: 5) {
            Text(verbatim: presentation.size)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)
                .monospacedDigit()
                .fixedSize(horizontal: true, vertical: false)
            Spacer(minLength: 4)
            Text(verbatim: date)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkTertiary)
                .fixedSize(horizontal: true, vertical: false)
        }
    }
}
