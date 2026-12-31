import AppKit
import PlumeModels
import SwiftUI

// MARK: - Pointer-Down Tactile Press Style

/// Instant pointer-down tactile feedback (`scale(0.97)`) respecting Reduce Motion.
struct PlumePressButtonStyle: ButtonStyle {
    var pressedScale: CGFloat = 0.97
    var pressedOpacity: Double = 0.92

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? pressedScale : 1.0)
            .opacity(configuration.isPressed ? pressedOpacity : 1.0)
            .animation(reduceMotion ? PlumeMotion.reducedMotionCrossfade : PlumeMotion.press, value: configuration.isPressed)
    }
}

// MARK: - Borderless Hover-Pill Icon Button

/// Refined borderless icon button with hover pill, active tint, destructive tone, and tactile press.
struct PlumeIconButton: View {
    let systemImage: String
    var label: String? = nil
    var isActive: Bool = false
    var activeTint: Color? = nil
    var isDestructive: Bool = false
    var isDisabled: Bool = false
    var size: CGFloat = PlumeMetrics.iconButtonSize
    var iconSize: CGFloat = 13
    var helpText: String? = nil
    var accessibilityLabelText: String? = nil
    let action: () -> Void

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

    var body: some View {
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
struct PlumeGlassCard<Content: View>: View {
    enum Elevation {
        case flat
        case card
        case floating
    }

    var cornerRadius: CGFloat = PlumeMetrics.radiusMd
    var padding: EdgeInsets = EdgeInsets(
        top: PlumeMetrics.space3,
        leading: PlumeMetrics.space3,
        bottom: PlumeMetrics.space3,
        trailing: PlumeMetrics.space3
    )
    var elevation: Elevation = .card
    var accentBarColor: Color? = nil
    var tint: Color? = nil
    var borderColor: Color? = nil
    @ViewBuilder var content: () -> Content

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

    var body: some View {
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
struct PlumeKeycapBadge: View {
    let text: String
    var prominent: Bool = false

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

    var body: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1)
        Text(text)
            .plumeFont(PlumeTypography.keycap)
            .foregroundStyle(prominent ? palette.accentPrimary : palette.inkSecondary)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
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
    }
}

// MARK: - Calendar Recency Date-Group Divider

/// Subtle calendar recency separator for message list sections (`Today`, `Yesterday`, `This Week`, `Earlier`).
struct PlumeDateDivider: View {
    let title: String
    var count: Int? = nil
    var systemImage: String? = nil

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    init(title: String, count: Int? = nil, systemImage: String? = nil) {
        self.title = title
        self.count = count
        self.systemImage = systemImage
    }

    init(group: MessageDateGroup, localeCode: String, count: Int? = nil) {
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

    var body: some View {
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
struct PlumeAvatarBadge: View {
    enum BadgeShape {
        case squircle
        case circle
    }

    let text: String
    let color: Color
    var size: CGFloat = 32
    var shape: BadgeShape = .squircle

    @Environment(\.colorScheme) private var colorScheme

    init(name: String, color: Color? = nil, size: CGFloat = 32, shape: BadgeShape = .squircle) {
        self.text = initials(for: name)
        self.color = color ?? deterministicAvatarColor(for: name)
        self.size = size
        self.shape = shape
    }

    init(monogram: String, color: Color, size: CGFloat = 32, shape: BadgeShape = .squircle) {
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

    var body: some View {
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
struct PlumeAccountIconBadge: View {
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

    let presetId: String?
    let fallbackMonogram: String?
    let fallbackSymbol: String?
    let fallbackColor: Color
    var size: CGFloat = 32
    var quiet: Bool = false

    @Environment(\.colorScheme) private var colorScheme

    init(account: AccountInfo, presets: [ProviderPreset], size: CGFloat = 32, quiet: Bool = false) {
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

    init(profile: ProviderUIProfile, tint: Color, size: CGFloat = 34, quiet: Bool = false) {
        self.presetId = profile.id
        self.fallbackMonogram = profile.shortBadgeText
        self.fallbackSymbol = profile.symbolName
        self.fallbackColor = tint
        self.size = size
        self.quiet = quiet
    }

    var body: some View {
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
struct PlumeFloatingBar<Content: View>: View {
    enum BarShape {
        case capsule
        case rounded(CGFloat)
    }

    var shape: BarShape = .capsule
    var borderColor: Color? = nil
    var horizontalPadding: CGFloat = PlumeMetrics.space4
    var verticalPadding: CGFloat = PlumeMetrics.space2 + 2
    @ViewBuilder var content: () -> Content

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

    var body: some View {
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
