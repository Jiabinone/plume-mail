import Foundation
import PlumeAppCore
import PlumeModels
import PlumeTriageKit
import SwiftUI

extension MessageSummary {
    func readerSubject(localeCode: String) -> String {
        subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? L10n.string("common.no_subject", localeCode: localeCode)
            : subject
    }
}

struct DraftReaderRecipients {
    let to: ReaderRecipientGroup
    let cc: ReaderRecipientGroup?

    init(detail: MessageDetail, localeCode: String) {
        to = ReaderRecipientGroup(
            label: DraftsTriageL10n.string("drafts.reader.to", localeCode: localeCode),
            addresses: detail.summary.to,
            missing: DraftsTriageL10n.string("drafts.reader.no_to", localeCode: localeCode)
        )
        // 草稿详情仅提供主送和抄送，直接使用各自的地址。
        let copied = ReaderRecipientGroup(
            label: DraftsTriageL10n.string("drafts.reader.cc", localeCode: localeCode),
            addresses: detail.cc
        )
        cc = copied.addresses.isEmpty ? nil : copied
    }
}

extension MessageDetailView {
    func draftRecipientRows(_ detail: MessageDetail) -> some View {
        let recipients = DraftReaderRecipients(detail: detail, localeCode: store.effectiveLocaleCode)
        return Grid(alignment: .leading, horizontalSpacing: PlumeMetrics.space2, verticalSpacing: 3) {
            ForEach([recipients.to, recipients.cc].compactMap { $0 }, id: \.label) { group in
                GridRow {
                    Text(group.label)
                        .foregroundStyle(palette.inkSecondary)
                        .accessibilityHidden(true)
                    DraftRecipientValue(group: group)
                }
            }
        }
        .plumeFont(PlumeTypography.caption)
        .id(detail.id)
    }

    func draftSenderAddress(_ address: String) -> String {
        DraftsTriageL10n.format("drafts.reader.from", localeCode: store.effectiveLocaleCode, address)
    }
}

private struct DraftRecipientValue: View {
    let group: ReaderRecipientGroup
    @Environment(\.plumePalette) private var palette
    @State private var showsAddresses = false

    var body: some View {
        if group.addresses.count <= 1 {
            // 单人直接显示完整地址，便于区分同名联系人和核对域名。
            let address = group.fullAddresses.first ?? group.summary
            Text(verbatim: address)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
                .foregroundStyle(palette.inkSecondary)
                .accessibilityLabel(group.label)
                .accessibilityValue(address)
        } else {
            Button {
                showsAddresses.toggle()
            } label: {
                HStack(spacing: 4) {
                    Text(group.summary)
                        .lineLimit(1)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 8, weight: .semibold))
                }
                .foregroundStyle(palette.accentPrimary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(group.label)
            .accessibilityValue(group.summary)
            .popover(isPresented: $showsAddresses, arrowEdge: .bottom) {
                ScrollView {
                    VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                        ForEach(Array(group.fullAddresses.enumerated()), id: \.offset) { _, address in
                            Text(verbatim: address)
                                .fixedSize(horizontal: false, vertical: true)
                                .textSelection(.enabled)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(PlumeMetrics.space3)
                }
                .frame(width: 320, height: min(CGFloat(group.addresses.count) * 44 + 12, 220))
            }
        }
    }
}
