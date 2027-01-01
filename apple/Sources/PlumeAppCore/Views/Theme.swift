import AppKit
import PlumeModels
import SwiftUI

// MARK: - AppAppearance & AccountColor Bridges (Source-Compatible)

package extension AppAppearance {
    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }

    var nsAppearance: NSAppearance? {
        switch self {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }
}

package extension AccountColor {
    var swiftUIColor: Color {
        switch self {
        case .blue: Color(red: 0.23, green: 0.42, blue: 0.91)
        case .indigo: Color(red: 0.38, green: 0.36, blue: 0.88)
        case .purple: Color(red: 0.63, green: 0.34, blue: 0.86)
        case .pink: Color(red: 0.90, green: 0.26, blue: 0.45)
        case .orange: Color(red: 0.91, green: 0.50, blue: 0.14)
        case .amber: Color(red: 0.85, green: 0.60, blue: 0.10)
        case .green: Color(red: 0.16, green: 0.68, blue: 0.39)
        case .teal: Color(red: 0.11, green: 0.62, blue: 0.67)
        }
    }
}

// MARK: - Shadow Recipe

package struct PlumeShadow: Sendable {
    package let color: Color
    package let radius: CGFloat
    package let x: CGFloat
    package let y: CGFloat

    package init(
        color: Color,
        radius: CGFloat,
        x: CGFloat,
        y: CGFloat
    ) {
        self.color = color
        self.radius = radius
        self.x = x
        self.y = y
    }
}

package extension View {
    func plumeShadow(_ shadow: PlumeShadow) -> some View {
        self.shadow(color: shadow.color, radius: shadow.radius, x: shadow.x, y: shadow.y)
    }
}

// MARK: - Plume Atelier Color & Surface Elevation Palette

/// Centralized semantic surface, ink, border, accent, and shadow tokens for Plume Atelier.
/// - Light Mode: "Warm Alabaster & Ink" (calm paper hierarchy without harsh glare)
/// - Dark Mode: "3-Tier Obsidian Studio" (`canvasSidebar` < `canvasList` < `canvasDetail` < `surfaceCard` < `surfaceFloating`)
package struct PlumePalette: Sendable {
    package let isDark: Bool
    package let reduceTransparency: Bool
    package let increasedContrast: Bool

    // 3-Tier Surface Hierarchy
    package let canvasSidebar: Color
    package let canvasList: Color
    package let canvasDetail: Color
    package let surfaceCard: Color
    package let surfaceCardElevated: Color
    package let surfaceFloating: Color
    package let surfaceSubtle: Color
    package let surfaceHover: Color
    package let surfaceSelection: Color
    package let surfaceSelectionBorder: Color

    // Ink / Foreground Hierarchy
    package let inkPrimary: Color
    package let inkSecondary: Color
    package let inkTertiary: Color
    package let inkOnAccent: Color

    // Hairline Borders & Specular Highlights
    package let borderSubtle: Color
    package let borderStrong: Color
    package let borderSpecular: Color
    package let borderSpecularBottom: Color

    // Signature Plume Cobalt-Indigo & Semantic Tones
    package let accentPrimary: Color
    package let accentPrimarySoft: Color
    package let accentOtp: Color
    package let accentOtpSoft: Color
    package let accentStar: Color
    package let accentStarSoft: Color
    package let accentAi: Color
    package let accentAiSoft: Color
    package let accentSuccess: Color
    package let accentSuccessSoft: Color
    package let accentWarning: Color
    package let accentWarningSoft: Color
    package let accentDanger: Color
    package let accentDangerSoft: Color

    // Calibrated Elevation Shadows
    package let shadowContact: PlumeShadow
    package let shadowAmbient: PlumeShadow
    package let shadowFloating: PlumeShadow

    /// Top-catching specular rim highlight for cards and floating glass panels.
    package var specularRimGradient: LinearGradient {
        LinearGradient(
            colors: [borderSpecular, borderSpecularBottom],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    package static let light = resolve(colorScheme: .light)
    package static let dark = resolve(colorScheme: .dark)


    package init(
        isDark: Bool,
        reduceTransparency: Bool,
        increasedContrast: Bool,
        canvasSidebar: Color,
        canvasList: Color,
        canvasDetail: Color,
        surfaceCard: Color,
        surfaceCardElevated: Color,
        surfaceFloating: Color,
        surfaceSubtle: Color,
        surfaceHover: Color,
        surfaceSelection: Color,
        surfaceSelectionBorder: Color,
        inkPrimary: Color,
        inkSecondary: Color,
        inkTertiary: Color,
        inkOnAccent: Color,
        borderSubtle: Color,
        borderStrong: Color,
        borderSpecular: Color,
        borderSpecularBottom: Color,
        accentPrimary: Color,
        accentPrimarySoft: Color,
        accentOtp: Color,
        accentOtpSoft: Color,
        accentStar: Color,
        accentStarSoft: Color,
        accentAi: Color,
        accentAiSoft: Color,
        accentSuccess: Color,
        accentSuccessSoft: Color,
        accentWarning: Color,
        accentWarningSoft: Color,
        accentDanger: Color,
        accentDangerSoft: Color,
        shadowContact: PlumeShadow,
        shadowAmbient: PlumeShadow,
        shadowFloating: PlumeShadow
    ) {
        self.isDark = isDark
        self.reduceTransparency = reduceTransparency
        self.increasedContrast = increasedContrast
        self.canvasSidebar = canvasSidebar
        self.canvasList = canvasList
        self.canvasDetail = canvasDetail
        self.surfaceCard = surfaceCard
        self.surfaceCardElevated = surfaceCardElevated
        self.surfaceFloating = surfaceFloating
        self.surfaceSubtle = surfaceSubtle
        self.surfaceHover = surfaceHover
        self.surfaceSelection = surfaceSelection
        self.surfaceSelectionBorder = surfaceSelectionBorder
        self.inkPrimary = inkPrimary
        self.inkSecondary = inkSecondary
        self.inkTertiary = inkTertiary
        self.inkOnAccent = inkOnAccent
        self.borderSubtle = borderSubtle
        self.borderStrong = borderStrong
        self.borderSpecular = borderSpecular
        self.borderSpecularBottom = borderSpecularBottom
        self.accentPrimary = accentPrimary
        self.accentPrimarySoft = accentPrimarySoft
        self.accentOtp = accentOtp
        self.accentOtpSoft = accentOtpSoft
        self.accentStar = accentStar
        self.accentStarSoft = accentStarSoft
        self.accentAi = accentAi
        self.accentAiSoft = accentAiSoft
        self.accentSuccess = accentSuccess
        self.accentSuccessSoft = accentSuccessSoft
        self.accentWarning = accentWarning
        self.accentWarningSoft = accentWarningSoft
        self.accentDanger = accentDanger
        self.accentDangerSoft = accentDangerSoft
        self.shadowContact = shadowContact
        self.shadowAmbient = shadowAmbient
        self.shadowFloating = shadowFloating
    }
    package static func resolve(
        colorScheme: ColorScheme,
        reduceTransparency: Bool = false,
        contrast: ColorSchemeContrast = .standard
    ) -> PlumePalette {
        let isDark = colorScheme == .dark
        let highContrast = contrast == .increased

        if isDark {
            // 3-Tier Obsidian Studio (Dark)
            let accent = highContrast
                ? Color(red: 0.522, green: 0.627, blue: 1.000) // #85A0FF
                : Color(red: 0.420, green: 0.541, blue: 1.000) // #6B8AFF
            let otp = Color(red: 0.176, green: 0.831, blue: 0.749)     // #2DD4BF
            let star = Color(red: 0.984, green: 0.749, blue: 0.141)    // #FBBF24
            let ai = Color(red: 0.655, green: 0.545, blue: 0.980)      // #A78BFA
            let success = Color(red: 0.204, green: 0.827, blue: 0.600) // #34D399
            let warning = Color(red: 0.984, green: 0.573, blue: 0.235) // #FB923C
            let danger = Color(red: 0.973, green: 0.443, blue: 0.443)  // #F87171

            let sidebarSolid = Color(red: 0.067, green: 0.071, blue: 0.086)   // #111216 (Tier 0)
            let sidebarGlass = Color(red: 0.075, green: 0.080, blue: 0.098).opacity(0.76)
            let floatingSolid = Color(red: 0.145, green: 0.161, blue: 0.204)  // #252934 (Tier 4)
            let floatingGlass = Color(red: 0.149, green: 0.165, blue: 0.208).opacity(0.84)

            return PlumePalette(
                isDark: true,
                reduceTransparency: reduceTransparency,
                increasedContrast: highContrast,
                canvasSidebar: reduceTransparency ? sidebarSolid : sidebarGlass,
                canvasList: Color(red: 0.082, green: 0.090, blue: 0.110),           // #15171C (Tier 1)
                canvasDetail: Color(red: 0.102, green: 0.110, blue: 0.137),         // #1A1C23 (Tier 2)
                surfaceCard: Color(red: 0.129, green: 0.141, blue: 0.176),          // #21242D (Tier 3)
                surfaceCardElevated: Color(red: 0.153, green: 0.169, blue: 0.212),  // #272B36
                surfaceFloating: reduceTransparency ? floatingSolid : floatingGlass,
                surfaceSubtle: Color.white.opacity(highContrast ? 0.11 : 0.06),
                surfaceHover: Color.white.opacity(highContrast ? 0.13 : 0.075),
                surfaceSelection: accent.opacity(highContrast ? 0.28 : 0.19),
                surfaceSelectionBorder: accent.opacity(highContrast ? 0.58 : 0.34),
                inkPrimary: Color(red: 0.949, green: 0.953, blue: 0.969),           // #F2F3F7
                inkSecondary: highContrast
                    ? Color(red: 0.761, green: 0.780, blue: 0.839)                  // #C2C7D6
                    : Color(red: 0.631, green: 0.651, blue: 0.710),                 // #A1A6B5
                inkTertiary: highContrast
                    ? Color(red: 0.635, green: 0.659, blue: 0.729)                  // #A2A8BA
                    : Color(red: 0.525, green: 0.549, blue: 0.624),                 // #868C9F
                inkOnAccent: Color.white,
                borderSubtle: Color.white.opacity(highContrast ? 0.24 : 0.085),
                borderStrong: Color.white.opacity(highContrast ? 0.38 : 0.15),
                borderSpecular: Color.white.opacity(highContrast ? 0.30 : 0.18),
                borderSpecularBottom: Color.white.opacity(highContrast ? 0.14 : 0.05),
                accentPrimary: accent,
                accentPrimarySoft: accent.opacity(highContrast ? 0.26 : 0.18),
                accentOtp: otp,
                accentOtpSoft: otp.opacity(highContrast ? 0.24 : 0.15),
                accentStar: star,
                accentStarSoft: star.opacity(highContrast ? 0.24 : 0.16),
                accentAi: ai,
                accentAiSoft: ai.opacity(highContrast ? 0.24 : 0.16),
                accentSuccess: success,
                accentSuccessSoft: success.opacity(highContrast ? 0.24 : 0.15),
                accentWarning: warning,
                accentWarningSoft: warning.opacity(highContrast ? 0.24 : 0.16),
                accentDanger: danger,
                accentDangerSoft: danger.opacity(highContrast ? 0.25 : 0.17),
                shadowContact: PlumeShadow(color: .black.opacity(0.32), radius: 2, x: 0, y: 1),
                shadowAmbient: PlumeShadow(color: .black.opacity(0.36), radius: 12, x: 0, y: 5),
                shadowFloating: PlumeShadow(color: .black.opacity(0.48), radius: 22, x: 0, y: 10)
            )
        } else {
            // Warm Alabaster & Ink (Light)
            let accent = highContrast
                ? Color(red: 0.157, green: 0.267, blue: 0.722) // #2844B8
                : Color(red: 0.231, green: 0.357, blue: 0.859) // #3B5BDB
            let otp = Color(red: 0.051, green: 0.541, blue: 0.482)     // #0D8A7B
            let star = Color(red: 0.831, green: 0.541, blue: 0.024)    // #D48A06
            let ai = Color(red: 0.424, green: 0.298, blue: 0.902)      // #6C4CE6
            let success = Color(red: 0.082, green: 0.502, blue: 0.239) // #15803D
            let warning = Color(red: 0.761, green: 0.427, blue: 0.039) // #C26D0A
            let danger = Color(red: 0.800, green: 0.180, blue: 0.227)  // #CC2E3A

            let sidebarSolid = Color(red: 0.937, green: 0.933, blue: 0.914)   // #EFECE9
            let sidebarGlass = Color(red: 0.941, green: 0.937, blue: 0.918).opacity(0.76)
            let floatingSolid = Color(red: 0.996, green: 0.995, blue: 0.992)  // #FEFDFD
            let floatingGlass = Color(red: 0.996, green: 0.994, blue: 0.988).opacity(0.92)
            let neutralInk = Color(red: 0.102, green: 0.110, blue: 0.137)

            return PlumePalette(
                isDark: false,
                reduceTransparency: reduceTransparency,
                increasedContrast: highContrast,
                canvasSidebar: reduceTransparency ? sidebarSolid : sidebarGlass,
                canvasList: Color(red: 0.957, green: 0.953, blue: 0.937),           // #F4F3EF (Warm Alabaster Tier 1)
                canvasDetail: Color.white,                                           // #FFFFFF (Crisp Paper Tier 2)
                surfaceCard: Color(red: 0.988, green: 0.986, blue: 0.980),          // #FCFBFA
                surfaceCardElevated: Color.white,
                surfaceFloating: reduceTransparency ? floatingSolid : floatingGlass,
                surfaceSubtle: neutralInk.opacity(highContrast ? 0.09 : 0.048),
                surfaceHover: neutralInk.opacity(highContrast ? 0.11 : 0.058),
                surfaceSelection: accent.opacity(highContrast ? 0.18 : 0.115),
                surfaceSelectionBorder: accent.opacity(highContrast ? 0.42 : 0.22),
                inkPrimary: Color(red: 0.086, green: 0.090, blue: 0.110),           // #16171C
                inkSecondary: highContrast
                    ? Color(red: 0.212, green: 0.220, blue: 0.259)                  // #363842
                    : Color(red: 0.322, green: 0.333, blue: 0.376),                 // #525560
                inkTertiary: highContrast
                    ? Color(red: 0.333, green: 0.345, blue: 0.388)                  // #555863
                    : Color(red: 0.490, green: 0.502, blue: 0.549),                 // #7D808C
                inkOnAccent: Color.white,
                borderSubtle: neutralInk.opacity(highContrast ? 0.24 : 0.085),
                borderStrong: neutralInk.opacity(highContrast ? 0.38 : 0.155),
                borderSpecular: Color.white.opacity(highContrast ? 0.95 : 0.85),
                borderSpecularBottom: neutralInk.opacity(highContrast ? 0.22 : 0.09),
                accentPrimary: accent,
                accentPrimarySoft: accent.opacity(highContrast ? 0.18 : 0.115),
                accentOtp: otp,
                accentOtpSoft: otp.opacity(highContrast ? 0.18 : 0.11),
                accentStar: star,
                accentStarSoft: star.opacity(highContrast ? 0.20 : 0.12),
                accentAi: ai,
                accentAiSoft: ai.opacity(highContrast ? 0.18 : 0.11),
                accentSuccess: success,
                accentSuccessSoft: success.opacity(highContrast ? 0.18 : 0.11),
                accentWarning: warning,
                accentWarningSoft: warning.opacity(highContrast ? 0.18 : 0.12),
                accentDanger: danger,
                accentDangerSoft: danger.opacity(highContrast ? 0.18 : 0.11),
                shadowContact: PlumeShadow(color: neutralInk.opacity(0.06), radius: 2, x: 0, y: 1),
                shadowAmbient: PlumeShadow(color: neutralInk.opacity(0.08), radius: 10, x: 0, y: 4),
                shadowFloating: PlumeShadow(color: neutralInk.opacity(0.14), radius: 20, x: 0, y: 8)
            )
        }
    }
}

// MARK: - Environment Propagation

private struct PlumePaletteKey: EnvironmentKey {
    static let defaultValue: PlumePalette = .light
}

package extension EnvironmentValues {
    var plumePalette: PlumePalette {
        get { self[PlumePaletteKey.self] }
        set { self[PlumePaletteKey.self] = newValue }
    }
}

package struct PlumeThemeScopeModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast


    package init() {}
    package func body(content: Content) -> some View {
        let palette = PlumePalette.resolve(
            colorScheme: colorScheme,
            reduceTransparency: reduceTransparency,
            contrast: contrast
        )
        content
            .environment(\.plumePalette, palette)
            .tint(palette.accentPrimary)
    }
}

package extension View {
    /// Injects a reactive `PlumePalette` into the view subtree, adapting automatically
    /// to Light/Dark appearance, Reduce Transparency, and Increase Contrast.
    func plumeThemeScope() -> some View {
        modifier(PlumeThemeScopeModifier())
    }
}

// MARK: - Optical Typography Scale

package struct PlumeTextStyle: Sendable {
    package let font: Font
    package let tracking: CGFloat
    package let lineSpacing: CGFloat

    package init(font: Font, tracking: CGFloat = 0, lineSpacing: CGFloat = 0) {
        self.font = font
        self.tracking = tracking
        self.lineSpacing = lineSpacing
    }
}

/// Optical SF Pro / PingFang SC typography pairings with size-specific tracking and tabular numerals.
package enum PlumeTypography {
    package static let detailSubject = PlumeTextStyle(
        font: .system(size: 20, weight: .semibold, design: .default),
        tracking: -0.30,
        lineSpacing: 3
    )
    package static let windowTitle = PlumeTextStyle(
        font: .system(size: 16, weight: .semibold, design: .default),
        tracking: -0.20,
        lineSpacing: 2
    )
    package static let cardTitle = PlumeTextStyle(
        font: .system(size: 13.5, weight: .semibold, design: .default),
        tracking: -0.10,
        lineSpacing: 2
    )
    package static let rowSenderUnread = PlumeTextStyle(
        font: .system(size: 13, weight: .semibold, design: .default),
        tracking: -0.08
    )
    package static let rowSenderRead = PlumeTextStyle(
        font: .system(size: 13, weight: .medium, design: .default),
        tracking: -0.08
    )
    package static let rowSubjectUnread = PlumeTextStyle(
        font: .system(size: 12.5, weight: .medium, design: .default),
        tracking: -0.05
    )
    package static let rowSubjectRead = PlumeTextStyle(
        font: .system(size: 12.5, weight: .regular, design: .default),
        tracking: -0.05
    )
    package static let rowSnippet = PlumeTextStyle(
        font: .system(size: 12, weight: .regular, design: .default),
        tracking: 0,
        lineSpacing: 1.5
    )
    package static let body = PlumeTextStyle(
        font: .system(size: 13, weight: .regular, design: .default),
        tracking: 0,
        lineSpacing: 3
    )
    package static let callout = PlumeTextStyle(
        font: .system(size: 12.5, weight: .regular, design: .default),
        tracking: 0,
        lineSpacing: 2
    )
    package static let caption = PlumeTextStyle(
        font: .system(size: 11.5, weight: .regular, design: .default),
        tracking: 0.05
    )
    package static let sectionHeader = PlumeTextStyle(
        font: .system(size: 11, weight: .semibold, design: .default),
        tracking: 0.25
    )
    package static let timestamp = PlumeTextStyle(
        font: .system(size: 11, weight: .regular, design: .default).monospacedDigit(),
        tracking: 0
    )
    package static let badgeCount = PlumeTextStyle(
        font: .system(size: 11, weight: .semibold, design: .default).monospacedDigit(),
        tracking: 0
    )
    package static let otpCode = PlumeTextStyle(
        font: .system(size: 22, weight: .bold, design: .monospaced),
        tracking: 2.4
    )
    package static let otpPill = PlumeTextStyle(
        font: .system(size: 11.5, weight: .bold, design: .monospaced),
        tracking: 0.8
    )
    package static let keycap = PlumeTextStyle(
        font: .system(size: 10.5, weight: .medium, design: .monospaced),
        tracking: 0.2
    )
}

package extension View {
    func plumeFont(_ style: PlumeTextStyle) -> some View {
        self
            .font(style.font)
            .tracking(style.tracking)
            .lineSpacing(style.lineSpacing)
    }
}

// MARK: - Spacing, Radii & Layout Metrics (Strict 4pt Grid)

package enum PlumeMetrics {
    // 4pt Spacing Grid
    package static let space1: CGFloat = 4
    package static let space2: CGFloat = 8
    package static let space3: CGFloat = 12
    package static let space4: CGFloat = 16
    package static let space5: CGFloat = 20
    package static let space6: CGFloat = 24
    package static let space8: CGFloat = 32

    // Continuous Corner Radii
    package static let radiusXs: CGFloat = 4
    package static let radiusSm: CGFloat = 6
    package static let radiusMd: CGFloat = 10
    package static let radiusLg: CGFloat = 14
    package static let radiusPill: CGFloat = 999

    // Standard Control Dimensions
    package static let iconButtonSize: CGFloat = 28
    package static let sidebarRowRadius: CGFloat = 8
    package static let rowVerticalPaddingComfortable: CGFloat = 10
    package static let rowVerticalPaddingCompact: CGFloat = 6

    package static func roundedShape(_ radius: CGFloat) -> RoundedRectangle {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
    }
}

// MARK: - Disciplined Motion & Accessibility Contract

package enum PlumeMotion {
    /// Critically damped micro-reveal spring (hover rails, toasts, quick feedback).
    package static let snappy = Animation.spring(response: 0.22, dampingFraction: 1.0)

    /// Critically damped structural spring (drawers, banners, sync capsules).
    package static let standard = Animation.spring(response: 0.30, dampingFraction: 1.0)

    /// Fast, responsive hover fill/tint transition.
    package static let hover = Animation.easeOut(duration: 0.14)

    /// Pointer-down tactile press scale transition.
    package static let press = Animation.easeOut(duration: 0.11)

    /// Gentle cross-fade substitute when Reduce Motion is enabled.
    package static let reducedMotionCrossfade = Animation.easeOut(duration: 0.16)

    /// Explicit zero-animation contract for high-frequency keyboard-driven actions (`⌘K`, `j`/`k`, arrow selection).
    package static let keyboard: Animation? = nil

    package static func adaptive(_ animation: Animation, reduceMotion: Bool) -> Animation {
        reduceMotion ? reducedMotionCrossfade : animation
    }

    /// Symmetric edge-slide + opacity transition, collapsing to pure opacity under Reduce Motion.
    package static func revealTransition(edge: Edge = .bottom, reduceMotion: Bool) -> AnyTransition {
        if reduceMotion {
            return .opacity
        }
        return .asymmetric(
            insertion: .move(edge: edge).combined(with: .opacity),
            removal: .move(edge: edge).combined(with: .opacity)
        )
    }

    /// Materialized panel transition (`scale(0.96) -> 1.0` + opacity), collapsing to opacity under Reduce Motion.
    package static func scaleRevealTransition(anchor: UnitPoint = .center, reduceMotion: Bool) -> AnyTransition {
        if reduceMotion {
            return .opacity
        }
        return .opacity.combined(with: .scale(scale: 0.96, anchor: anchor))
    }

    /// Executes `body` immediately with animations explicitly disabled when `animation == nil`
    /// (e.g. `PlumeMotion.keyboard`), preventing view-level `.animation(...)` modifiers from animating;
    /// otherwise wraps in `withAnimation` respecting `reduceMotion`.
    package static func perform(_ animation: Animation?, reduceMotion: Bool = false, _ body: () -> Void) {
        guard let animation else {
            var tx = Transaction()
            tx.disablesAnimations = true
            withTransaction(tx, body)
            return
        }
        withAnimation(adaptive(animation, reduceMotion: reduceMotion), body)
    }
}

// MARK: - Formatting & Avatar Helpers (Source-Compatible)

package func relativeTimeString(for date: Date, localeCode: String) -> String {
    let now = Date()
    let diff = now.timeIntervalSince(date)
    if diff < 60 { return L10n.string("time.now", localeCode: localeCode) }
    if diff < 3600 { return L10n.format("time.minutes_ago", localeCode: localeCode, Int64(diff / 60)) }
    let locale = Locale(identifier: localeCode)
    if Calendar.current.isDateInToday(date) {
        return date.formatted(Date.FormatStyle(date: .omitted, time: .shortened, locale: locale))
    }
    if Calendar.current.isDateInYesterday(date) {
        return L10n.string("time.yesterday", localeCode: localeCode)
    }
    return date.formatted(Date.FormatStyle(locale: locale).month(.abbreviated).day())
}

package func deterministicAvatarColor(for seed: String) -> Color {
    let palette: [Color] = [
        Color(red: 0.25, green: 0.44, blue: 0.88), // Cobalt
        Color(red: 0.42, green: 0.36, blue: 0.86), // Indigo
        Color(red: 0.62, green: 0.34, blue: 0.82), // Plum
        Color(red: 0.08, green: 0.60, blue: 0.58), // Jade Teal
        Color(red: 0.16, green: 0.66, blue: 0.44), // Forest Mint
        Color(red: 0.86, green: 0.48, blue: 0.16), // Warm Terracotta
        Color(red: 0.84, green: 0.28, blue: 0.46), // Rose Berry
        Color(red: 0.14, green: 0.56, blue: 0.78), // Cerulean
    ]
    let hash = seed.unicodeScalars.reduce(0) { ($0 &* 31) &+ Int($1.value) }
    return palette[abs(hash) % palette.count]
}

package func initials(for name: String) -> String {
    let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return "?" }
    let parts = trimmed.split(separator: " ").prefix(2)
    if parts.count >= 2 {
        return parts.compactMap { $0.first.map(String.init) }.joined().uppercased()
    }
    return String(trimmed.prefix(2)).uppercased()
}
