import Foundation
import Testing
import PlumeModels

@Suite("Sidebar Footer Layout & Localization Tests")
struct SidebarFooterLayoutTests {
    private static func viewSource(named fileName: String) throws -> String {
        let testFileURL = URL(fileURLWithPath: #filePath)
        let viewsDir = testFileURL
            .deletingLastPathComponent() // PlumeAppTests
            .deletingLastPathComponent() // Tests
            .deletingLastPathComponent() // apple
            .appendingPathComponent("Sources/PlumeApp/Views", isDirectory: true)
        let fileURL = viewsDir.appendingPathComponent(fileName)
        return try String(contentsOf: fileURL, encoding: .utf8)
    }

    private static func extractSidebarFooter(from source: String) throws -> String {
        guard let startRange = source.range(of: "private var sidebarFooter: some View {"),
              let endRange = source.range(of: "// MARK: - Helpers", range: startRange.upperBound..<source.endIndex)
        else {
            Issue.record("Could not locate sidebarFooter in SidebarView.swift")
            return ""
        }
        return String(source[startRange.lowerBound..<endRange.lowerBound])
    }

    // MARK: - Docked Footer Unified Backdrop & Divider Placement

    @Test func sidebarFooterPlacesHairlineAboveSyncActivityBarAndEnclosesEntireFooterInUnifiedBackdrop() throws {
        let source = try Self.viewSource(named: "SidebarView.swift")
        let footer = try Self.extractSidebarFooter(from: source)

        let hairlineToken = ".fill(palette.borderSubtle)"
        let syncBarToken = "SidebarSyncActivityBar(store: store)"
        let reduceTransparencyToken = "if reduceTransparency {\n                palette.canvasSidebar"
        let materialToken = "Rectangle().fill(.ultraThinMaterial)"

        guard let hairlineRange = footer.range(of: hairlineToken),
              let syncBarRange = footer.range(of: syncBarToken),
              let backdropRange = footer.range(of: materialToken)
        else {
            Issue.record("Missing expected tokens in sidebarFooter: \(footer)")
            return
        }

        // Top hairline must sit at the top edge above SidebarSyncActivityBar, not below it.
        #expect(hairlineRange.lowerBound < syncBarRange.lowerBound)
        // Unified backdrop must enclose the entire sidebarFooter after the engine-status row (outside the HStack).
        #expect(syncBarRange.lowerBound < backdropRange.lowerBound)
        #expect(footer.contains("palette.canvasSidebar"))
        #expect(footer.contains("reduceTransparency"))
        #expect(footer.contains(".clipShape(Rectangle())") || footer.contains(".clipped()"))
        // Ensure no duplicate divider sits between SidebarSyncActivityBar and the engine status row.
        let afterSyncBar = footer[syncBarRange.upperBound...]
        #expect(!afterSyncBar.contains(hairlineToken))
        #expect(footer.contains(reduceTransparencyToken) || footer.contains("if reduceTransparency"))
    }

    @Test func sidebarScrollContentHasBottomBreathingRoomAboveDockedFooter() throws {
        let source = try Self.viewSource(named: "SidebarView.swift")
        #expect(source.contains(".safeAreaInset(edge: .bottom, spacing: 0)"))
        #expect(source.contains(".padding(.bottom, PlumeMetrics.space3)"))
    }

    // MARK: - SyncProgressViews Footer Integration & Anti-Truncation

    @Test func syncActivityBarIntegratesCleanlyWithDockedFooterWithoutDoubleBottomPaddingOrTruncatedControls() throws {
        let source = try Self.viewSource(named: "SyncProgressViews.swift")

        // Avoid awkward 16pt double bottom gap (card bottom padding + engine row top padding).
        #expect(!source.contains(".padding(.bottom, store.syncActivity == nil ? PlumeMetrics.space2 : 0)"))
        #expect(source.contains(".padding(.top, hasContent ? PlumeMetrics.space2 : 0)") || source.contains("PlumeMetrics.space2 : 0"))

        // Action pills and step counters must resist horizontal compression in the 212pt minimum sidebar.
        guard let retryRange = source.range(of: "private func retryButton") else {
            Issue.record("Missing retryButton in SyncProgressViews.swift")
            return
        }
        let retryBody = source[retryRange.lowerBound...]
        #expect(retryBody.contains(".fixedSize(horizontal: true, vertical: false)"))
    }

    // MARK: - EN / ZH Offline Queue & Sync Status Parity

    @Test func offlineQueueSidebarPresentationSupportsAllDemoAndLiveStatesInEnAndZh() {
        let states: [(OfflineQueueSnapshot, String, String, String, String)] = [
            (
                OfflineQueueSnapshot(items: [], pendingCount: 1, failedCount: 1, totalCount: 2),
                "1 pending",
                "1 failed",
                "1 项待同步",
                "1 项失败"
            ),
            (
                OfflineQueueSnapshot(items: [], pendingCount: 2, failedCount: 0, totalCount: 2),
                "2 pending sync",
                "",
                "2 项待同步",
                ""
            ),
            (
                OfflineQueueSnapshot(items: [], pendingCount: 0, failedCount: 3, totalCount: 3),
                "3 sync failed",
                "",
                "3 项同步失败",
                ""
            ),
        ]

        for (snapshot, enPrimary, enSecondary, zhPrimary, zhSecondary) in states {
            let en = OfflineQueueSidebarPresentation.make(from: snapshot, localeCode: "en")
            let zh = OfflineQueueSidebarPresentation.make(from: snapshot, localeCode: "zh-Hans")

            #expect(en != nil)
            #expect(zh != nil)
            #expect(en?.primaryText == enPrimary)
            #expect((en?.secondaryText ?? "") == enSecondary)
            #expect(zh?.primaryText == zhPrimary)
            #expect((zh?.secondaryText ?? "") == zhSecondary)
            #expect(en?.inspectLabel == "Inspect")
            #expect(zh?.inspectLabel == "查看")
        }
    }

    @Test func sidebarFooterLocalizationKeysHaveEnAndZhParityWithoutNewlines() {
        let plainKeys = [
            "status.demo_engine",
            "status.remote_node",
            "status.local_daemon",
            "status.offline",
            "sync.status.connecting",
            "sync.status.done_up_to_date",
            "sync.status.failed",
            "sync.status.retry",
            "offline_queue.sidebar.inspect",
        ]

        for locale in ["en", "zh-Hans"] {
            for key in plainKeys {
                let value = L10n.string(key, localeCode: locale)
                #expect(!value.isEmpty, "Missing \(key) for \(locale)")
                #expect(value != key, "Untranslated \(key) for \(locale)")
                #expect(!value.contains("\n"), "Unexpected newline in \(key) for \(locale)")
            }

            let enOrZhDoneNew = L10n.format("sync.status.done_new", localeCode: locale, Int64(3))
            let partialFailed = L10n.format("sync.status.partial_failed", localeCode: locale, Int64(1), Int64(3))
            let partialFailedNew = L10n.format("sync.status.partial_failed_new", localeCode: locale, Int64(4), Int64(1))
            let syncingFolder = L10n.format("sync.status.syncing_folder", localeCode: locale, "Inbox")
            let syncingAccount = L10n.format("sync.status.syncing_account", localeCode: locale, "Work")

            for formatted in [enOrZhDoneNew, partialFailed, partialFailedNew, syncingFolder, syncingAccount] {
                #expect(!formatted.isEmpty)
                #expect(!formatted.contains("\n"))
            }
        }
    }
}
