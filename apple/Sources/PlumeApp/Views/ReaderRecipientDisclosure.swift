import Foundation
import PlumeAppCore
import PlumeModels
import PlumeTriageKit
import SwiftUI

struct ReaderRecipientGroup {
    let label: String
    let addresses: [EmailAddress]
    let summary: String

    var fullAddresses: [String] {
        addresses.map { recipient in
            let label = recipient.displayLabel
            return label == recipient.address ? recipient.address : "\(label) <\(recipient.address)>"
        }
    }

    init(label: String, addresses: [EmailAddress], missing: String = "") {
        self.label = label
        self.addresses = addresses.filter {
            !$0.address.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        self.summary = self.addresses.isEmpty
            ? missing
            : self.addresses.map(\.displayLabel).joined(separator: ", ")
    }
}

struct ReaderRecipientDisclosure {
    let groups: [ReaderRecipientGroup]
    let summary: String
    private let isChinese: Bool

    init(detail: MessageDetail, localeCode: String) {
        isChinese = AppLanguage.from(code: localeCode) == .zhHans
        // 只读取信头已有的主送和抄送字段，不根据当前账号或回复目标推断收件人。
        groups = [
            Self.group("drafts.reader.to", addresses: detail.summary.to, localeCode: localeCode),
            Self.group("drafts.reader.cc", addresses: detail.cc, localeCode: localeCode),
        ].filter { !$0.addresses.isEmpty }
        let separator = isChinese ? "：" : ": "
        summary = groups.map { group in
            let visible = group.addresses.prefix(2).map(\.displayLabel).joined(separator: ", ")
            let extra = group.addresses.count - 2
            let overflow = extra > 0
                ? " " + L10n.format("detail.recipients.more", localeCode: localeCode, Int64(extra))
                : ""
            return group.label + separator + visible + overflow
        }.joined(separator: " · ")
    }

    func actionLabel(isExpanded: Bool) -> String {
        if isChinese {
            return isExpanded ? "收起收件人" : "展开收件人"
        }
        return isExpanded ? "Hide recipients" : "Show recipients"
    }

    private static func group(_ key: String, addresses: [EmailAddress], localeCode: String) -> ReaderRecipientGroup {
        let cleaned = addresses.map { recipient in
            let address = recipient.address.trimmingCharacters(in: .whitespacesAndNewlines)
            let name = recipient.name?.trimmingCharacters(in: .whitespacesAndNewlines)
            let distinctName = name?.caseInsensitiveCompare(address) == .orderedSame ? nil : name
            return EmailAddress(name: distinctName, address: address)
        }
        return ReaderRecipientGroup(
            label: DraftsTriageL10n.string(key, localeCode: localeCode),
            addresses: cleaned
        )
    }
}

extension MessageDetailView {
    func recipientDisclosureButton(_ recipients: ReaderRecipientDisclosure) -> some View {
        let action = recipients.actionLabel(isExpanded: showAllRecipients)
        return Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                showAllRecipients.toggle()
            }
        } label: {
            HStack(spacing: 4) {
                Text(verbatim: recipients.summary)
                    .lineLimit(1)
                Image(systemName: showAllRecipients ? "chevron.up" : "chevron.down")
                    .font(.system(size: 8, weight: .semibold))
                    .fixedSize()
                    .accessibilityHidden(true)
            }
            .plumeFont(PlumeTypography.caption)
            .foregroundStyle(palette.accentPrimary)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(action)
        .accessibilityLabel(Text(verbatim: action))
        .accessibilityValue(Text(verbatim: recipients.summary))
    }

    func recipientDisclosureRows(_ recipients: ReaderRecipientDisclosure) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            ForEach(recipients.groups, id: \.label) { group in
                ForEach(Array(group.fullAddresses.enumerated()), id: \.offset) { index, address in
                    HStack(alignment: .firstTextBaseline, spacing: PlumeMetrics.space2) {
                        Text(verbatim: group.label)
                            .opacity(index == 0 ? 1 : 0)
                            .accessibilityHidden(true)
                        Text(verbatim: address)
                            .lineLimit(nil)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityLabel(Text(verbatim: "\(group.label), \(address)"))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .readerHeaderRow()
                }
            }
        }
        .foregroundStyle(palette.inkSecondary)
        .plumeFont(PlumeTypography.caption)
    }
}
