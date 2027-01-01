import AppKit
import PlumeModels
import SwiftUI

// MARK: - Pointer-Down Tactile Press Style

/// Instant pointer-down tactile feedback (`scale(0.97)`) respecting Reduce Motion.
package struct PlumePressButtonStyle: ButtonStyle {
    package var pressedScale: CGFloat = 0.97
    package var pressedOpacity: Double = 0.92

    @Environment(\.accessibilityReduceMotion) private var reduceMotion


    package init(
        pressedScale: CGFloat = 0.97,
        pressedOpacity: Double = 0.92
    ) {
        self.pressedScale = pressedScale
        self.pressedOpacity = pressedOpacity
    }
    package func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? pressedScale : 1.0)
            .opacity(configuration.isPressed ? pressedOpacity : 1.0)
            .animation(reduceMotion ? PlumeMotion.reducedMotionCrossfade : PlumeMotion.press, value: configuration.isPressed)
    }
}

// MARK: - Borderless Hover-Pill Icon Button

/// Refined borderless icon button with hover pill, active tint, destructive tone, and tactile press.
package struct PlumeIconButton: View {
    package let systemImage: String
    package var label: String? = nil
    package var isActive: Bool = false
    package var activeTint: Color? = nil
    package var isDestructive: Bool = false
    package var isDisabled: Bool = false
    package var size: CGFloat = PlumeMetrics.iconButtonSize
    package var iconSize: CGFloat = 13
    package var helpText: String? = nil
    package var accessibilityLabelText: String? = nil
    package let action: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovering: Bool = false

    private var palette: PlumePalette {
        PlumePalette.resolve(
            colorScheme: colorScheme,
            reduceTransparency: reduceTransparency,
            contrast: contrast
        )
    }

    private var resolvedActiveColor: Color {
        if isDestructive { return palette.accentDanger }
        return activeTint ?? palette.accentPrimary
    }

    private var foregroundColor: Color {
        if isDisabled {
            return palette.inkTertiary.opacity(0.6)
        }
        if isActive {
            return resolvedActiveColor
        }
        if isDestructive && isHovering {
            return palette.accentDanger
        }
        return isHovering ? palette.inkPrimary : palette.inkSecondary
    }

    private var backgroundFill: Color {
        if isDisabled { return .clear }
        if isActive {
            return resolvedActiveColor.opacity(palette.isDark ? 0.20 : 0.13)
        }
        if isHovering {
            return isDestructive ? palette.accentDangerSoft : palette.surfaceHover
        }
        return .clear
    }


    package init(
        systemImage: String,
        label: String? = nil,
        isActive: Bool = false,
        activeTint: Color? = nil,
        isDestructive: Bool = false,
        isDisabled: Bool = false,
        size: CGFloat = PlumeMetrics.iconButtonSize,
        iconSize: CGFloat = 13,
        helpText: String? = nil,
        accessibilityLabelText: String? = nil,
        action: @escaping () -> Void
    ) {
        self.systemImage = systemImage
        self.label = label
        self.isActive = isActive
        self.activeTint = activeTint
        self.isDestructive = isDestructive
        self.isDisabled = isDisabled
        self.size = size
        self.iconSize = iconSize
        self.helpText = helpText
        self.accessibilityLabelText = accessibilityLabelText
        self.action = action
    }
    package var body: some View {
        let button = Button(action: action) {
            HStack(spacing: label == nil ? 0 : 5) {
                Image(systemName: systemImage)
                    .font(.system(size: iconSize, weight: isActive ? .semibold : .medium))
                if let label, !label.isEmpty {
                    Text(label)
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(isActive ? .semibold : .medium)
                        .lineLimit(1)
                }
            }
            .foregroundStyle(foregroundColor)
            .frame(minWidth: size, minHeight: size)
            .padding(.horizontal, label == nil ? 0 : PlumeMetrics.space2)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(backgroundFill)
            )
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .strokeBorder(
                        isActive
                            ? resolvedActiveColor.opacity(palette.increasedContrast ? 0.55 : 0.25)
                            : (palette.increasedContrast && isHovering ? palette.borderStrong : .clear),
                        lineWidth: 1
                    )
            )
            .contentShape(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm))
            .animation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion), value: isHovering)
            .animation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion), value: isActive)
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .disabled(isDisabled)
        .onHover { hovering in
            isHovering = hovering
        }

        Group {
            if let helpText, !helpText.isEmpty {
                button.help(helpText)
            } else {
                button
            }
        }
        .accessibilityLabel(accessibilityLabelText ?? helpText ?? label ?? systemImage)
    }
}

// MARK: - Elevated Frosted Glass Card

/// Elevated Plume Atelier card with continuous corner radius, Reduce Transparency fallback,
/// 1px dark-mode specular rim highlight, optional leading accent bar, and calibrated elevation shadow.
package struct PlumeGlassCard<Content: View>: View {
    package enum Elevation {
        case flat
        case card
        case floating
    }

    package var cornerRadius: CGFloat = PlumeMetrics.radiusMd
    package var padding: EdgeInsets = EdgeInsets(
        top: PlumeMetrics.space3,
        leading: PlumeMetrics.space3,
        bottom: PlumeMetrics.space3,
        trailing: PlumeMetrics.space3
    )
    package var elevation: Elevation = .card
    package var accentBarColor: Color? = nil
    package var tint: Color? = nil
    package var borderColor: Color? = nil
    @ViewBuilder package var content: () -> Content

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    private var palette: PlumePalette {
        PlumePalette.resolve(
            colorScheme: colorScheme,
            reduceTransparency: reduceTransparency,
            contrast: contrast
        )
    }


    package init(
        cornerRadius: CGFloat = PlumeMetrics.radiusMd,
        padding: EdgeInsets = EdgeInsets(
            top: PlumeMetrics.space3,
            leading: PlumeMetrics.space3,
            bottom: PlumeMetrics.space3,
            trailing: PlumeMetrics.space3
        ),
        elevation: Elevation = .card,
        accentBarColor: Color? = nil,
        tint: Color? = nil,
        borderColor: Color? = nil,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.cornerRadius = cornerRadius
        self.padding = padding
        self.elevation = elevation
        self.accentBarColor = accentBarColor
        self.tint = tint
        self.borderColor = borderColor
        self.content = content
    }
    package var body: some View {
        let shape = PlumeMetrics.roundedShape(cornerRadius)
        let effectivePadding = EdgeInsets(
            top: padding.top,
            leading: padding.leading + (accentBarColor != nil ? 9 : 0),
            bottom: padding.bottom,
            trailing: padding.trailing
        )
        let baseContent = content()
            .padding(effectivePadding)
            .overlay(alignment: .leading) {
                if let accentBarColor {
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .fill(accentBarColor)
                        .frame(width: 3)
                        .padding(.vertical, PlumeMetrics.space2)
                        .padding(.leading, PlumeMetrics.space2)
                }
            }

        let cardFillColor: Color = switch elevation {
        case .floating:
            palette.surfaceFloating
        case .card:
            palette.isDark ? palette.surfaceCard : palette.surfaceCardElevated
        case .flat:
            palette.surfaceCard
        }

        let styled = baseContent
            .background {
                ZStack {
                    if reduceTransparency {
                        shape.fill(cardFillColor)
                    } else {
                        shape.fill(elevation == .floating ? AnyShapeStyle(.ultraThickMaterial) : AnyShapeStyle(.regularMaterial))
                        shape.fill(
                            cardFillColor
                                .opacity(palette.isDark ? 0.78 : 0.88)
                        )
                    }
                    if let tint {
                        shape.fill(tint.opacity(palette.isDark ? 0.11 : 0.065))
                    }
                }
            }
            .clipShape(shape)
            .overlay {
                if let borderColor {
                    shape.strokeBorder(borderColor, lineWidth: 1)
                } else if palette.isDark {
                    shape.strokeBorder(palette.specularRimGradient, lineWidth: 1)
                } else {
                    shape.strokeBorder(
                        (palette.increasedContrast || elevation == .floating)
                            ? palette.borderStrong
                            : palette.borderSubtle,
                        lineWidth: 1
                    )
                }
            }

        switch elevation {
        case .flat:
            styled
        case .card:
            styled.plumeShadow(palette.shadowContact)
        case .floating:
            styled.plumeShadow(palette.shadowFloating)
        }
    }
}

// MARK: - Monospaced Shortcut Keycap Badge

/// Tactile monospaced keycap pill for keyboard shortcuts (`⌘K`, `⌘N`, `⇧⌘N`, `⏎`).
package struct PlumeKeycapBadge: View {
    package let text: String
    package var prominent: Bool = false

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    private var palette: PlumePalette {
        PlumePalette.resolve(
            colorScheme: colorScheme,
            reduceTransparency: reduceTransparency,
            contrast: contrast
        )
    }


    package init(
        text: String,
        prominent: Bool = false
    ) {
        self.text = text
        self.prominent = prominent
    }
    package var body: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1)
        Text(text)
            .plumeFont(PlumeTypography.keycap)
            .lineLimit(1)
            .allowsTightening(false)
            .fixedSize(horizontal: true, vertical: true)
            .foregroundStyle(prominent ? palette.accentPrimary : palette.inkPrimary)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .frame(minWidth: 20)
            .background(
                shape.fill(
                    prominent
                        ? palette.accentPrimarySoft
                        : (palette.isDark ? palette.surfaceSubtle : palette.surfaceCardElevated)
                )
            )
            .overlay(
                shape.strokeBorder(
                    prominent
                        ? palette.accentPrimary.opacity(palette.isDark ? 0.36 : 0.28)
                        : palette.borderStrong.opacity(palette.isDark ? 0.75 : 0.60),
                    lineWidth: 1
                )
            )
            .fixedSize()
    }
}

// MARK: - Calendar Recency Date-Group Divider

/// Subtle calendar recency separator for message list sections (`Today`, `Yesterday`, `This Week`, `Earlier`).
package struct PlumeDateDivider: View {
    package let title: String
    package var count: Int? = nil
    package var systemImage: String? = nil

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    package init(title: String, count: Int? = nil, systemImage: String? = nil) {
        self.title = title
        self.count = count
        self.systemImage = systemImage
    }

    package init(group: MessageDateGroup, localeCode: String, count: Int? = nil) {
        self.title = group.localizedTitle(localeCode: localeCode)
        self.count = count
        self.systemImage = group == .pinned ? "pin.fill" : nil
    }

    private var palette: PlumePalette {
        PlumePalette.resolve(
            colorScheme: colorScheme,
            reduceTransparency: reduceTransparency,
            contrast: contrast
        )
    }

    package var body: some View {
        HStack(spacing: PlumeMetrics.space2) {
            HStack(spacing: 4) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(palette.accentPrimary)
                }
                Text(title)
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(systemImage != nil ? palette.accentPrimary : palette.inkTertiary)
                    .textCase(nil)
            }

            if let count, count > 0 {
                Text("\(count)")
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary.opacity(0.8))
            }

            Rectangle()
                .fill(palette.borderSubtle)
                .frame(height: 1)
        }
        .padding(.vertical, PlumeMetrics.space1)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Refined Monogram Avatar Badge

/// Soft gradient monogram badge with subtle 1px inner border, supporting squircle or circle geometry.
package struct PlumeAvatarBadge: View {
    package enum BadgeShape {
        case squircle
        case circle
    }

    package let text: String
    package let color: Color
    package var size: CGFloat = 32
    package var shape: BadgeShape = .squircle

    @Environment(\.colorScheme) private var colorScheme

    package init(name: String, color: Color? = nil, size: CGFloat = 32, shape: BadgeShape = .squircle) {
        self.text = initials(for: name)
        self.color = color ?? deterministicAvatarColor(for: name)
        self.size = size
        self.shape = shape
    }

    package init(monogram: String, color: Color, size: CGFloat = 32, shape: BadgeShape = .squircle) {
        self.text = monogram
        self.color = color
        self.size = size
        self.shape = shape
    }

    private var cornerRadius: CGFloat {
        switch shape {
        case .squircle: max(6, round(size * 0.28))
        case .circle: size / 2
        }
    }

    package var body: some View {
        let isDark = colorScheme == .dark
        let badgeShape = PlumeMetrics.roundedShape(cornerRadius)
        let fontSize = max(9, round(size * 0.39))

        ZStack {
            badgeShape
                .fill(
                    LinearGradient(
                        colors: [
                            color.opacity(isDark ? 0.34 : 0.22),
                            color.opacity(isDark ? 0.20 : 0.12),
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )

            Text(text)
                .font(.system(size: fontSize, weight: .semibold, design: .rounded))
                .foregroundStyle(isDark ? color.opacity(0.95) : color)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(width: size, height: size)
        .overlay(
            badgeShape.strokeBorder(
                color.opacity(isDark ? 0.34 : 0.24),
                lineWidth: 1
            )
        )
        .accessibilityHidden(true)
    }
}

/// Official provider icon badge with adaptive dark/light hairline border and automatic fallback to SF Symbol or monogram.
package struct PlumeAccountIconBadge: View {
    @MainActor
    private static var iconCache: [String: NSImage] = [:]

    @MainActor
    private static func iconImage(for presetId: String?) -> NSImage? {
        guard let presetId else { return nil }
        if let cached = iconCache[presetId] {
            return cached
        }
        guard let url = AccountOnboardingHelper.providerIconURL(for: presetId),
              let image = NSImage(contentsOf: url) else {
            return nil
        }
        iconCache[presetId] = image
        return image
    }

    package let presetId: String?
    package let fallbackMonogram: String?
    package let fallbackSymbol: String?
    package let fallbackColor: Color
    package var size: CGFloat = 32
    package var quiet: Bool = false

    @Environment(\.colorScheme) private var colorScheme

    package init(account: AccountInfo, presets: [ProviderPreset], size: CGFloat = 32, quiet: Bool = false) {
        self.presetId = AccountOnboardingHelper.providerPresetId(
            forEmail: account.email.address,
            protocolType: account.protocolType,
            in: presets
        )
        self.fallbackMonogram = account.displayName
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .first
            .map { String($0).uppercased() } ?? "@"
        self.fallbackSymbol = nil
        self.fallbackColor = account.color.swiftUIColor
        self.size = size
        self.quiet = quiet
    }

    package init(profile: ProviderUIProfile, tint: Color, size: CGFloat = 34, quiet: Bool = false) {
        self.presetId = profile.id
        self.fallbackMonogram = profile.shortBadgeText
        self.fallbackSymbol = profile.symbolName
        self.fallbackColor = tint
        self.size = size
        self.quiet = quiet
    }

    package var body: some View {
        let isDark = colorScheme == .dark
        let cornerRadius = max(5.5, round(size * 0.27))
        let shape = PlumeMetrics.roundedShape(cornerRadius)

        Group {
            if let icon = Self.iconImage(for: presetId) {
                Image(nsImage: icon)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fill)
                    .frame(width: size, height: size)
                    .opacity(quiet && isDark ? 0.94 : 1.0)
                    .clipShape(shape)
                    .overlay(
                        shape.strokeBorder(
                            isDark ? Color.white.opacity(quiet ? 0.12 : 0.14) : Color.black.opacity(0.10),
                            lineWidth: 0.75
                        )
                    )
                    .shadow(
                        color: Color.black.opacity(quiet ? (isDark ? 0.16 : 0.05) : (isDark ? 0.28 : 0.08)),
                        radius: quiet ? 1 : 2,
                        x: 0,
                        y: quiet ? 0.5 : 1
                    )
            } else if let sym = fallbackSymbol {
                ZStack {
                    shape.fill(
                        LinearGradient(
                            colors: [
                                fallbackColor.opacity(isDark ? 0.34 : 0.22),
                                fallbackColor.opacity(isDark ? 0.18 : 0.11),
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    shape.strokeBorder(fallbackColor.opacity(isDark ? 0.38 : 0.28), lineWidth: 1)
                    Image(systemName: sym)
                        .font(.system(size: size * 0.44, weight: .semibold))
                        .foregroundStyle(isDark ? fallbackColor.opacity(0.96) : fallbackColor)
                }
                .frame(width: size, height: size)
            } else {
                PlumeAvatarBadge(
                    monogram: fallbackMonogram ?? "@",
                    color: fallbackColor,
                    size: size,
                    shape: .squircle
                )
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Frosted Floating Bar (Toasts, Bulk Actions, Compose Footer)

/// Frosted floating container with dark-mode specular top rim, Reduce Transparency fallback, and elevation shadow.
package struct PlumeFloatingBar<Content: View>: View {
    package enum BarShape {
        case capsule
        case rounded(CGFloat)
    }

    package var shape: BarShape = .capsule
    package var borderColor: Color? = nil
    package var horizontalPadding: CGFloat = PlumeMetrics.space4
    package var verticalPadding: CGFloat = PlumeMetrics.space2 + 2
    @ViewBuilder package var content: () -> Content

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    private var palette: PlumePalette {
        PlumePalette.resolve(
            colorScheme: colorScheme,
            reduceTransparency: reduceTransparency,
            contrast: contrast
        )
    }


    package init(
        shape: BarShape = .capsule,
        borderColor: Color? = nil,
        horizontalPadding: CGFloat = PlumeMetrics.space4,
        verticalPadding: CGFloat = PlumeMetrics.space2 + 2,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.shape = shape
        self.borderColor = borderColor
        self.horizontalPadding = horizontalPadding
        self.verticalPadding = verticalPadding
        self.content = content
    }
    package var body: some View {
        let radius: CGFloat = switch shape {
        case .capsule: PlumeMetrics.radiusPill
        case .rounded(let r): r
        }
        let barShape = PlumeMetrics.roundedShape(radius)

        content()
            .padding(.horizontal, horizontalPadding)
            .padding(.vertical, verticalPadding)
            .background {
                ZStack {
                    if reduceTransparency {
                        barShape.fill(palette.surfaceFloating)
                    } else {
                        barShape.fill(.ultraThickMaterial)
                        barShape.fill(palette.surfaceFloating.opacity(palette.isDark ? 0.68 : 0.72))
                    }
                }
            }
            .clipShape(barShape)
            .overlay {
                if let borderColor {
                    barShape.strokeBorder(borderColor, lineWidth: 1)
                } else if palette.isDark {
                    barShape.strokeBorder(palette.specularRimGradient, lineWidth: 1)
                } else {
                    barShape.strokeBorder(
                        palette.increasedContrast ? palette.borderStrong : palette.borderSubtle,
                        lineWidth: 1
                    )
                }
            }
            .plumeShadow(palette.shadowFloating)
    }
}
