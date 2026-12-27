import PlumeModels
import SwiftUI

struct ComposeWindowView: View {
    @Bindable var store: AppStore
    @Environment(\.dismiss) private var dismiss

    @State private var draftSavedIndicator: String = ""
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
                    Text("From:")
                        .foregroundStyle(.secondary)
                        .frame(width: 56, alignment: .trailing)
                    Picker("", selection: $store.composeState.accountId) {
                        ForEach(store.accounts) { acct in
                            Text("\(acct.displayName) <\(acct.email.address)>").tag(acct.id)
                        }
                    }
                    .labelsHidden()
                    Spacer()
                    if !draftSavedIndicator.isEmpty {
                        Text(draftSavedIndicator)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }

                Divider()
                HStack {
                    Text("To:")
                        .foregroundStyle(.secondary)
                        .frame(width: 56, alignment: .trailing)
                    TextField("recipient@example.com, ...", text: $store.composeState.to)
                        .textFieldStyle(.plain)
                }

                Divider()
                HStack {
                    Text("Cc:")
                        .foregroundStyle(.secondary)
                        .frame(width: 56, alignment: .trailing)
                    TextField("optional", text: $store.composeState.cc)
                        .textFieldStyle(.plain)
                }

                Divider()
                HStack {
                    Text("Subject:")
                        .foregroundStyle(.secondary)
                        .frame(width: 56, alignment: .trailing)
                    TextField("Subject", text: $store.composeState.subject)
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
                Toggle("Follow-up if no reply in \(followUpDays)d", isOn: $followUpEnabled)
                    .toggleStyle(.checkbox)
                    .font(.caption)

                Spacer()

                if showSchedulePicker {
                    DatePicker("", selection: $scheduleDate, in: Date()...)
                        .labelsHidden()
                        .controlSize(.small)
                    Button("Confirm Schedule") {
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
                    Button("Send in 1 Hour") {
                        Task {
                            if await store.sendComposedEmail(sendAt: Date().addingTimeInterval(3600)) {
                                dismiss()
                            }
                        }
                    }
                    Button("Tomorrow 9:00 AM") {
                        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: Date()) ?? Date()
                        let nineAm = Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: tomorrow) ?? tomorrow
                        Task {
                            if await store.sendComposedEmail(sendAt: nineAm) {
                                dismiss()
                            }
                        }
                    }
                    Button("Pick Custom Time...") {
                        showSchedulePicker.toggle()
                    }
                } label: {
                    Label("Schedule", systemImage: "calendar.badge.clock")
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
                    Label("Send", systemImage: "paperplane.fill")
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
                draftSavedIndicator = "Draft saved"
            }
        }
    }
}
