import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumePrivacyKit
import SwiftUI

package struct StructuredEntityCardView: View {
    @Bindable package var store: AppStore
    package let entities: [StructuredEntity]
    @Binding package var isCollapsed: Bool
    package let onHideCards: () -> Void

    @Environment(\.plumePalette) var palette
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @Environment(\.openWindow) var openWindow
    @Environment(\.openSettings) var openSettings

    @State private var copiedFieldId: String? = nil
    @State private var copiedResetTask: Task<Void, Never>? = nil
    @State var expandedAiEntityIds: Set<String> = []
    @State var aiDecodeByEntityId: [String: StructuredEntityAiDecodeResult] = [:]
    @State var loadingAiEntityIds: Set<String> = []
    @State var aiErrorByEntityId: [String: String] = [:]
    @State var aiTargetLangByEntityId: [String: StructuredEntityAiLanguage] = [:]
    @State var showAiSecondaryBilingual: Bool = true
    @State var studioTargetEntity: StructuredEntity? = nil
    @State var aiDecodeTasks: [String: Task<Void, Never>] = [:]

    var localeCode: String {
        store.effectiveLocaleCode
    }


    package init(
        store: AppStore,
        entities: [StructuredEntity],
        isCollapsed: Binding<Bool>,
        onHideCards: @escaping () -> Void
    ) {
        self.store = store
        self.entities = entities
        self._isCollapsed = isCollapsed
        self.onHideCards = onHideCards
    }
    package var body: some View {
        VStack(spacing: PlumeMetrics.space2 + 2) {
            ForEach(entities) { entity in
                entityCard(entity)
            }
        }
        .sheet(item: $studioTargetEntity) { entity in
            aiStudioSheetContent(for: entity)
        }
        .onDisappear {
            copiedResetTask?.cancel()
            copiedResetTask = nil
            aiDecodeTasks.values.forEach { $0.cancel() }
            aiDecodeTasks.removeAll()
        }
    }

    @ViewBuilder
    private func entityCard(_ entity: StructuredEntity) -> some View {
        let accent = accentColor(for: entity)
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 10, leading: 14, bottom: 11, trailing: 14),
            elevation: .card,
            accentBarColor: accent,
            tint: accent
        ) {
            VStack(alignment: .leading, spacing: isCollapsed ? 0 : PlumeMetrics.space2 + 2) {
                headerRow(for: entity, accent: accent)

                if !isCollapsed {
                    switch entity {
                    case .bill(let bill):
                        billBody(bill, entityId: entity.id)
                    case .parcel(let parcel):
                        parcelBody(parcel, entityId: entity.id)
                    case .travel(let travel):
                        travelBody(travel, entityId: entity.id)
                    }

                    aiDecoderFooterBar(for: entity)
                    aiDecoderInlineSection(for: entity)
                }
            }
        }
    }

    // MARK: - Header Row

    private func headerRow(for entity: StructuredEntity, accent: Color) -> some View {
        HStack(spacing: 7) {
            HStack(spacing: 4.5) {
                Image(systemName: iconName(for: entity))
                    .font(.system(size: 10, weight: .semibold))
                Text(badgeTitle(for: entity))
                    .font(.system(size: 10.5, weight: .semibold))
            }
            .foregroundStyle(accent)
            .padding(.horizontal, 7.5)
            .padding(.vertical, 2.5)
            .background(Capsule().fill(accent.opacity(palette.isDark ? 0.20 : 0.12)))

            if let pill = statusPill(for: entity) {
                Text(pill.label)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(pill.tint)
                    .padding(.horizontal, 7.5)
                    .padding(.vertical, 2.5)
                    .background(Capsule().fill(pill.fill))
            }

            if isCollapsed {
                Text(collapsedSummary(for: entity))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .padding(.leading, 2)
            }

            Spacer(minLength: PlumeMetrics.space2)

            HStack(spacing: 2) {
                PlumeIconButton(
                    systemImage: isCollapsed ? "chevron.down" : "chevron.up",
                    size: 22,
                    iconSize: 10,
                    helpText: StructuredEntityL10n.string(
                        isCollapsed ? .actionExpand : .actionCollapse,
                        localeCode: localeCode
                    ),
                    accessibilityLabelText: StructuredEntityL10n.string(
                        isCollapsed ? .actionExpand : .actionCollapse,
                        localeCode: localeCode
                    )
                ) {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        isCollapsed.toggle()
                    }
                    StructuredEntityPreferences.setCollapsed(isCollapsed)
                }

                PlumeIconButton(
                    systemImage: "eye.slash",
                    size: 22,
                    iconSize: 10,
                    helpText: StructuredEntityL10n.string(.actionHideCards, localeCode: localeCode),
                    accessibilityLabelText: StructuredEntityL10n.string(.actionHideCards, localeCode: localeCode)
                ) {
                    onHideCards()
                }
            }
        }
    }

    // MARK: - Bill Card Content

    private func billBody(_ bill: BillEntity, entityId: String) -> some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(alignment: .firstTextBaseline, spacing: PlumeMetrics.space3) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(bill.merchant)
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)

                    if let dateText = bill.dateText {
                        Text("\(StructuredEntityL10n.string(.billDate, localeCode: localeCode)) · \(dateText)")
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: PlumeMetrics.space2)

                HStack(spacing: PlumeMetrics.space2) {
                    Text(bill.formattedAmount)
                        .font(.system(size: 16, weight: .bold, design: .default).monospacedDigit())
                        .foregroundStyle(palette.inkPrimary)
                        .textSelection(.enabled)

                    copyButton(
                        fieldId: "\(entityId):amount",
                        value: bill.copyableAmount,
                        accessibilityTarget: StructuredEntityL10n.string(.billAmount, localeCode: localeCode)
                    )
                }
            }

            if let invoiceNumber = bill.invoiceNumber {
                metadataChipRow(
                    label: StructuredEntityL10n.string(.billInvoiceNumber, localeCode: localeCode),
                    value: invoiceNumber,
                    fieldId: "\(entityId):invoice",
                    monospaced: true
                )
            }
        }
    }

    // MARK: - Parcel Card Content

    private func parcelBody(_ parcel: ParcelEntity, entityId: String) -> some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(alignment: .firstTextBaseline, spacing: PlumeMetrics.space3) {
                Text(StructuredEntityL10n.carrierName(parcel.carrier, localeCode: localeCode))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)

                if let etaText = parcel.etaText {
                    Text("\(StructuredEntityL10n.string(.parcelEta, localeCode: localeCode)): \(etaText)")
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 0)
            }

            metadataChipRow(
                label: StructuredEntityL10n.string(.parcelTrackingNumber, localeCode: localeCode),
                value: parcel.trackingNumber,
                fieldId: "\(entityId):tracking",
                monospaced: true
            )
        }
    }

    // MARK: - Travel Card Content

    private func travelBody(_ travel: TravelEntity, entityId: String) -> some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(alignment: .firstTextBaseline, spacing: PlumeMetrics.space2 + 2) {
                Text(travel.code)
                    .font(.system(size: 15, weight: .bold, design: .monospaced))
                    .foregroundStyle(palette.inkPrimary)
                    .textSelection(.enabled)

                if let route = travel.route {
                    Text(route)
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                }

                Spacer(minLength: 0)

                if let departure = travel.departureText {
                    HStack(spacing: 4) {
                        Image(systemName: "clock")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(palette.inkTertiary)
                        Text(departure)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                            .lineLimit(1)
                    }
                }
            }

            if let pnr = travel.pnr {
                metadataChipRow(
                    label: StructuredEntityL10n.string(.travelPnr, localeCode: localeCode),
                    value: pnr,
                    fieldId: "\(entityId):pnr",
                    monospaced: true
                )
            }
        }
    }

    // MARK: - Reusable Metadata Row & Copy Button

    private func metadataChipRow(
        label: String,
        value: String,
        fieldId: String,
        monospaced: Bool
    ) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return HStack(spacing: PlumeMetrics.space2) {
            HStack(spacing: 6) {
                Text(label)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkTertiary)

                Text(value)
                    .font(
                        monospaced
                            ? .system(size: 12, weight: .semibold, design: .monospaced)
                            : .system(size: 12, weight: .semibold, design: .default)
                    )
                    .foregroundStyle(palette.inkPrimary)
                    .textSelection(.enabled)
                    .lineLimit(1)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 4.5)
            .background(shape.fill(palette.surfaceSubtle))
            .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))

            copyButton(fieldId: fieldId, value: value, accessibilityTarget: label)

            Spacer(minLength: 0)
        }
    }

    private func copyButton(fieldId: String, value: String, accessibilityTarget: String) -> some View {
        let isCopied = copiedFieldId == fieldId
        let labelText = StructuredEntityL10n.string(isCopied ? .actionCopied : .actionCopy, localeCode: localeCode)
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)

        return Button {
            copyValue(value, fieldId: fieldId)
        } label: {
            HStack(spacing: 4.5) {
                Image(systemName: isCopied ? "checkmark" : "doc.on.doc")
                    .font(.system(size: 10.5, weight: .semibold))
                Text(labelText)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .lineLimit(1)
            }
            .foregroundStyle(isCopied ? palette.inkOnAccent : palette.inkPrimary)
            .padding(.horizontal, 8.5)
            .padding(.vertical, 4.5)
            .background(
                shape.fill(isCopied ? palette.accentSuccess : palette.surfaceSubtle)
            )
            .overlay(
                shape.strokeBorder(
                    isCopied ? palette.accentSuccess : palette.borderSubtle,
                    lineWidth: 1
                )
            )
            .animation(PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion), value: isCopied)
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
        .focusEffectDisabled()
        .accessibilityLabel("\(labelText) \(accessibilityTarget)")
        .help("\(labelText): \(value)")
    }

    func copyValue(_ value: String, fieldId: String) {
        let toastLabel = StructuredEntityL10n.format(.toastCopiedValue, localeCode: localeCode, value)
        store.copyWithToast(value: value, label: toastLabel)

        copiedResetTask?.cancel()
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            copiedFieldId = fieldId
        }
        copiedResetTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                if copiedFieldId == fieldId {
                    copiedFieldId = nil
                }
            }
        }
    }

    // MARK: - Styling Helpers

    private func accentColor(for entity: StructuredEntity) -> Color {
        switch entity {
        case .bill(let bill):
            switch bill.status {
            case .paid: return palette.accentSuccess
            case .due: return palette.accentWarning
            case .unknown: return palette.accentPrimary
            }
        case .parcel(let parcel):
            return parcel.status == .delivered ? palette.accentSuccess : palette.accentOtp
        case .travel:
            return palette.accentPrimary
        }
    }

    private func iconName(for entity: StructuredEntity) -> String {
        switch entity {
        case .bill: return "doc.text.fill"
        case .parcel: return "shippingbox.fill"
        case .travel(let travel):
            return travel.mode == .flight ? "airplane" : "tram.fill"
        }
    }

    private func badgeTitle(for entity: StructuredEntity) -> String {
        switch entity {
        case .bill:
            return StructuredEntityL10n.string(.billBadge, localeCode: localeCode)
        case .parcel:
            return StructuredEntityL10n.string(.parcelBadge, localeCode: localeCode)
        case .travel(let travel):
            return StructuredEntityL10n.travelModeLabel(travel.mode, localeCode: localeCode)
        }
    }

    private func statusPill(for entity: StructuredEntity) -> (label: String, tint: Color, fill: Color)? {
        switch entity {
        case .bill(let bill):
            guard let label = StructuredEntityL10n.billStatusLabel(bill.status, localeCode: localeCode) else {
                return nil
            }
            switch bill.status {
            case .paid:
                return (label, palette.accentSuccess, palette.accentSuccessSoft)
            case .due:
                return (label, palette.accentWarning, palette.accentWarningSoft)
            case .unknown:
                return nil
            }
        case .parcel(let parcel):
            let label = StructuredEntityL10n.parcelStatusLabel(parcel.status, localeCode: localeCode)
            switch parcel.status {
            case .delivered:
                return (label, palette.accentSuccess, palette.accentSuccessSoft)
            case .outForDelivery:
                return (label, palette.accentWarning, palette.accentWarningSoft)
            case .shipped, .inTransit:
                return (label, palette.accentOtp, palette.accentOtpSoft)
            }
        case .travel:
            return nil
        }
    }

    private func collapsedSummary(for entity: StructuredEntity) -> String {
        switch entity {
        case .bill(let bill):
            if let invoice = bill.invoiceNumber {
                return "\(bill.merchant) · \(bill.formattedAmount) · #\(invoice)"
            }
            return "\(bill.merchant) · \(bill.formattedAmount)"
        case .parcel(let parcel):
            let carrier = StructuredEntityL10n.carrierName(parcel.carrier, localeCode: localeCode)
            return "\(carrier) · \(parcel.trackingNumber)"
        case .travel(let travel):
            if let route = travel.route {
                return "\(travel.code) · \(route)"
            }
            return travel.code
        }
    }
}
