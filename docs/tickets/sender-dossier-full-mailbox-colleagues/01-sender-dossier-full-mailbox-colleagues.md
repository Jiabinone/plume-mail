# Ticket 01: Sender Dossier Full-Mailbox Historical Colleague Discovery

- **Ticket ID**: `sender-dossier-full-mailbox-colleagues-01`
- **Spec**: `docs/specs/sender-dossier-full-mailbox-colleagues.md`
- **Type**: Cleanup / Hardening (`CLOSING_CLEANUP_QUEUE[25]`)
- **Complexity**: `standard`
- **Touches UI**: `false`

## Owned Paths
- `crates/plume-core/src/types/message.rs`
- `crates/plume-store/src/ops/senders.rs`
- `crates/plume-store/src/ops/tests/productivity.rs`
- `apple/Sources/PlumeModels/ProductivityModels.swift`
- `apple/Sources/PlumeModels/SenderRelationshipEngine.swift`
- `apple/Tests/PlumeModelsTests/SenderRelationshipTests.swift`
- `docs/specs/sender-dossier-full-mailbox-colleagues.md`
- `docs/tickets/sender-dossier-full-mailbox-colleagues/01-sender-dossier-full-mailbox-colleagues.md`

## Implementation Checklist
1. **Rust Core (`crates/plume-core/src/types/message.rs`)**:
   - Define `SenderColleague { email: String, display_name: Option<String>, message_count: u64 }`.
   - Add `#[serde(default)] pub colleagues: Vec<SenderColleague>` to `SenderProfile`.
2. **Rust Store (`crates/plume-store/src/ops/senders.rs`)**:
   - Implement `extract_organization_domain`, `is_automated_local_part`, and `query_domain_colleagues` querying all visible non-trash/non-draft/non-junk messages (including Archive and unloaded custom folders) for same-domain colleagues, deduplicating by `(account_id, message_id_header/id)`, filtering automated addresses and subdomains, sorting by `message_count DESC, email ASC`, and capping to 12.
   - Populate `colleagues` in `get_sender_profile`.
3. **Rust Store Tests (`crates/plume-store/src/ops/tests/productivity.rs`)**:
   - Add tests verifying `get_sender_profile`:
     - Discovers colleagues from historical/archive folders outside `INBOX`.
     - Excludes the queried sender itself, trash/junk/drafts, subdomains, and automated addresses (`noreply@`, `billing@`).
     - Returns empty `colleagues` for public consumer domains (`gmail.com`).
     - Orders colleagues by deduplicated message count descending.
4. **Swift Models & Engine (`ProductivityModels.swift`, `SenderRelationshipEngine.swift`)**:
   - Add `SenderProfileColleague` and `colleagues: [SenderProfileColleague] = []` (backward-compatible `decodeIfPresent ?? []`) to `SenderProfile`.
   - Merge `profile?.colleagues ?? []` inside `SenderRelationshipEngine.discoverColleagues(...)` with `knownContacts` and `loadedMessages`, preferring richer names and taking max counts without double-counting.
5. **Swift Tests (`SenderRelationshipTests.swift`)**:
   - Add tests verifying `SenderProfile` JSON decoding with and without `colleagues`, and `SenderRelationshipEngine.analyze` discovering historical colleagues supplied solely via `profile.colleagues` as well as deduplicating/merging counts and display names with in-memory sources.

## Acceptance Criteria
- `get_sender_profile` returns full-mailbox same-organization colleagues across unloaded/archive folders for corporate domains and `[]` for consumer webmail domains.
- `SenderRelationshipEngine.analyze` surfaces historical colleagues from `profile.colleagues` seamlessly alongside `knownContacts` and `loadedMessages`.
- All targeted Rust & Swift unit tests compile and pass; `bash scripts/check-file-lines.sh` passes within file-size redlines.
