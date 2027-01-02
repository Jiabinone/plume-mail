import PlumeAppCore
import PlumeModels
import PlumeProductivityKit
import SwiftUI

/// Compact header trigger button in `ContactsDirectorySheetView` displaying
/// detected cross-language duplicate cluster counts and launching the Dedup Studio sheet.
package struct ContactsEntityResolutionButtonView: View {
    @Bindable package var store: AppStore
    package let contactStore: ContactAutocompleteStore
    package let records: [DirectoryContactRecord]
    package let isDemoMode: Bool
    package let onContactsChanged: () -> Void
    package let onFeedback: (String, Bool) -> Void
    package let onOpenCompose: () -> Void

    @Environment(\.plumePalette) private var palette
    @State private var showStudioSheet: Bool = false
    @State private var exclusionStore: ContactsEntityExclusionStore
    @State private var scanRevision: Int = 0

    package init(
        store: AppStore,
        contactStore: ContactAutocompleteStore,
        records: [DirectoryContactRecord],
        isDemoMode: Bool,
        onContactsChanged: @escaping () -> Void,
        onFeedback: @escaping (String, Bool) -> Void,
        onOpenCompose: @escaping () -> Void
    ) {
        self.store = store
        self.contactStore = contactStore
        self.records = records
        self.isDemoMode = isDemoMode
        self.onContactsChanged = onContactsChanged
        self.onFeedback = onFeedback
        self.onOpenCompose = onOpenCompose
        _exclusionStore = State(
            initialValue: ContactsEntityExclusionStore(
                storageURL: ContactsEntityExclusionStore.defaultStorageURL(isDemoMode: isDemoMode)
            )
        )
    }

    private var localeCode: String { store.effectiveLocaleCode }

    private var candidateCount: Int {
        _ = scanRevision
        return ContactsEntityResolutionEngine.detectCandidateClusters(
            records: records,
            excludedPairs: exclusionStore.excludedPairs(),
            isDemoMode: isDemoMode
        ).count
    }

    package var body: some View {
        let count = candidateCount
        Button {
            showStudioSheet = true
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "sparkles.rectangle.stack")
                    .font(.system(size: 11, weight: .semibold))
                Text(ContactsEntityResolutionL10n.string("cer.trigger.button", localeCode: localeCode))
                    .lineLimit(1)
                if count > 0 {
                    Text("\(count)")
                        .plumeFont(PlumeTypography.badgeCount)
                        .foregroundStyle(palette.accentAi)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(palette.accentAiSoft))
                }
            }
            .fixedSize(horizontal: true, vertical: false)
        }
        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
        .help(ContactsEntityResolutionL10n.string("cer.trigger.help", localeCode: localeCode))
        .sheet(isPresented: $showStudioSheet) {
            ContactsEntityResolutionStudioSheetView(
                store: store,
                contactStore: contactStore,
                records: records,
                exclusionStore: exclusionStore,
                isDemoMode: isDemoMode,
                onContactsChanged: {
                    scanRevision += 1
                    onContactsChanged()
                },
                onFeedback: onFeedback,
                onOpenCompose: onOpenCompose
            )
        }
        .onChange(of: showStudioSheet) { _, presented in
            if !presented {
                scanRevision += 1
            }
        }
        .onChange(of: isDemoMode) { _, demo in
            exclusionStore = ContactsEntityExclusionStore(
                storageURL: ContactsEntityExclusionStore.defaultStorageURL(isDemoMode: demo)
            )
            scanRevision += 1
        }
    }
}
