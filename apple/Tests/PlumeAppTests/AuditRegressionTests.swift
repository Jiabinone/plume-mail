import Foundation
import Testing
import PlumeModels
@testable import PlumeAppCore
import PlumeTriageKit
@testable import PlumeApp

@Suite("Audit Regression Tests", .serialized)
struct AuditRegressionTests {
    @Test @MainActor func focusModeControllerShouldHideUnreadBadgesTracksSessionAndConfig() {
        let suiteName = "com.plume.tests.focus.badges.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let controller = FocusModeController(defaults: defaults, isDemoMode: false)
        controller.config.quietHoursEnabled = false
        controller.config.quietWeekendsAllDay = false
        controller.config.hideUnreadBadgesInFocus = true
        controller.endSession()

        // Inactive focus -> badges visible
        #expect(controller.shouldHideUnreadBadges == false)

        // Active focus with hideUnreadBadgesInFocus == true -> badges hidden
        controller.startSession(.minutes25)
        #expect(controller.shouldHideUnreadBadges == true)

        // Disabling config toggle while focus is active -> badges visible again
        controller.config.hideUnreadBadgesInFocus = false
        #expect(controller.shouldHideUnreadBadges == false)

        // Re-enabling config toggle and ending session -> badges visible
        controller.config.hideUnreadBadgesInFocus = true
        #expect(controller.shouldHideUnreadBadges == true)
        controller.endSession()
        #expect(controller.shouldHideUnreadBadges == false)
    }

    @Test @MainActor func notificationServiceHoldsRemindersAndSafelyHandlesBlankOptionalsInFocusMode() {
        let controller = FocusModeController.shared
        let savedConfig = controller.config
        let savedSession = controller.activeSession
        let savedHeld = controller.heldNotifications
        defer {
            controller.config = savedConfig
            controller.activeSession = savedSession
            controller.clearHeldNotifications()
            for item in savedHeld {
                controller.recordHeldNotification(
                    messageId: item.id,
                    senderName: item.senderName,
                    subject: item.subject,
                    receivedAt: item.receivedAt
                )
            }
        }

        controller.clearHeldNotifications()
        controller.config.allowOtpBreakthrough = false
        controller.startSession(.minutes25)

        // Snooze reminder with nil/blank subject must not crash and must be held in Focus Mode
        NotificationService.shared.notifySnoozeExpired(
            messageId: "snooze-msg-1",
            subject: "   ",
            localeCode: "en"
        )
        #expect(controller.heldNotifications.contains(where: { $0.id == "snooze-msg-1" }))

        // Follow-up reminder must be held in Focus Mode
        NotificationService.shared.notifyFollowUpDue(
            messageId: "followup-msg-1",
            subject: "Contract signature",
            localeCode: "en"
        )
        let heldFollowUp = controller.heldNotifications.first(where: { $0.id == "followup-msg-1" })
        #expect(heldFollowUp?.subject == "Contract signature")

        // OTP notification with nil/whitespace service must not crash when held
        NotificationService.shared.notifyOtp(
            code: "482910",
            service: "   ",
            subject: "Your login code",
            messageId: "otp-msg-1",
            localeCode: "en"
        )
        let heldOtp = controller.heldNotifications.first(where: { $0.id == "otp-msg-1" })
        #expect(heldOtp != nil)
        #expect(heldOtp?.senderName.isEmpty == false)
    }

    @Test @MainActor func focusModeControllerTicksClockAcrossQuietHoursAndWeekendBoundariesWithoutSession() async throws {
        let suiteName = "com.plume.tests.focus.schedule.tick.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        var utcCal = Calendar(identifier: .gregorian)
        utcCal.timeZone = TimeZone(secondsFromGMT: 0)!

        func utcDate(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int) -> Date {
            var comps = DateComponents()
            comps.calendar = utcCal
            comps.timeZone = TimeZone(secondsFromGMT: 0)!
            comps.year = year
            comps.month = month
            comps.day = day
            comps.hour = hour
            comps.minute = minute
            return comps.date!
        }

        // Wednesday 2026-12-30 21:59 UTC (1 minute before 22:00 quiet hours)
        var simulatedNow = utcDate(2026, 12, 30, 21, 59)
        let controller = FocusModeController(
            defaults: defaults,
            isDemoMode: false,
            calendar: utcCal,
            nowProvider: { simulatedNow },
            refreshInterval: .milliseconds(25)
        )
        defer {
            controller.config.quietHoursEnabled = false
            controller.config.quietWeekendsAllDay = false
            controller.endSession()
        }

        // Enable Quiet Hours (22:00–08:00) with no manual session
        controller.config = FocusModeConfig(
            quietHoursEnabled: true,
            quietStartMinute: 22 * 60,
            quietEndMinute: 8 * 60,
            quietWeekendsAllDay: false,
            hideUnreadBadgesInFocus: true
        )
        #expect(controller.activeSession == nil)
        #expect(controller.shouldHideUnreadBadges == false)

        func waitForClockTick(_ target: Date) async throws {
            for _ in 0..<40 {
                if controller.clockTick == target { return }
                try await Task.sleep(for: .milliseconds(20))
            }
        }

        // Cross into Quiet Hours (22:00 UTC)
        let quietStart = utcDate(2026, 12, 30, 22, 0)
        simulatedNow = quietStart
        try await waitForClockTick(quietStart)
        #expect(controller.clockTick == quietStart)
        #expect(controller.shouldHideUnreadBadges == true)

        // Cross out of Quiet Hours (08:00 UTC next day)
        let quietEnd = utcDate(2026, 12, 31, 8, 0)
        simulatedNow = quietEnd
        try await waitForClockTick(quietEnd)
        #expect(controller.clockTick == quietEnd)
        #expect(controller.shouldHideUnreadBadges == false)

        // Switch to Weekend Quiet only (Friday 23:59 -> Saturday 00:00)
        let fridayNight = utcDate(2027, 1, 1, 23, 59)
        simulatedNow = fridayNight
        controller.config = FocusModeConfig(
            quietHoursEnabled: false,
            quietWeekendsAllDay: true,
            hideUnreadBadgesInFocus: true
        )
        try await waitForClockTick(fridayNight)
        #expect(controller.shouldHideUnreadBadges == false)

        let saturdayMidnight = utcDate(2027, 1, 2, 0, 0)
        simulatedNow = saturdayMidnight
        try await waitForClockTick(saturdayMidnight)
        #expect(controller.clockTick == saturdayMidnight)
        #expect(controller.shouldHideUnreadBadges == true)
    }

    @Test func smartSnoozePaletteRequiresCommandModifierAndRespectsReduceMotion() throws {
        let packageRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let paletteSource = try String(
            contentsOf: packageRoot.appendingPathComponent("Sources/PlumeTriageUI/Views/SmartSnoozePaletteView.swift"),
            encoding: .utf8
        )
        let controllerSource = try String(
            contentsOf: packageRoot.appendingPathComponent("Sources/PlumeAppCore/State/SmartSnoozeController.swift"),
            encoding: .utf8
        )

        // Quick preset shortcut must require Command modifier (⌘1–⌘6) so bare digits never hijack numeric NL input
        #expect(paletteSource.contains("press.modifiers.contains(.command)"))
        #expect(paletteSource.contains("PlumeKeycapBadge(text: \"⌘\\(preset.quickIndex)\""))

        // SmartSnoozeController dismiss calls must forward store.shouldReduceMotion
        #expect(!controllerSource.contains("PlumeMotion.perform(PlumeMotion.keyboard) {"))
        let reduceMotionCalls = controllerSource.components(
            separatedBy: "PlumeMotion.perform(PlumeMotion.keyboard, reduceMotion: store.shouldReduceMotion)"
        ).count - 1
        #expect(reduceMotionCalls == 2)
    }

    @Test func retentionPreviewAndControllerToastsUseLocalizedDisplayName() throws {
        let packageRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let viewSource = try String(
            contentsOf: packageRoot.appendingPathComponent("Sources/PlumeTriageUI/Views/RetentionPoliciesView.swift"),
            encoding: .utf8
        )
        let controllerSource = try String(
            contentsOf: packageRoot.appendingPathComponent("Sources/PlumeAppCore/State/RetentionController.swift"),
            encoding: .utf8
        )

        #expect(viewSource.contains("session.policy.localizedDisplayName(localeCode: locale)"))
        #expect(!viewSource.contains("session.policy.name"))
        #expect(!controllerSource.contains("saved.name"))
        #expect(!controllerSource.contains("policy.name"))

        // Verify seeded demo policy renders in Chinese under zh-Hans for toast formatting
        let demoPolicy = RetentionPolicy(
            id: "demo-retention-otp",
            name: "Expired OTP & Verification Codes",
            scope: .otp,
            olderThanDays: 1,
            action: .trash
        )
        let savedToast = RetentionL10n.format(
            "retention.toast.saved",
            localeCode: "zh-Hans",
            demoPolicy.localizedDisplayName(localeCode: "zh-Hans")
        )
        #expect(savedToast.contains(RetentionL10n.string("retention.preset.otp.name", localeCode: "zh-Hans")))
        #expect(!savedToast.contains("Expired OTP"))
    }
}
