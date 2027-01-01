import PlumeAppCore
import PlumeTriageKit
import SwiftUI

package struct TempAliasCreationBar: View {
    @Binding private var note: String
    @Binding private var ttlMinutes: Int
    @Binding private var autoCopyOnCreate: Bool

    private let isCreating: Bool
    private let copiedAddress: String?
    private let localeCode: String
    private let notePlaceholder: String
    private let expiresLabel: String
    private let ttl15Label: String
    private let ttl1hLabel: String
    private let ttl24hLabel: String
    private let generateLabel: String
    private let creatingLabel: String
    private let onAutoCopyChanged: (Bool) -> Void
    private let onCreate: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @FocusState private var noteFieldFocused: Bool

    package init(
        note: Binding<String>,
        ttlMinutes: Binding<Int>,
        autoCopyOnCreate: Binding<Bool>,
        isCreating: Bool,
        copiedAddress: String?,
        localeCode: String,
        notePlaceholder: String,
        expiresLabel: String,
        ttl15Label: String,
        ttl1hLabel: String,
        ttl24hLabel: String,
        generateLabel: String,
        creatingLabel: String,
        onAutoCopyChanged: @escaping (Bool) -> Void,
        onCreate: @escaping () -> Void
    ) {
        _note = note
        _ttlMinutes = ttlMinutes
        _autoCopyOnCreate = autoCopyOnCreate
        self.isCreating = isCreating
        self.copiedAddress = copiedAddress
        self.localeCode = localeCode
        self.notePlaceholder = notePlaceholder
        self.expiresLabel = expiresLabel
        self.ttl15Label = ttl15Label
        self.ttl1hLabel = ttl1hLabel
        self.ttl24hLabel = ttl24hLabel
        self.generateLabel = generateLabel
        self.creatingLabel = creatingLabel
        self.onAutoCopyChanged = onAutoCopyChanged
        self.onCreate = onCreate
    }

    package var body: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            noteField

            ViewThatFits(in: .horizontal) {
                HStack(spacing: PlumeMetrics.space2) {
                    expirationControl
                    autoCopyToggle
                    Spacer(minLength: 4)
                    createButton
                }

                VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                    HStack(spacing: PlumeMetrics.space2) {
                        expirationControl
                        autoCopyToggle
                        Spacer(minLength: 0)
                    }
                    HStack {
                        Spacer(minLength: 0)
                        createButton
                    }
                }
            }

            if let copiedAddress {
                TempMailCopiedConfirmationPill(address: copiedAddress, localeCode: localeCode)
                    .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
            }
        }
        .padding(PlumeMetrics.space3)
        .background(reduceTransparency ? palette.canvasList : palette.canvasList.opacity(0.95))
    }

    private var noteField: some View {
        HStack(spacing: PlumeMetrics.space2) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(palette.accentAiSoft)
                Image(systemName: "envelope.badge.shield.half.filled")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 26, height: 26)

            TextField(
                "",
                text: $note,
                prompt: Text(notePlaceholder)
                    .foregroundStyle(palette.inkSecondary.opacity(palette.isDark ? 0.85 : 0.72))
            )
            .textFieldStyle(.plain)
            .plumeFont(PlumeTypography.callout)
            .foregroundStyle(palette.inkPrimary)
            .focused($noteFieldFocused)
            .accessibilityLabel(notePlaceholder)
            .padding(.horizontal, PlumeMetrics.space2 + 2)
            .padding(.vertical, 6)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).fill(palette.surfaceCard))
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                    .strokeBorder(
                        noteFieldFocused ? palette.accentPrimary.opacity(0.75) : palette.borderSubtle,
                        lineWidth: noteFieldFocused ? 1.5 : 1
                    )
            )
        }
    }

    private var expirationControl: some View {
        HStack(spacing: 5) {
            Image(systemName: "clock")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(palette.inkSecondary)
            Menu {
                Button(ttl15Label) { ttlMinutes = 15 }
                Button(ttl1hLabel) { ttlMinutes = 60 }
                Button(ttl24hLabel) { ttlMinutes = 1440 }
            } label: {
                Text(selectedTtlLabel)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkPrimary)
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .accessibilityLabel(expiresLabel)
            .accessibilityValue(selectedTtlLabel)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .strokeBorder(palette.borderSubtle, lineWidth: 1)
        )
        .fixedSize(horizontal: true, vertical: false)
    }

    private var autoCopyToggle: some View {
        TempMailAutoCopyToggle(
            isEnabled: $autoCopyOnCreate,
            localeCode: localeCode,
            onToggle: onAutoCopyChanged
        )
    }

    private var createButton: some View {
        Button(action: onCreate) {
            HStack(spacing: 5) {
                if isCreating {
                    ProgressView()
                        .controlSize(.small)
                        .scaleEffect(0.72)
                        .frame(width: 12, height: 12)
                    Text(creatingLabel)
                } else {
                    Image(systemName: "plus")
                        .font(.system(size: 10.5, weight: .bold))
                    Text(generateLabel)
                }
            }
            .plumeFont(PlumeTypography.caption)
            .fontWeight(.semibold)
            .foregroundStyle(palette.inkOnAccent)
            .padding(.horizontal, PlumeMetrics.space3)
            .padding(.vertical, 6)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).fill(palette.accentPrimary))
        }
        .buttonStyle(PlumePressButtonStyle())
        .fixedSize()
        .accessibilityLabel(isCreating ? creatingLabel : generateLabel)
        .disabled(isCreating)
        .opacity(isCreating ? 0.72 : 1)
    }

    private var selectedTtlLabel: String {
        switch ttlMinutes {
        case 15: ttl15Label
        case 1440: ttl24hLabel
        default: ttl1hLabel
        }
    }
}
