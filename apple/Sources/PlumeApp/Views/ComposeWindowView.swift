import PlumeModels
import SwiftUI

struct ComposeWindowView: View {
    @Bindable var store: AppStore
    @Environment(\.dismiss) private var dismiss

    @State private var draftSaved: Bool = false
    @State private var followUpEnabled: Bool = false
    @State private var followUpDays: Int = 3
    @State private var showSchedulePicker: Bool = false
    @State private var scheduleDate: Date = Date().addingTimeInterval(3600)
    @State private var autosaveTask: Task<Void, Never>? = nil

    var body: some View {
        VStack(spacing: 0) {
            // Header fields
            VStack(spacing: 8) {
                HStack {
                    Text(store.l("compose.from"))
                        .foregroundStyle(.secondary)
                        .frame(width: 64, alignment: .trailing)
                    Picker("", selection: $store.composeState.accountId) {
                        ForEach(store.accounts) { acct in
                            Text("\(acct.displayName) <\(acct.email.address)>").tag(acct.id)
                        }
                    }
                    .labelsHidden()
                    Spacer()
                    if draftSaved {
                        Text(store.l("compose.draft_saved"))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }

                Divider()
                HStack {
                    Text(store.l("compose.to"))
                        .foregroundStyle(.secondary)
                        .frame(width: 64, alignment: .trailing)
                    TextField(store.l("compose.to_placeholder"), text: $store.composeState.to)
                        .textFieldStyle(.plain)
                }

                Divider()
                HStack {
                    Text(store.l("compose.cc"))
                        .foregroundStyle(.secondary)
                        .frame(width: 64, alignment: .trailing)
                    TextField(store.l("compose.cc_placeholder"), text: $store.composeState.cc)
                        .textFieldStyle(.plain)
                }

                Divider()
                HStack {
                    Text(store.l("compose.subject"))
                        .foregroundStyle(.secondary)
                        .frame(width: 64, alignment: .trailing)
                    TextField(store.l("compose.subject_placeholder"), text: $store.composeState.subject)
                        .textFieldStyle(.plain)
                        .font(.headline)
                }
            }
            .padding(14)

            Divider()

            TextEditor(text: $store.composeState.body)
                .font(.body)
                .padding(12)
                .frame(minHeight: 260)
                .onChange(of: store.composeState.body) { _, _ in
                    scheduleDraftAutosave()
                }

            Divider()

            // Footer Action Bar
            HStack(spacing: 12) {
                Toggle(store.lf("compose.followup_toggle", Int64(followUpDays)), isOn: $followUpEnabled)
                    .toggleStyle(.checkbox)
                    .font(.caption)

                Spacer()

                if showSchedulePicker {
                    DatePicker("", selection: $scheduleDate, in: Date()...)
                        .labelsHidden()
                        .controlSize(.small)
                    Button(store.l("compose.confirm_schedule")) {
                        Task {
                            if await store.sendComposedEmail(
                                sendAt: scheduleDate,
                                followUpDays: followUpEnabled ? followUpDays : nil
                            ) {
                                dismiss()
                            }
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }

                Menu {
                    Button(store.l("compose.send_in_1h")) {
                        Task {
                            if await store.sendComposedEmail(sendAt: Date().addingTimeInterval(3600)) {
                                dismiss()
                            }
                        }
                    }
                    Button(store.l("compose.tomorrow_9am")) {
                        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: Date()) ?? Date()
                        let nineAm = Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: tomorrow) ?? tomorrow
                        Task {
                            if await store.sendComposedEmail(sendAt: nineAm) {
                                dismiss()
                            }
                        }
                    }
                    Button(store.l("compose.pick_custom_time")) {
                        showSchedulePicker.toggle()
                    }
                } label: {
                    Label(store.l("compose.schedule"), systemImage: "calendar.badge.clock")
                }
                .controlSize(.regular)

                Button {
                    Task {
                        if await store.sendComposedEmail(
                            sendAt: nil,
                            followUpDays: followUpEnabled ? followUpDays : nil
                        ) {
                            dismiss()
                        }
                    }
                } label: {
                    Label(store.l("compose.send"), systemImage: "paperplane.fill")
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.return, modifiers: .command)
                .disabled(store.composeState.to.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .padding(12)
            .background(.ultraThinMaterial)
        }
        .frame(minWidth: 620, minHeight: 480)
    }

    private func scheduleDraftAutosave() {
        autosaveTask?.cancel()
        autosaveTask = Task {
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            guard !Task.isCancelled else { return }
            let acctId = store.composeState.accountId.isEmpty ? (store.accounts.first?.id ?? "work") : store.composeState.accountId
            let toList = store.composeState.to
                .split(separator: ",")
                .map { EmailAddress(address: $0.trimmingCharacters(in: .whitespaces)) }
                .filter { !$0.address.isEmpty }
            if let res = try? await store.client.saveDraft(
                accountId: acctId,
                replaceUid: store.composeState.draftUid,
                to: toList,
                subject: store.composeState.subject,
                textBody: store.composeState.body
            ) {
                store.composeState.draftUid = res.uid
                draftSaved = true
            }
        }
    }
}
