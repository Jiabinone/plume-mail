import AppKit
import PlumeAppCore
import PlumeModels
import SwiftUI
import Testing
@testable import PlumeTriageUI

@MainActor
struct TempAliasHeaderTests {
    private let address = "beta-launch@temp.plume.local"

    @Test(arguments: ["en", "zh-Hans"])
    func demoAddressKeepsItsOwnLineWhenActionsDoNotFit(locale: String) {
        let narrow = hostedSize(width: 402, locale: locale, address: address, note: "ProductHunt Beta")
        let wide = hostedSize(width: 640, locale: locale, address: address, note: "ProductHunt Beta")

        #expect(narrow.width <= 403)
        #expect(wide.width <= 641)
        #expect(narrow.height > wide.height + 16)
    }

    @Test(arguments: ["en", "zh-Hans"])
    func longAddressWrapsWithinTheDetailPane(locale: String) {
        let ordinary = hostedSize(width: 402, locale: locale, address: address)
        let long = hostedSize(
            width: 402,
            locale: locale,
            address: "newsletter-confirmation-for-the-spring-product-launch@updates.temp.plume.local"
        )

        #expect(long.width <= 403)
        #expect(long.height > ordinary.height + 8)
    }

    @Test(arguments: ["en", "zh-Hans"])
    func longNoteDoesNotChangeHeaderHeight(locale: String) {
        let noNote = hostedSize(width: 402, locale: locale, address: address)
        let longNote = hostedSize(
            width: 402,
            locale: locale,
            address: address,
            note: String(repeating: "Product launch registration ", count: 12)
        )

        #expect(longNote.width <= 403)
        #expect(abs(longNote.height - noNote.height) < 2)
    }

    @Test
    func actionLabelsRetainTheFullAddress() {
        #expect(TempAlias.actionLabel("Copy Address", address: address) == "Copy Address, beta-launch@temp.plume.local")
        #expect(TempAlias.actionLabel("删除别名", address: address) == "删除别名, beta-launch@temp.plume.local")
    }

    private func hostedSize(width: CGFloat, locale: String, address: String, note: String? = nil) -> CGSize {
        let alias = TempAlias(
            id: address, address: address, domain: "temp.plume.local", note: note,
            expiresAtTs: 1_360, createdAtTs: 1_000
        )
        let header = TempAliasHeader(
            alias: alias,
            nowTs: 1_000,
            localeCode: locale,
            copied: false,
            onCopy: {},
            onDelete: {}
        )
        .environment(\.plumePalette, .light)
        .frame(width: width, alignment: .topLeading)
        let hostingView = NSHostingView(rootView: header)
        hostingView.layoutSubtreeIfNeeded()
        return hostingView.fittingSize
    }
}
