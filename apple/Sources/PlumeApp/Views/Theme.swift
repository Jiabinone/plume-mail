import PlumeModels
import SwiftUI

extension AccountColor {
    var swiftUIColor: Color {
        switch self {
        case .blue: Color(red: 0.04, green: 0.52, blue: 1.0)
        case .indigo: Color(red: 0.35, green: 0.34, blue: 0.84)
        case .purple: Color(red: 0.69, green: 0.32, blue: 0.87)
        case .pink: Color(red: 1.0, green: 0.18, blue: 0.33)
        case .orange: Color(red: 1.0, green: 0.58, blue: 0.0)
        case .amber: Color(red: 0.96, green: 0.65, blue: 0.0)
        case .green: Color(red: 0.19, green: 0.82, blue: 0.35)
        case .teal: Color(red: 0.19, green: 0.69, blue: 0.78)
        }
    }
}

enum PlumeMotion {
    static let standard = Animation.spring(response: 0.32, dampingFraction: 1.0)
    static let snappy = Animation.spring(response: 0.24, dampingFraction: 0.94)
}

func relativeTimeString(for date: Date, localeCode: String) -> String {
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

func deterministicAvatarColor(for seed: String) -> Color {
    let palette: [Color] = [
        .blue, .indigo, .purple, .teal, .mint, .orange, .pink, .cyan
    ]
    let hash = seed.unicodeScalars.reduce(0) { ($0 &* 31) &+ Int($1.value) }
    return palette[abs(hash) % palette.count]
}

func initials(for name: String) -> String {
    let parts = name.split(separator: " ").prefix(2)
    if parts.count >= 2 {
        return parts.compactMap { $0.first.map(String.init) }.joined().uppercased()
    }
    return String(name.prefix(2)).uppercased()
}
