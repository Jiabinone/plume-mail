import Foundation
import Testing
import PlumeModels
import PlumeClient

@Test func decodeDaemonEventsAndMessageSummary() throws {
    let json = #"{"type":"heartbeat","ts":1735276800}"#.data(using: .utf8)!
    let ev = DaemonEvent.decode(from: json)
    if case .heartbeat(let ts) = ev {
        #expect(ts == 1_735_276_800)
    } else {
        Issue.record("Expected heartbeat event")
    }

    let summaryJson = """
    {
      "id": "gmail:INBOX:101",
      "account_id": "gmail",
      "folder_path": "INBOX",
      "uid": 101,
      "message_id_header": "<m1@github.com>",
      "thread_id": "t1",
      "subject": "[GitHub] Verify device",
      "from": {"name": "GitHub", "address": "noreply@github.com"},
      "to": [{"name": "Alice", "address": "alice@gmail.com"}],
      "date_ts": 1735276800,
      "snippet": "Code: 482910",
      "is_read": false,
      "is_starred": true,
      "is_draft": false,
      "has_attachments": false,
      "needs_reply": false,
      "otp_code": "482910",
      "otp_service": "GitHub"
    }
    """.data(using: .utf8)!
    let summary = try JSONDecoder().decode(MessageSummary.self, from: summaryJson)
    #expect(summary.otpCode == "482910")
    #expect(summary.from.displayLabel == "GitHub")
    #expect(summary.isStarred == true)
}
