import PlumeAppCore
import PlumeModels
import SwiftUI

enum GeneralSettingsPickerTitle: String, CaseIterable {
    case appearance = "appearance.picker"
    case listDensity = "density.picker"
    case language = "language.picker"
    case readingWidth = "reader.width.label"
    case markAsRead = "reader.mark_read.label"
    case syncInterval = "settings.sync.interval"
    case undoDelay = "settings.undo.delay"

    func localized(localeCode: String) -> String {
        L10n.string(rawValue, localeCode: localeCode)
    }
}

struct GeneralSettingsPicker<Selection: Hashable, Options: View>: View {
    enum Style {
        case menu
        case segmented
    }

    let title: String
    let selection: Binding<Selection>
    var style: Style = .menu
    let width: CGFloat
    @ViewBuilder let options: () -> Options

    var body: some View {
        SettingsControlRow(label: title, controlHasLabel: true) {
            // 原生 Picker 将标题同时传给菜单和分段组，隐藏重复的可见标签即可。
            let picker = Picker(title, selection: selection, content: options).labelsHidden()
            switch style {
            case .menu:
                picker
                    .pickerStyle(.menu)
                    .frame(width: width, alignment: .trailing)
            case .segmented:
                picker
                    .pickerStyle(.segmented)
                    .frame(width: width)
            }
        }
    }
}
