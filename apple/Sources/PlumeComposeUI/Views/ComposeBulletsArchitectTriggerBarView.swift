import PlumeAppCore
import PlumeComposeKit
import PlumeModels
import SwiftUI

/// Sleek, unobtrusive inline Atelier bar mounted atop the compose body editor that lets authors
/// launch the Native-Notes-to-Foreign-Email Architect Studio (with auto-detected draft bullet import
/// or 3 quick cross-cultural scenario presets).
package struct ComposeBulletsArchitectTriggerBarView: View {
    package let store: AppStore
    package let onApplyResult: (ComposeBulletsArchitectResult, Bool) -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var showStudioSheet: Bool = false
    @State private var pendingInitialNotes: String = ""
    @State private var pendingPresetId: String? = nil

    package init(
        store: AppStore,
        onApplyResult: @escaping (ComposeBulletsArchitectResult, Bool) -> Void
    ) {
        self.store = store
        self.onApplyResult = onApplyResult
    }

    private var localeCode: String { store.effectiveLocaleCode }

    private var editableDraftBody: String {
        ComposeSignatureHelper.splitBodyAndSignature(
            store.composeState.body,
            signature: store.activeComposeSignature
        ).editableBody
    }

    private var detectedBullets: [String] {
        ComposeBulletsArchitectEngine.parseUserBullets(from: editableDraftBody)
    }

    private var looksLikeBullets: Bool {
        ComposeBulletsArchitectEngine.looksLikeBulletDraft(editableDraftBody)
    }

    private func l(_ key: String) -> String {
        ComposeBulletsArchitectL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        ComposeBulletsArchitectL10n.formatArgs(key, localeCode: localeCode, arguments: args)
    }

    package var body: some View {
        let presets = ComposeBulletsArchitectEngine.demoPresets(localeCode: localeCode)

        HStack(spacing: PlumeMetrics.space2) {
            primaryTriggerButton

            if looksLikeBullets {
                detectedDraftChip(count: detectedBullets.count)
            } else {
                Text(l("bullets_arch.trigger.subtitle_idle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkTertiary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }

            Spacer(minLength: PlumeMetrics.space1)

            HStack(spacing: 5) {
                Text(l("bullets_arch.trigger.presets_label"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                    .lineLimit(1)

                ForEach(presets) { preset in
                    presetChip(preset)
                }
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, 6)
        .background(palette.canvasList.opacity(palette.isDark ? 0.55 : 0.72))
        .sheet(isPresented: $showStudioSheet) {
            ComposeBulletsArchitectStudioSheetView(
                store: store,
                initialNotes: pendingInitialNotes,
                initialPresetId: pendingPresetId,
                onApplyResult: onApplyResult
            )
            .plumeThemeScope()
        }
    }

    private var primaryTriggerButton: some View {
        Button {
            pendingPresetId = nil
            pendingInitialNotes = looksLikeBullets ? editableDraftBody : ""
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                showStudioSheet = true
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "sparkles")
                    .font(.system(size: 10.5, weight: .semibold))
                Text(looksLikeBullets ? l("bullets_arch.trigger.import_btn") : l("bullets_arch.trigger.cta"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .lineLimit(1)
            }
            .foregroundStyle(palette.accentAi)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(Capsule().fill(palette.accentAiSoft))
            .overlay(
                Capsule().strokeBorder(
                    palette.accentAi.opacity(palette.isDark ? 0.36 : 0.24),
                    lineWidth: 1
                )
            )
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
        .focusEffectDisabled()
        .help(l("bullets_arch.trigger.cta_help"))
    }

    private func detectedDraftChip(count: Int) -> some View {
        HStack(spacing: 4) {
            Image(systemName: "list.bullet.rectangle")
                .font(.system(size: 10, weight: .semibold))
            Text(lf("bullets_arch.trigger.detected_fmt", Int64(count)))
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.medium)
                .lineLimit(1)
        }
        .foregroundStyle(palette.accentPrimary)
        .padding(.horizontal, 7)
        .padding(.vertical, 2.5)
        .background(Capsule().fill(palette.accentPrimarySoft))
    }

    private func presetChip(_ preset: ComposeBulletPreset) -> some View {
        let chipShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return Button {
            pendingPresetId = preset.id
            pendingInitialNotes = preset.bulletsText
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                showStudioSheet = true
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: preset.systemImage)
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
                Text(preset.title)
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(chipShape.fill(palette.surfaceCard))
            .overlay(chipShape.strokeBorder(palette.borderSubtle, lineWidth: 1))
            .contentShape(chipShape)
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
        .focusEffectDisabled()
        .help(preset.subtitle)
    }
}
