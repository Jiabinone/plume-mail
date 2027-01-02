import Observation
import PlumeAppCore
import PlumeModels
import PlumeReaderUI
import SwiftUI

@MainActor
@Observable
final class BilingualExportCoordinator {
    static let shared = BilingualExportCoordinator()

    var presentedDetail: MessageDetail? = nil

    func open(detail: MessageDetail) {
        presentedDetail = detail
    }

    func dismiss() {
        presentedDetail = nil
    }
}

struct BilingualExportSheetHostModifier: ViewModifier {
    @Bindable var store: AppStore
    @State private var coordinator = BilingualExportCoordinator.shared

    func body(content: Content) -> some View {
        content
            .sheet(item: $coordinator.presentedDetail) { detail in
                BilingualExportAiStudioSheetView(
                    store: store,
                    detail: detail
                )
                .plumeThemeScope()
            }
            .onChange(of: store.selectedDetail?.summary.id) { _, newId in
                if let presentedId = coordinator.presentedDetail?.summary.id,
                   presentedId != newId {
                    coordinator.dismiss()
                }
            }
            .onDisappear {
                coordinator.dismiss()
            }
    }
}

extension View {
    func bilingualExportSheetHost(store: AppStore) -> some View {
        modifier(BilingualExportSheetHostModifier(store: store))
    }
}

extension MessageDetailView {
    func openBilingualExportStudio(for detail: MessageDetail) {
        BilingualExportCoordinator.shared.open(detail: detail)
    }
}
