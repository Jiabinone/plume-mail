import PlumeModels
import PlumeAppCore
import PlumePrivacyKit
import PlumePrivacyUI
import SwiftUI

extension MessageDetailView {
    // MARK: - Security, Domain Policy & Privacy

    func securityWarningBanner(_ detail: MessageDetail) -> some View {
        let report = detail.security
        let security = ReaderSecurityContext(report: report, localeCode: store.effectiveLocaleCode)
        let isHigh = report.riskLevel == .high
        let accent = isHigh ? palette.accentDanger : palette.accentWarning
        let punycodeSignals = report.signals.filter {
            $0.kind == .punycodeOrHomograph && !$0.detail.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        let hasTechnicalDetails = !(report.replyTo ?? "").isEmpty
            || !report.mismatchedLinks.isEmpty
            || !report.trackerHosts.isEmpty
            || !report.signals.isEmpty

        var seenKinds: Set<SecuritySignalKind> = []
        let uniqueSignals = report.signals.filter { seenKinds.insert($0.kind).inserted }
        let reasons = uniqueSignals.filter {
            !ReaderSecurityContext.isShownByAuthentication($0.kind, auth: report.auth)
        }

        return PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 11, leading: 14, bottom: 11, trailing: 14),
            elevation: .flat,
            accentBarColor: accent,
            tint: accent
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                if security.riskTitle != nil || report.appliedPolicy != nil {
                    HStack(alignment: .center, spacing: PlumeMetrics.space2 + 2) {
                        if let riskTitle = security.riskTitle {
                            Image(systemName: isHigh ? "exclamationmark.shield.fill" : "shield.lefthalf.filled")
                                .font(.system(size: 13.5, weight: .semibold))
                                .foregroundStyle(accent)
                                .accessibilityHidden(true)

                            Text(riskTitle)
                                .plumeFont(PlumeTypography.callout)
                                .fontWeight(.semibold)
                                .foregroundStyle(palette.inkPrimary)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        Spacer(minLength: PlumeMetrics.space2)

                        AiSecurityForensicTriggerView(
                            store: store,
                            detail: detail,
                            style: .bannerPill
                        ) { domain, level in
                            await applyDomainPolicy(domain: domain, level: level, detail: detail)
                        }
                    }
                }

                if let applied = report.appliedPolicy, let policyTitle = security.policyTitle {
                    policyStatusBadge(level: applied, title: policyTitle)
                }

                if report.auth.hasAnyResult {
                    authenticationPills(report.auth)
                }

                if !showSecurityDetails && !reasons.isEmpty {
                    securityReasons(reasons, concise: true)
                }

                if hasTechnicalDetails {
                    Button {
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                            showSecurityDetails.toggle()
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Text(store.l(showSecurityDetails ? "security.banner.hide_details" : "security.banner.show_details"))
                                .plumeFont(PlumeTypography.timestamp)
                                .fontWeight(.semibold)
                                .foregroundStyle(palette.inkPrimary)
                            Image(systemName: showSecurityDetails ? "chevron.up" : "chevron.down")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(accent)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .focusEffectDisabled()

                    if showSecurityDetails {
                        // 完整证据可滚动，风险标题、认证结果和收起按钮始终留在上方。
                        ScrollView {
                            securityEvidence(report, signals: uniqueSignals, punycodeSignals: punycodeSignals)
                        }
                        .scrollBounceBehavior(.basedOnSize)
                        .frame(height: 104)
                        .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
                    }
                }
            }
        }
    }

    private func securityReasons(_ signals: [SecuritySignal], concise: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(signals) { signal in
                let locale = store.effectiveLocaleCode
                let full = signal.kind.localizedDescription(localeCode: locale)
                HStack(alignment: .firstTextBaseline, spacing: 7) {
                    Circle()
                        .fill(signal.severity == .high ? palette.accentDanger : palette.accentWarning)
                        .frame(width: 4.5, height: 4.5)
                        .accessibilityHidden(true)
                    Text(concise ? ReaderSecurityContext.reason(signal.kind, localeCode: locale) : full)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                        .help(full)
                        .accessibilityLabel(Text(verbatim: full))
                }
            }
        }
        .padding(.leading, concise ? 2 : 0)
    }

    private func securityEvidence(
        _ report: MessageSecurityReport,
        signals: [SecuritySignal],
        punycodeSignals: [SecuritySignal]
    ) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            if let replyTo = report.replyTo, !replyTo.isEmpty {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(store.l("security.details.reply_to"))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                    Text(replyTo)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(palette.inkSecondary)
                        .textSelection(.enabled)
                }
            }
            if !report.mismatchedLinks.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    Text(store.l("security.details.mismatched_links"))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                    ForEach(report.mismatchedLinks) { link in
                        Text("\(link.displayHost) → \(link.targetHost)")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(palette.inkSecondary)
                            .textSelection(.enabled)
                    }
                }
            }
            if !punycodeSignals.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    Text(store.l("security.details.punycode_domains"))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                    ForEach(punycodeSignals) { signal in
                        Text(signal.detail)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(palette.inkSecondary)
                            .textSelection(.enabled)
                    }
                }
            }
            if !report.trackerHosts.isEmpty {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(store.l("security.details.trackers"))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                    Text(report.trackerHosts.joined(separator: ", "))
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(palette.inkSecondary)
                        .textSelection(.enabled)
                }
            }
            if !signals.isEmpty {
                securityReasons(signals, concise: false)
            }
        }
        .lineLimit(nil)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .fill(palette.surfaceSubtle.opacity(0.65))
        )
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .strokeBorder(palette.borderSubtle, lineWidth: 1)
        )
    }

    func policyColor(for level: DomainTrustLevel) -> Color {
        switch level {
        case .trusted: return palette.accentSuccess
        case .suspicious: return palette.accentWarning
        case .blocked: return palette.accentDanger
        }
    }

    func policySoftBackground(for level: DomainTrustLevel) -> Color {
        switch level {
        case .trusted: return palette.accentSuccessSoft
        case .suspicious: return palette.accentWarningSoft
        case .blocked: return palette.accentDangerSoft
        }
    }

    func policyStatusBadge(level: DomainTrustLevel, title: String) -> some View {
        let fg = policyColor(for: level)
        let bg = policySoftBackground(for: level)
        return HStack(spacing: 4) {
            Image(systemName: level.symbolName)
                .font(.system(size: 9.5, weight: .semibold))
                .accessibilityHidden(true)
            Text(title)
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(fg)
        .padding(.horizontal, 7)
        .padding(.vertical, 2.5)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(bg))
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                .strokeBorder(fg.opacity(0.24), lineWidth: 1)
        )
    }

    func securityShieldPillButton(_ detail: MessageDetail) -> some View {
        let report = detail.security
        let security = ReaderSecurityContext(report: report, localeCode: store.effectiveLocaleCode)
        let (icon, tint, softBg): (String, Color, Color) = {
            if report.riskLevel == .high || report.appliedPolicy == .blocked {
                return ("exclamationmark.shield.fill", palette.accentDanger, palette.accentDangerSoft)
            }
            if report.riskLevel == .caution || report.appliedPolicy == .suspicious {
                return ("shield.lefthalf.filled", palette.accentWarning, palette.accentWarningSoft)
            }
            if report.appliedPolicy == .trusted {
                return ("checkmark.shield.fill", palette.accentSuccess, palette.accentSuccessSoft)
            }
            return ("lock.shield", palette.inkTertiary, palette.surfaceSubtle)
        }()

        return Button {
            showSecurityShieldPopover.toggle()
        } label: {
            HStack(spacing: 3.5) {
                Image(systemName: icon)
                    .font(.system(size: 9.5, weight: .semibold))
                if let applied = report.appliedPolicy {
                    Text(applied.localizedTitle(localeCode: store.effectiveLocaleCode))
                        .font(.system(size: 10, weight: .semibold))
                        .lineLimit(1)
                }
            }
            .foregroundStyle(tint)
            .padding(.horizontal, report.appliedPolicy != nil ? 6.5 : 5)
            .padding(.vertical, 2)
            .background(Capsule().fill(softBg))
            .overlay(
                Capsule().strokeBorder(
                    report.appliedPolicy != nil || report.riskLevel != .none
                        ? tint.opacity(0.32)
                        : palette.borderSubtle,
                    lineWidth: 0.75
                )
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .accessibilityLabel(Text(security.shieldTitle))
        .accessibilityValue(Text(security.shieldValue))
        .help(security.shieldHelp)
        .popover(isPresented: $showSecurityShieldPopover, arrowEdge: .bottom) {
            securityShieldPopoverContent(detail)
        }
        .modifier(
            AiSecurityForensicHostSheetModifier(
                store: store,
                host: AiSecurityForensicSheetHost.shared
            ) { targetDetail, domain, level in
                await applyDomainPolicy(domain: domain, level: level, detail: targetDetail)
            }
        )
    }

    func securityShieldPopoverContent(_ detail: MessageDetail) -> some View {
        let report = detail.security
        let security = ReaderSecurityContext(report: report, localeCode: store.effectiveLocaleCode)
        let senderDomain = DomainTrustPolicyHelper.extractSenderDomain(from: detail.summary.from.address)
            .flatMap { DomainTrustPolicyHelper.normalizeDomainInput($0) }
        let targetDomain = report.policyDomain ?? senderDomain

        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "lock.shield.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
                Text(security.shieldTitle)
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                Spacer()
                if isUpdatingDomainPolicy {
                    ProgressView()
                        .controlSize(.small)
                }
            }

            if report.auth.hasAnyResult {
                VStack(alignment: .leading, spacing: 6) {
                    Text(store.l("security.policy.shield.auth_title"))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkTertiary)
                    authenticationPills(report.auth)
                }
            }

            HStack(spacing: 6) {
                Image(systemName: report.blockedTrackerCount > 0 ? "eye.slash.fill" : "checkmark.circle")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(report.blockedTrackerCount > 0 ? palette.accentDanger : palette.accentSuccess)
                Text(
                    report.blockedTrackerCount > 0
                        ? store.lf("security.policy.shield.trackers_blocked", Int64(report.blockedTrackerCount))
                        : store.l("security.policy.shield.trackers_none")
                )
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
            }

            if let domain = targetDomain {
                Divider()

                VStack(alignment: .leading, spacing: 8) {
                    Text(store.lf("security.policy.shield.domain_title", domain))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkTertiary)

                    if let applied = report.appliedPolicy, let policyTitle = security.policyTitle {
                        policyStatusBadge(level: applied, title: policyTitle)
                    } else {
                        Text(store.l("security.policy.shield.no_policy"))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                    }

                    HStack(spacing: 6) {
                        domainPolicyQuickActionButton(
                            title: store.l("security.policy.action.trust"),
                            level: .trusted,
                            isActive: report.appliedPolicy == .trusted,
                            domain: domain,
                            detail: detail
                        )
                        domainPolicyQuickActionButton(
                            title: store.l("security.policy.action.suspicious"),
                            level: .suspicious,
                            isActive: report.appliedPolicy == .suspicious,
                            domain: domain,
                            detail: detail
                        )
                        domainPolicyQuickActionButton(
                            title: store.l("security.policy.action.block"),
                            level: .blocked,
                            isActive: report.appliedPolicy == .blocked,
                            domain: domain,
                            detail: detail
                        )
                    }

                    if let matchedDom = report.policyDomain {
                        Button(role: .destructive) {
                            Task {
                                await removeDomainPolicy(domain: matchedDom, detail: detail)
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "trash")
                                    .font(.system(size: 10.5, weight: .medium))
                                Text(store.l("security.policy.action.remove"))
                                    .plumeFont(PlumeTypography.timestamp)
                                    .fontWeight(.medium)
                            }
                            .foregroundStyle(palette.accentDanger)
                        }
                        .buttonStyle(.plain)
                        .disabled(isUpdatingDomainPolicy)
                    }
                }
            }

            AiSecurityForensicTriggerView(
                store: store,
                detail: detail,
                style: .popoverAction,
                onExternalPresent: {
                    showSecurityShieldPopover = false
                    Task { @MainActor in
                        try? await Task.sleep(for: .milliseconds(120))
                        AiSecurityForensicSheetHost.shared.present(detail)
                    }
                }
            ) { domain, level in
                await applyDomainPolicy(domain: domain, level: level, detail: detail)
            }

            Text(store.l("security.policy.shield.safety_note"))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(width: 330)
    }

    func domainPolicyQuickActionButton(
        title: String,
        level: DomainTrustLevel,
        isActive: Bool,
        domain: String,
        detail: MessageDetail
    ) -> some View {
        let fg = policyColor(for: level)
        let bg = isActive ? policySoftBackground(for: level) : palette.surfaceSubtle
        return Button {
            Task {
                await applyDomainPolicy(domain: domain, level: level, detail: detail)
            }
        } label: {
            Text(title)
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
                .foregroundStyle(isActive ? fg : palette.inkPrimary)
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .frame(maxWidth: .infinity)
                .background(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                        .fill(bg)
                )
                .overlay(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                        .strokeBorder(isActive ? fg.opacity(0.45) : palette.borderSubtle, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
        .disabled(isUpdatingDomainPolicy)
    }

    func applyDomainPolicy(domain: String, level: DomainTrustLevel, detail: MessageDetail) async {
        if detail.security.appliedPolicy == level,
           detail.security.policyDomain == domain {
            return
        }
        isUpdatingDomainPolicy = true
        defer { isUpdatingDomainPolicy = false }
        do {
            _ = try await store.client.upsertDomainTrustPolicy(domain: domain, level: level, note: nil)
            if store.selectedMessageId == detail.summary.id {
                await store.loadMessageDetail(id: detail.summary.id, allowRemote: detail.remoteAllowed)
            }
        } catch {
            store.showError(error.localizedDescription)
        }
    }

    func removeDomainPolicy(domain: String, detail: MessageDetail) async {
        isUpdatingDomainPolicy = true
        defer { isUpdatingDomainPolicy = false }
        do {
            _ = try await store.client.deleteDomainTrustPolicy(domain: domain)
            if store.selectedMessageId == detail.summary.id {
                await store.loadMessageDetail(id: detail.summary.id, allowRemote: detail.remoteAllowed)
            }
        } catch {
            store.showError(error.localizedDescription)
        }
    }

    private func authenticationPills(_ auth: EmailAuthResults) -> some View {
        PlumeFlowLayout(horizontalSpacing: 5, verticalSpacing: 5) {
            if auth.spf != .none {
                authStatusPill(label: "SPF", status: auth.spf)
            }
            if auth.dkim != .none {
                authStatusPill(label: "DKIM", status: auth.dkim)
            }
            if auth.dmarc != .none {
                authStatusPill(label: "DMARC", status: auth.dmarc)
            }
        }
    }

    func authStatusPill(label: String, status: AuthCheckStatus) -> some View {
        let fg: Color
        let bg: Color
        switch status {
        case .pass:
            fg = palette.accentSuccess
            bg = palette.accentSuccessSoft
        case .fail:
            fg = palette.accentDanger
            bg = palette.accentDangerSoft
        case .softfail:
            fg = palette.accentWarning
            bg = palette.accentWarningSoft
        case .neutral, .none:
            fg = palette.inkSecondary
            bg = palette.surfaceSubtle
        }
        return Text("\(label) · \(status.localizedTitle(localeCode: store.effectiveLocaleCode))")
            .plumeFont(PlumeTypography.timestamp)
            .fontWeight(.semibold)
            // 警告卡与认证标签同时着色时，同色小字会失去对比度。
            .foregroundStyle(palette.inkPrimary)
            .padding(.horizontal, 6.5)
            .padding(.vertical, 2.5)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                    .fill(bg)
            )
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                    .strokeBorder(fg.opacity(0.24), lineWidth: 1)
            )
    }

    func privacyBanner(_ detail: MessageDetail) -> some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 10, leading: 14, bottom: 10, trailing: 14),
            elevation: .flat,
            accentBarColor: palette.accentWarning,
            tint: palette.accentWarning
        ) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: PlumeMetrics.space2) {
                    privacyNotice(detail)
                    Spacer(minLength: PlumeMetrics.space2)
                    privacyActions(detail)
                }
                VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                    privacyNotice(detail)
                    privacyActions(detail)
                }
            }
        }
    }

    private func privacyNotice(_ detail: MessageDetail) -> some View {
        HStack(spacing: PlumeMetrics.space3 - 2) {
            Image(systemName: "shield.lefthalf.filled")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(palette.accentWarning)

            Text(store.lf("privacy.blocked_banner", Int64(detail.blockedRemoteCount)))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)

            if detail.security.blockedTrackerCount > 0 {
                HStack(spacing: 4) {
                    Image(systemName: "eye.slash.fill")
                        .font(.system(size: 10, weight: .semibold))
                    Text(store.lf("privacy.trackers_blocked_badge", Int64(detail.security.blockedTrackerCount)))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .lineLimit(1)
                }
                .foregroundStyle(palette.accentDanger)
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                        .fill(palette.accentDangerSoft)
                )
                .overlay(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                        .strokeBorder(palette.accentDanger.opacity(0.24), lineWidth: 1)
                )
                .fixedSize(horizontal: true, vertical: false)
            }
        }
    }

    private func privacyActions(_ detail: MessageDetail) -> some View {
        HStack(spacing: 6) {
            PlumeSubtlePillButton(title: store.l("privacy.load_once")) {
                Task { await store.loadMessageDetail(id: detail.summary.id, allowRemote: true) }
            }
            PlumeSubtlePillButton(title: store.l("privacy.trust_sender")) {
                Task { await store.trustSenderAndReload(detail.summary.from.address) }
            }
        }
        .fixedSize(horizontal: true, vertical: false)
    }
}

@MainActor
private struct AiSecurityForensicHostSheetModifier: ViewModifier {
    @Bindable var store: AppStore
    @Bindable var host: AiSecurityForensicSheetHost
    let onApplyDomainPolicy: (MessageDetail, String, DomainTrustLevel) async -> Void

    init(
        store: AppStore,
        host: AiSecurityForensicSheetHost,
        onApplyDomainPolicy: @escaping (MessageDetail, String, DomainTrustLevel) async -> Void
    ) {
        self._store = Bindable(wrappedValue: store)
        self._host = Bindable(wrappedValue: host)
        self.onApplyDomainPolicy = onApplyDomainPolicy
    }

    func body(content: Content) -> some View {
        content.sheet(item: $host.activeDetail) { targetDetail in
            AiSecurityForensicSheetView(
                store: store,
                detail: targetDetail
            ) { domain, level in
                await onApplyDomainPolicy(targetDetail, domain, level)
            }
        }
    }
}
