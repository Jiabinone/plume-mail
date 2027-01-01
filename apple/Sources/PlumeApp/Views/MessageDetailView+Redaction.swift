import Observation
import PlumeModels
import PlumeAppCore
import PlumeReaderUI
import SwiftUI

@MainActor
@Observable
final class MessageRedactionCoordinator {
    static let shared = MessageRedactionCoordinator()

    var presentedDetail: MessageDetail? = nil

    func open(detail: MessageDetail) {
        presentedDetail = detail
    }

    func dismiss() {
        presentedDetail = nil
    }
}

struct MessageRedactionSheetHostModifier: ViewModifier {
    @Bindable var store: AppStore
    let openComposeWindow: () -> Void
    @State private var coordinator = MessageRedactionCoordinator.shared

    func body(content: Content) -> some View {
        content
            .sheet(item: $coordinator.presentedDetail) { detail in
                MessageRedactionSheetView(
                    store: store,
                    detail: detail,
                    openComposeWindow: openComposeWindow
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
    func messageRedactionSheetHost(
        store: AppStore,
        openComposeWindow: @escaping () -> Void
    ) -> some View {
        modifier(
            MessageRedactionSheetHostModifier(
                store: store,
                openComposeWindow: openComposeWindow
            )
        )
    }
}

extension MessageDetailView {
    func openRedactionStudio(for detail: MessageDetail) {
        MessageRedactionCoordinator.shared.open(detail: detail)
    }
}
