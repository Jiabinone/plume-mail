import CoreGraphics
import Foundation
import Testing
import PlumeModels
import PlumeAppCore

// MARK: - ReaderZoom Tests

@Test func readerZoomConstantsAndDefaults() {
    #expect(ReaderZoom.min == 0.85)
    #expect(ReaderZoom.max == 1.40)
    #expect(ReaderZoom.defaultValue == 1.0)
    #expect(ReaderZoom.step == 0.10)
    #expect(ReaderZoom.stops == [0.85, 0.90, 1.00, 1.10, 1.20, 1.30, 1.40])
    #expect(ReaderZoom.userDefaultsKey == "plume.readerZoom")
}

@Test func readerZoomClampGuardsNonFiniteAndRounds() {
    #expect(ReaderZoom.clamp(.nan) == ReaderZoom.defaultValue)
    #expect(ReaderZoom.clamp(.infinity) == ReaderZoom.defaultValue)
    #expect(ReaderZoom.clamp(-.infinity) == ReaderZoom.defaultValue)

    #expect(ReaderZoom.clamp(0.1) == 0.85)
    #expect(ReaderZoom.clamp(0.84) == 0.85)
    #expect(ReaderZoom.clamp(0.85) == 0.85)
    #expect(ReaderZoom.clamp(1.0) == 1.0)
    #expect(ReaderZoom.clamp(1.1000000000000001) == 1.1)
    #expect(ReaderZoom.clamp(1.246) == 1.25)
    #expect(ReaderZoom.clamp(1.40) == 1.4)
    #expect(ReaderZoom.clamp(2.5) == 1.4)
}

@Test func readerZoomStepPrecisionWithoutDrift() {
    var zoom = ReaderZoom.defaultValue
    zoom = ReaderZoom.stepUp(zoom)
    #expect(zoom == 1.1)
    zoom = ReaderZoom.stepUp(zoom)
    #expect(zoom == 1.2)
    zoom = ReaderZoom.stepUp(zoom)
    #expect(zoom == 1.3)
    zoom = ReaderZoom.stepUp(zoom)
    #expect(zoom == 1.4)
    // Clamps cleanly at max
    zoom = ReaderZoom.stepUp(zoom)
    #expect(zoom == 1.4)

    zoom = ReaderZoom.stepDown(zoom)
    #expect(zoom == 1.3)
    zoom = ReaderZoom.stepDown(zoom)
    #expect(zoom == 1.2)
    zoom = ReaderZoom.stepDown(zoom)
    #expect(zoom == 1.1)
    zoom = ReaderZoom.stepDown(zoom)
    #expect(zoom == 1.0)
    zoom = ReaderZoom.stepDown(zoom)
    #expect(zoom == 0.9)
    // Clamps cleanly at min
    zoom = ReaderZoom.stepDown(zoom)
    #expect(zoom == 0.85)
    zoom = ReaderZoom.stepDown(zoom)
    #expect(zoom == 0.85)

    // Stepping up from 0.85 follows canonical stops: 0.85 -> 0.90 -> 1.00 -> 1.10
    zoom = ReaderZoom.stepUp(zoom)
    #expect(zoom == 0.90)
    zoom = ReaderZoom.stepUp(zoom)
    #expect(zoom == 1.00)
    zoom = ReaderZoom.stepUp(zoom)
    #expect(zoom == 1.10)

    // Non-finite input recovers from defaultValue before stepping
    #expect(ReaderZoom.stepUp(.nan) == 1.1)
    #expect(ReaderZoom.stepDown(.infinity) == 0.9)
}

@Test func readerZoomCanStepBounds() {
    #expect(ReaderZoom.canStepUp(0.85) == true)
    #expect(ReaderZoom.canStepUp(1.0) == true)
    #expect(ReaderZoom.canStepUp(1.39) == true)
    #expect(ReaderZoom.canStepUp(1.40) == false)
    #expect(ReaderZoom.canStepUp(2.0) == false)

    #expect(ReaderZoom.canStepDown(1.40) == true)
    #expect(ReaderZoom.canStepDown(1.0) == true)
    #expect(ReaderZoom.canStepDown(0.86) == true)
    #expect(ReaderZoom.canStepDown(0.85) == false)
    #expect(ReaderZoom.canStepDown(0.5) == false)
}

@Test func readerZoomPercentageLabel() {
    #expect(ReaderZoom.percentageLabel(0.85) == "85%")
    #expect(ReaderZoom.percentageLabel(1.0) == "100%")
    #expect(ReaderZoom.percentageLabel(1.1000000000000001) == "110%")
    #expect(ReaderZoom.percentageLabel(1.2) == "120%")
    #expect(ReaderZoom.percentageLabel(1.40) == "140%")
    #expect(ReaderZoom.percentageLabel(0.5) == "85%")
    #expect(ReaderZoom.percentageLabel(2.0) == "140%")
    #expect(ReaderZoom.percentageLabel(.nan) == "100%")
}

@Test func readerZoomParseStrict() {
    // Valid decimal factors
    #expect(ReaderZoom.parseStrict(code: "0.85") == 0.85)
    #expect(ReaderZoom.parseStrict(code: "1.0") == 1.0)
    #expect(ReaderZoom.parseStrict(code: "1") == 1.0)
    #expect(ReaderZoom.parseStrict(code: " 1.15 ") == 1.15)
    #expect(ReaderZoom.parseStrict(code: "1.40") == 1.4)

    // Valid percentage strings
    #expect(ReaderZoom.parseStrict(code: "85%") == 0.85)
    #expect(ReaderZoom.parseStrict(code: "100%") == 1.0)
    #expect(ReaderZoom.parseStrict(code: " 115% ") == 1.15)
    #expect(ReaderZoom.parseStrict(code: "140%") == 1.4)
    #expect(ReaderZoom.parseStrict(code: "115") == 1.15)

    // Out of bounds rejected
    #expect(ReaderZoom.parseStrict(code: "0.84") == nil)
    #expect(ReaderZoom.parseStrict(code: "1.41") == nil)
    #expect(ReaderZoom.parseStrict(code: "84%") == nil)
    #expect(ReaderZoom.parseStrict(code: "141%") == nil)
    #expect(ReaderZoom.parseStrict(code: "0") == nil)
    #expect(ReaderZoom.parseStrict(code: "-1.0") == nil)

    // Non-numeric / empty / non-finite rejected
    #expect(ReaderZoom.parseStrict(code: "") == nil)
    #expect(ReaderZoom.parseStrict(code: "   ") == nil)
    #expect(ReaderZoom.parseStrict(code: "%") == nil)
    #expect(ReaderZoom.parseStrict(code: "115%%") == nil)
    #expect(ReaderZoom.parseStrict(code: "abc") == nil)
    #expect(ReaderZoom.parseStrict(code: "NaN") == nil)
    #expect(ReaderZoom.parseStrict(code: "nan") == nil)
    #expect(ReaderZoom.parseStrict(code: "inf") == nil)
    #expect(ReaderZoom.parseStrict(code: "-inf") == nil)
    #expect(ReaderZoom.parseStrict(code: "infinity") == nil)
}

// MARK: - ReaderWidthMode Tests

@Test func readerWidthModePropertiesAndParsing() throws {
    #expect(ReaderWidthMode.userDefaultsKey == "plume.readerWidthMode")
    #expect(ReaderWidthMode.allCases == [.standard, .wide])

    #expect(ReaderWidthMode.standard.id == "standard")
    #expect(ReaderWidthMode.wide.id == "wide")
    #expect(ReaderWidthMode.standard.maxContentWidth == 780)
    #expect(ReaderWidthMode.wide.maxContentWidth == nil)

    #expect(ReaderWidthMode.parseStrict(code: "standard") == .standard)
    #expect(ReaderWidthMode.parseStrict(code: " WIDE ") == .wide)
    #expect(ReaderWidthMode.parseStrict(code: "narrow") == nil)
    #expect(ReaderWidthMode.parseStrict(code: "") == nil)

    #expect(ReaderWidthMode.resolve(code: "wide") == .wide)
    #expect(ReaderWidthMode.resolve(code: "STANDARD") == .standard)
    #expect(ReaderWidthMode.resolve(code: "invalid") == .standard)
    #expect(ReaderWidthMode.resolve(code: nil) == .standard)

    // Codable round-trip
    let encoded = try JSONEncoder().encode(ReaderWidthMode.wide)
    let decoded = try JSONDecoder().decode(ReaderWidthMode.self, from: encoded)
    #expect(decoded == .wide)

    // Localization helper returns non-empty string
    #expect(!ReaderWidthMode.standard.localizedTitle(localeCode: "en").isEmpty)
    #expect(!ReaderWidthMode.wide.localizedTitle(localeCode: "zh-Hans").isEmpty)
}

// MARK: - MarkAsReadDelay Tests

@Test func markAsReadDelayPropertiesAndParsing() throws {
    #expect(MarkAsReadDelay.userDefaultsKey == "plume.markAsReadDelay")
    #expect(MarkAsReadDelay.allCases == [.immediate, .short, .medium, .manual])

    #expect(MarkAsReadDelay.immediate.id == "immediate")
    #expect(MarkAsReadDelay.short.id == "short")
    #expect(MarkAsReadDelay.medium.id == "medium")
    #expect(MarkAsReadDelay.manual.id == "manual")

    #expect(MarkAsReadDelay.immediate.delaySeconds == 0.0)
    #expect(MarkAsReadDelay.short.delaySeconds == 1.5)
    #expect(MarkAsReadDelay.medium.delaySeconds == 3.0)
    #expect(MarkAsReadDelay.manual.delaySeconds == nil)

    #expect(MarkAsReadDelay.immediate.nanoseconds == 0)
    #expect(MarkAsReadDelay.short.nanoseconds == 1_500_000_000)
    #expect(MarkAsReadDelay.medium.nanoseconds == 3_000_000_000)
    #expect(MarkAsReadDelay.manual.nanoseconds == nil)

    #expect(MarkAsReadDelay.parseStrict(code: "immediate") == .immediate)
    #expect(MarkAsReadDelay.parseStrict(code: " Short ") == .short)
    #expect(MarkAsReadDelay.parseStrict(code: "MEDIUM") == .medium)
    #expect(MarkAsReadDelay.parseStrict(code: "manual") == .manual)
    #expect(MarkAsReadDelay.parseStrict(code: "long") == nil)
    #expect(MarkAsReadDelay.parseStrict(code: "") == nil)

    #expect(MarkAsReadDelay.resolve(code: "short") == .short)
    #expect(MarkAsReadDelay.resolve(code: "manual") == .manual)
    #expect(MarkAsReadDelay.resolve(code: "unknown") == .immediate)
    #expect(MarkAsReadDelay.resolve(code: nil) == .immediate)

    // Codable round-trip
    let encoded = try JSONEncoder().encode(MarkAsReadDelay.medium)
    let decoded = try JSONDecoder().decode(MarkAsReadDelay.self, from: encoded)
    #expect(decoded == .medium)

    // Localization helper returns non-empty string
    for mode in MarkAsReadDelay.allCases {
        #expect(!mode.localizedTitle(localeCode: "en").isEmpty)
        #expect(!mode.localizedTitle(localeCode: "zh-Hans").isEmpty)
    }
}
