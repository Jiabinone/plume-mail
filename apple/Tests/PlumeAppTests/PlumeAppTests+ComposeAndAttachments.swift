import Darwin
import Foundation
import Testing
import PlumeModels
import PlumeAppCore
import PlumeClient

@Test func rfc5322RecipientParsingAndValidationWorkCleanly() {
    let named = AccountOnboardingHelper.parseRecipientAddress("Alice <alice@example.com>")
    #expect(named == EmailAddress(name: "Alice", address: "alice@example.com"))
    #expect(named.map { AccountOnboardingHelper.isValidEmail($0.address) } == true)

    let quoted = AccountOnboardingHelper.parseRecipientAddress(#""Alice Smith" <alice.smith@example.com>"#)
    #expect(quoted == EmailAddress(name: "Alice Smith", address: "alice.smith@example.com"))
    #expect(quoted.map { AccountOnboardingHelper.isValidEmail($0.address) } == true)

    let angleOnly = AccountOnboardingHelper.parseRecipientAddress("<bob@example.com>")
    #expect(angleOnly == EmailAddress(name: nil, address: "bob@example.com"))
    #expect(angleOnly.map { AccountOnboardingHelper.isValidEmail($0.address) } == true)

    let plain = AccountOnboardingHelper.parseRecipientAddress("bob@example.com")
    #expect(plain == EmailAddress(name: nil, address: "bob@example.com"))
    #expect(plain.map { AccountOnboardingHelper.isValidEmail($0.address) } == true)

    let empty = AccountOnboardingHelper.parseRecipientAddress("   ")
    #expect(empty == nil)

    let mixed = AccountOnboardingHelper.parseRecipientAddresses(
        "Alice <alice@example.com>, bob@example.com; \"Team Lead\" <lead@company.io>"
    )
    #expect(mixed == [
        EmailAddress(name: "Alice", address: "alice@example.com"),
        EmailAddress(name: nil, address: "bob@example.com"),
        EmailAddress(name: "Team Lead", address: "lead@company.io"),
    ])
    #expect(mixed.allSatisfy { AccountOnboardingHelper.isValidEmail($0.address) })

    let invalidCases = [
        "Alice <not-an-email>",
        "Alice <>",
        "Alice <alice@example.com> trailing",
        "plain-invalid",
    ]
    for raw in invalidCases {
        let parsed = AccountOnboardingHelper.parseRecipientAddress(raw)
        #expect(parsed != nil)
        #expect(parsed.map { AccountOnboardingHelper.isValidEmail($0.address) } == false)
    }

    let mixedWithInvalid = AccountOnboardingHelper.parseRecipientAddresses(
        "Alice <alice@example.com>, bad-recipient"
    )
    #expect(mixedWithInvalid.count == 2)
    #expect(!mixedWithInvalid.allSatisfy { AccountOnboardingHelper.isValidEmail($0.address) })
}

@Test func accountSignatureAndComposeAttachmentModelsWorkCleanly() throws {
    // 1. AccountInfo legacy JSON (without signature) and explicit signature round-trip
    let legacyInfoJson = """
    {
      "id": "work",
      "display_name": "Work Gmail",
      "email": {"name": "Alice", "address": "alice@work.example"},
      "color": "blue",
      "protocol": "gmail_api",
      "enabled": true,
      "proxy": null,
      "state": "connected",
      "unread_count": 3,
      "last_sync_ts": 1735276800,
      "last_error": null
    }
    """.data(using: .utf8)!
    let legacyInfo = try JSONDecoder().decode(AccountInfo.self, from: legacyInfoJson)
    #expect(legacyInfo.id == "work")
    #expect(legacyInfo.signature == nil)

    let signedInfoJson = """
    {
      "id": "work",
      "display_name": "Work Gmail",
      "email": {"name": "Alice", "address": "alice@work.example"},
      "color": "blue",
      "protocol": "gmail_api",
      "enabled": true,
      "proxy": null,
      "signature": "Best regards,\\nAlice Chen",
      "state": "connected",
      "unread_count": 3,
      "last_sync_ts": 1735276800,
      "last_error": null
    }
    """.data(using: .utf8)!
    let signedInfo = try JSONDecoder().decode(AccountInfo.self, from: signedInfoJson)
    #expect(signedInfo.signature == "Best regards,\nAlice Chen")
    let reencodedInfo = try JSONDecoder().decode(AccountInfo.self, from: try JSONEncoder().encode(signedInfo))
    #expect(reencodedInfo == signedInfo)

    // 2. AccountConfig legacy JSON (without signature) and explicit signature round-trip
    let legacyConfigJson = """
    {
      "id": "personal",
      "display_name": "Personal",
      "email": {"address": "alice@personal.example"},
      "color": "green",
      "protocol": "imap_smtp",
      "enabled": true,
      "sync_on_start": true
    }
    """.data(using: .utf8)!
    let legacyConfig = try JSONDecoder().decode(AccountConfig.self, from: legacyConfigJson)
    #expect(legacyConfig.id == "personal")
    #expect(legacyConfig.signature == nil)

    let signedConfig = AccountConfig(
        id: "personal",
        displayName: "Personal",
        email: EmailAddress(name: "Alice", address: "alice@personal.example"),
        color: .green,
        protocolType: .imapSmtp,
        signature: "Sent from Plume"
    )
    let encodedConfigData = try JSONEncoder().encode(signedConfig)
    let decodedConfig = try JSONDecoder().decode(AccountConfig.self, from: encodedConfigData)
    #expect(decodedConfig.signature == "Sent from Plume")

    // 3. OutboxAttachmentRef & UploadAttachmentResult snake_case wire contract
    let ref = OutboxAttachmentRef(
        uploadId: "a1b2c3d4-e5f6-7890-abcd-ef1234567890",
        filename: "Q4-Report.pdf",
        contentType: "application/pdf",
        path: "/tmp/uploads/a1b2c3d4-e5f6-7890-abcd-ef1234567890"
    )
    let refData = try JSONEncoder().encode(ref)
    let refObj = try #require(try JSONSerialization.jsonObject(with: refData) as? [String: Any])
    #expect(refObj["upload_id"] as? String == ref.uploadId)
    #expect(refObj["filename"] as? String == "Q4-Report.pdf")
    #expect(refObj["content_type"] as? String == "application/pdf")
    #expect(refObj["path"] as? String == ref.path)
    #expect(try JSONDecoder().decode(OutboxAttachmentRef.self, from: refData) == ref)

    let uploadResJson = """
    {
      "upload_id": "up-123",
      "filename": "notes.md",
      "content_type": "text/markdown",
      "size_bytes": 2048,
      "path": "/var/plume/uploads/up-123"
    }
    """.data(using: .utf8)!
    let uploadRes = try JSONDecoder().decode(UploadAttachmentResult.self, from: uploadResJson)
    #expect(uploadRes.uploadId == "up-123")
    #expect(uploadRes.filename == "notes.md")
    #expect(uploadRes.contentType == "text/markdown")
    #expect(uploadRes.sizeBytes == 2048)
    #expect(uploadRes.path == "/var/plume/uploads/up-123")
    #expect(uploadRes.outboxRef == OutboxAttachmentRef(
        uploadId: "up-123",
        filename: "notes.md",
        contentType: "text/markdown",
        path: "/var/plume/uploads/up-123"
    ))

    // 4. ComposeAttachmentLimits, MIME inference, SF Symbol, and size formatting
    #expect(ComposeAttachmentLimits.maxTotalBytes == 25 * 1024 * 1024)
    #expect(ComposeAttachmentLimits.wouldExceedLimit(existingBytes: 20 * 1024 * 1024, addingBytes: 5 * 1024 * 1024) == false)
    #expect(ComposeAttachmentLimits.wouldExceedLimit(existingBytes: 20 * 1024 * 1024, addingBytes: 5 * 1024 * 1024 + 1) == true)

    let expectedMimes: [(String, String)] = [
        ("report.PDF", "application/pdf"),
        ("shot.png", "image/png"),
        ("photo.jpg", "image/jpeg"),
        ("photo.jpeg", "image/jpeg"),
        ("anim.gif", "image/gif"),
        ("banner.webp", "image/webp"),
        ("readme.txt", "text/plain"),
        ("notes.md", "text/markdown"),
        ("data.csv", "text/csv"),
        ("payload.json", "application/json"),
        ("bundle.zip", "application/zip"),
        ("legacy.doc", "application/msword"),
        ("spec.docx", "application/vnd.openxmlformats-officedocument.wordprocessingml.document"),
        ("sheet.xls", "application/vnd.ms-excel"),
        ("sheet.xlsx", "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"),
        ("deck.ppt", "application/vnd.ms-powerpoint"),
        ("deck.pptx", "application/vnd.openxmlformats-officedocument.presentationml.presentation"),
        ("archive.unknownext", "application/octet-stream"),
        ("noextension", "application/octet-stream"),
    ]
    for (name, mime) in expectedMimes {
        #expect(ComposeAttachment.inferContentType(forFilename: name) == mime, "MIME mismatch for \(name)")
    }

    #expect(ComposeAttachment.sfSymbolName(forFilename: "deck.pdf", contentType: "application/pdf") == "doc.richtext")
    #expect(ComposeAttachment.sfSymbolName(forFilename: "shot.png", contentType: "image/png") == "photo")
    #expect(ComposeAttachment.sfSymbolName(forFilename: "bundle.zip", contentType: "application/zip") == "doc.zipper")
    #expect(ComposeAttachment.sfSymbolName(forFilename: "budget.xlsx", contentType: "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet") == "tablecells")
    #expect(ComposeAttachment.sfSymbolName(forFilename: "notes.txt", contentType: "text/plain") == "doc.text")

    #expect(ComposeAttachment.formattedByteSize(0) == "0 B")
    #expect(ComposeAttachment.formattedByteSize(512) == "512 B")
    #expect(ComposeAttachment.formattedByteSize(1024) == "1 KB")
    #expect(ComposeAttachment.formattedByteSize(1536) == "1.5 KB")
    #expect(ComposeAttachment.formattedByteSize(2 * 1024 * 1024) == "2 MB")
    #expect(ComposeAttachment.formattedByteSize(2_621_440) == "2.5 MB")

    // ComposeAttachment readiness for send
    let uploading = ComposeAttachment(filename: "a.pdf", contentType: "application/pdf", sizeBytes: 100, isUploading: true)
    #expect(uploading.outboxRef == nil)
    let errored = ComposeAttachment(uploadId: "up-1", filename: "a.pdf", contentType: "application/pdf", sizeBytes: 100, isUploading: false, error: "failed")
    #expect(errored.outboxRef == nil)
    let ready = ComposeAttachment(uploadId: "up-1", filename: "a.pdf", contentType: "application/pdf", sizeBytes: 100, path: "/uploads/up-1", isUploading: false, error: nil)
    #expect(ready.outboxRef == OutboxAttachmentRef(uploadId: "up-1", filename: "a.pdf", contentType: "application/pdf", path: "/uploads/up-1"))
}

@Test func composeSignatureHelperInsertSwapAndPolishSplitWorkCleanly() {
    #expect(ComposeSignatureHelper.delimiter == "\n\n-- \n")

    // Normalization
    #expect(ComposeSignatureHelper.normalize(nil) == nil)
    #expect(ComposeSignatureHelper.normalize("   \n\t\r\n  ") == nil)
    #expect(ComposeSignatureHelper.normalize("\n\nBest,\r\nAlice Chen\n\n") == "Best,\nAlice Chen")

    let sigA = "Best,\nAlice (Work)"
    let sigB = "Cheers,\nAlice"

    // 1. Initial insert: empty body, drafted body, quoted reply, whitespace-only, idempotency
    let emptyWithSig = ComposeSignatureHelper.applyInitialSignature(body: "", signature: sigA)
    #expect(emptyWithSig == "\n\n-- \nBest,\nAlice (Work)")
    #expect(ComposeSignatureHelper.applyInitialSignature(body: emptyWithSig, signature: sigA) == emptyWithSig)

    #expect(ComposeSignatureHelper.applyInitialSignature(body: "", signature: "  \n ") == "")
    #expect(ComposeSignatureHelper.applyInitialSignature(body: "Hello", signature: nil) == "Hello")

    let draftWithSig = ComposeSignatureHelper.applyInitialSignature(body: "Hi Bob,\nLet's meet.\n", signature: sigA)
    #expect(draftWithSig == "Hi Bob,\nLet's meet.\n\n-- \nBest,\nAlice (Work)")
    #expect(ComposeSignatureHelper.applyInitialSignature(body: draftWithSig, signature: sigA) == draftWithSig)

    let quotedReply = "\n\nOn Dec 29, 2026, Bob wrote:\nAre we still on for 3pm?"
    let replyWithSig = ComposeSignatureHelper.applyInitialSignature(body: quotedReply, signature: sigA)
    #expect(replyWithSig == "\n\nOn Dec 29, 2026, Bob wrote:\nAre we still on for 3pm?\n\n-- \nBest,\nAlice (Work)")
    #expect(ComposeSignatureHelper.applyInitialSignature(body: replyWithSig, signature: sigA) == replyWithSig)

    // 2. Swap A -> B, A -> nil, nil -> B, A -> A, and whitespace/CRLF normalization
    let swappedAB = ComposeSignatureHelper.swapSignature(in: draftWithSig, from: sigA, to: sigB)
    #expect(swappedAB == "Hi Bob,\nLet's meet.\n\n-- \nCheers,\nAlice")

    let swappedEmptyAB = ComposeSignatureHelper.swapSignature(in: emptyWithSig, from: sigA, to: sigB)
    #expect(swappedEmptyAB == "\n\n-- \nCheers,\nAlice")

    let swappedANil = ComposeSignatureHelper.swapSignature(in: draftWithSig, from: sigA, to: nil)
    #expect(swappedANil == "Hi Bob,\nLet's meet.")

    let swappedEmptyANil = ComposeSignatureHelper.swapSignature(in: emptyWithSig, from: sigA, to: "   \n")
    #expect(swappedEmptyANil == "")

    let swappedNilB = ComposeSignatureHelper.swapSignature(in: "Hi Bob,", from: nil, to: sigB)
    #expect(swappedNilB == "Hi Bob,\n\n-- \nCheers,\nAlice")

    let swappedEmptyNilB = ComposeSignatureHelper.swapSignature(in: "", from: nil, to: sigB)
    #expect(swappedEmptyNilB == "\n\n-- \nCheers,\nAlice")

    // Idempotent swap: no duplicate delimiter
    #expect(ComposeSignatureHelper.swapSignature(in: draftWithSig, from: sigA, to: sigA) == draftWithSig)
    #expect(ComposeSignatureHelper.swapSignature(in: swappedNilB, from: nil, to: sigB) == swappedNilB)

    // Tolerates single-newline before `-- ` if user backspaced one blank line
    let tightBody = "Hi Bob,\n-- \nBest,\nAlice (Work)"
    #expect(ComposeSignatureHelper.swapSignature(in: tightBody, from: sigA, to: sigB) == "Hi Bob,\n\n-- \nCheers,\nAlice")

    // Preserves user reply typed above quoted text when swapping accounts
    let editedReply = "Yes, 3pm works!\n\nOn Dec 29, 2026, Bob wrote:\nAre we still on for 3pm?\n\n-- \nBest,\nAlice (Work)"
    #expect(
        ComposeSignatureHelper.swapSignature(in: editedReply, from: sigA, to: sigB)
            == "Yes, 3pm works!\n\nOn Dec 29, 2026, Bob wrote:\nAre we still on for 3pm?\n\n-- \nCheers,\nAlice"
    )

    // Manual deletion & custom edit resilience (never corrupts user body or duplicates `-- `)
    let manuallyDeleted = "Hi Bob,\nSee you at 3pm."
    #expect(ComposeSignatureHelper.swapSignature(in: manuallyDeleted, from: sigA, to: sigB) == manuallyDeleted)
    #expect(ComposeSignatureHelper.swapSignature(in: manuallyDeleted, from: sigA, to: nil) == manuallyDeleted)

    let manuallyEditedSig = "Hi Bob,\n\n-- \nCustom one-off signoff"
    #expect(ComposeSignatureHelper.swapSignature(in: manuallyEditedSig, from: sigA, to: sigB) == manuallyEditedSig)

    // 3. AI Polish splitBodyAndSignature + rejoin round-trip
    let split1 = ComposeSignatureHelper.splitBodyAndSignature(draftWithSig, signature: sigA)
    #expect(split1.editableBody == "Hi Bob,\nLet's meet.")
    #expect(split1.trailingSignatureBlock == "\n\n-- \nBest,\nAlice (Work)")
    #expect(split1.editableBody + split1.trailingSignatureBlock == draftWithSig)

    let polishedRejoined = ComposeSignatureHelper.rejoin(
        editableBody: "Hi Bob,\n\nCould we meet briefly tomorrow?\n",
        trailingSignatureBlock: split1.trailingSignatureBlock
    )
    #expect(polishedRejoined == "Hi Bob,\n\nCould we meet briefly tomorrow?\n\n-- \nBest,\nAlice (Work)")

    let splitEmpty = ComposeSignatureHelper.splitBodyAndSignature(emptyWithSig, signature: sigA)
    #expect(splitEmpty.editableBody == "")
    #expect(splitEmpty.trailingSignatureBlock == "\n\n-- \nBest,\nAlice (Work)")

    let splitNoSig = ComposeSignatureHelper.splitBodyAndSignature("Plain body\n\n---\nSection 2", signature: nil)
    #expect(splitNoSig.editableBody == "Plain body\n\n---\nSection 2")
    #expect(splitNoSig.trailingSignatureBlock == "")

    let splitManualRfc = ComposeSignatureHelper.splitBodyAndSignature("Plain body\n\n-- \nManual Sig", signature: nil)
    #expect(splitManualRfc.editableBody == "Plain body")
    #expect(splitManualRfc.trailingSignatureBlock == "\n\n-- \nManual Sig")
}

@Test func plumeApiClientUnixSocketRoundTripsComposeAttachmentsAndBccContract() async throws {
    let sockPath = "/tmp/plume-compose-\(UUID().uuidString.prefix(8)).sock"
    defer { unlink(sockPath) }

    let listenFd = try bindUnixSocketForTest(at: sockPath)
    defer { Darwin.close(listenFd) }
    #expect(Darwin.listen(listenFd, 8) == 0)

    final class Box: @unchecked Sendable {
        var requests: [[String: Any]] = []
    }
    let box = Box()

    let serverTask = startDedicatedThread {
        for _ in 0..<4 {
            let conn = Darwin.accept(listenFd, nil, nil)
            if conn < 0 { break }
            defer { Darwin.close(conn) }

            var raw = Data()
            var chunk = [UInt8](repeating: 0, count: 4096)
            while true {
                let n = Darwin.read(conn, &chunk, chunk.count)
                if n <= 0 { break }
                raw.append(contentsOf: chunk[0..<n])
                if raw.contains(0x0A) { break }
            }
            guard let lineData = (raw.split(separator: 0x0A) as [Data]).first.map(Data.init),
                  let reqObj = try? JSONSerialization.jsonObject(with: lineData) as? [String: Any],
                  let id = reqObj["id"] as? String,
                  let method = reqObj["method"] as? String else {
                continue
            }
            let params = reqObj["params"] as? [String: Any] ?? [:]
            box.requests.append(reqObj)

            let resultObj: Any
            switch method {
            case "attachments.upload":
                let filename = params["filename"] as? String ?? "attachment.bin"
                let contentType = params["content_type"] as? String ?? "application/octet-stream"
                let b64 = params["data_base64"] as? String ?? ""
                let size = Data(base64Encoded: b64)?.count ?? 0
                resultObj = [
                    "upload_id": "up-abc-123",
                    "filename": filename,
                    "content_type": contentType,
                    "size_bytes": size,
                    "path": "/tmp/uploads/up-abc-123",
                ]
            case "attachments.delete":
                resultObj = ["deleted": true]
            case "drafts.save":
                resultObj = [
                    "uid": 77,
                    "message_id": "work:Drafts:77",
                ]
            case "send.enqueue":
                resultObj = [
                    "id": "outbox-1",
                    "idempotency_key": params["idempotency_key"] as? String ?? "k",
                    "account_id": params["account_id"] as? String ?? "work",
                    "subject": params["subject"] as? String ?? "",
                    "to": params["to"] ?? [],
                    "status": "undo_window",
                    "undo_until_ts": 1_735_300_010,
                    "send_at_ts": NSNull(),
                    "attempts": 0,
                    "last_error": NSNull(),
                    "created_at_ts": 1_735_300_000,
                    "updated_at_ts": 1_735_300_000,
                ]
            default:
                resultObj = [:]
            }

            let respObj: [String: Any] = ["id": id, "result": resultObj]
            if var respData = try? JSONSerialization.data(withJSONObject: respObj) {
                respData.append(0x0A)
                _ = respData.withUnsafeBytes { ptr in
                    Darwin.write(conn, ptr.baseAddress, respData.count)
                }
            }
        }
    }

    let client = PlumeAPIClient(config: .localSocket(path: sockPath))
    let payloadBytes = Data("PDF-HELLO-WORLD".utf8)

    let uploaded = try await client.uploadAttachment(
        filename: "report.pdf",
        contentType: "application/pdf",
        data: payloadBytes
    )
    #expect(uploaded.uploadId == "up-abc-123")
    #expect(uploaded.filename == "report.pdf")
    #expect(uploaded.contentType == "application/pdf")
    #expect(uploaded.sizeBytes == payloadBytes.count)
    #expect(uploaded.path == "/tmp/uploads/up-abc-123")

    let deleted = try await client.deleteAttachment(uploadId: uploaded.uploadId)
    #expect(deleted == true)

    let draftRes = try await client.saveDraft(
        accountId: "work",
        replaceUid: 55,
        to: [EmailAddress(name: "Bob", address: "bob@example.com")],
        cc: [EmailAddress(address: "cc@example.com")],
        bcc: [EmailAddress(name: "Secret", address: "bcc@example.com")],
        subject: "Q4 Update",
        textBody: "Draft body"
    )
    #expect(draftRes.uid == 77)
    #expect(draftRes.messageId == "work:Drafts:77")

    let outbox = try await client.enqueueSend(
        accountId: "work",
        to: [EmailAddress(name: "Bob", address: "bob@example.com")],
        cc: [EmailAddress(address: "cc@example.com")],
        bcc: [EmailAddress(name: "Secret", address: "bcc@example.com")],
        subject: "Q4 Update",
        textBody: "Final body",
        inReplyTo: "<m1@example.com>",
        attachments: [uploaded.outboxRef],
        undoWindowSecs: 10
    )
    #expect(outbox.id == "outbox-1")
    #expect(outbox.status == .undoWindow)

    await serverTask.value

    #expect(box.requests.map { $0["method"] as? String } == [
        "attachments.upload",
        "attachments.delete",
        "drafts.save",
        "send.enqueue",
    ])

    let uploadParams = box.requests[0]["params"] as? [String: Any]
    #expect(uploadParams?["filename"] as? String == "report.pdf")
    #expect(uploadParams?["content_type"] as? String == "application/pdf")
    #expect(uploadParams?["data_base64"] as? String == payloadBytes.base64EncodedString())

    let deleteParams = box.requests[1]["params"] as? [String: Any]
    #expect(deleteParams?["upload_id"] as? String == "up-abc-123")

    let draftParams = box.requests[2]["params"] as? [String: Any]
    let draftBcc = draftParams?["bcc"] as? [[String: Any]]
    #expect(draftBcc?.count == 1)
    #expect(draftBcc?.first?["address"] as? String == "bcc@example.com")
    let draftCc = draftParams?["cc"] as? [[String: Any]]
    #expect(draftCc?.first?["address"] as? String == "cc@example.com")

    let sendParams = box.requests[3]["params"] as? [String: Any]
    let sendBcc = sendParams?["bcc"] as? [[String: Any]]
    #expect(sendBcc?.count == 1)
    #expect(sendBcc?.first?["address"] as? String == "bcc@example.com")
    let sendAttachments = sendParams?["attachments"] as? [[String: Any]]
    #expect(sendAttachments?.count == 1)
    #expect(sendAttachments?.first?["upload_id"] as? String == "up-abc-123")
    #expect(sendAttachments?.first?["filename"] as? String == "report.pdf")
    #expect(sendAttachments?.first?["content_type"] as? String == "application/pdf")
    #expect(sendAttachments?.first?["path"] as? String == "/tmp/uploads/up-abc-123")
}

@Test func plumeApiClientRejectsOversizedAttachmentBeforeTransport() async {
    let client = PlumeAPIClient(config: .localSocket(path: "/tmp/plume-nonexistent-\(UUID().uuidString).sock"))
    let oversized = Data(count: ComposeAttachmentLimits.maxTotalBytes + 1)

    do {
        _ = try await client.uploadAttachment(
            filename: "huge.bin",
            contentType: "application/octet-stream",
            data: oversized
        )
        Issue.record("Expected attachmentTooLarge error")
    } catch let error as PlumeClientError {
        if case .attachmentTooLarge(let maxBytes) = error {
            #expect(maxBytes == ComposeAttachmentLimits.maxTotalBytes)
            #expect((error.errorDescription ?? "").contains("25 MB"))
        } else {
            Issue.record("Expected attachmentTooLarge, got \(error)")
        }
    } catch {
        Issue.record("Unexpected error type: \(error)")
    }
}

@Test func plumeApiClientRemoteHttpUploadsAttachmentBinary() async throws {
    let listenFd = Darwin.socket(AF_INET, SOCK_STREAM, 0)
    #expect(listenFd >= 0)
    defer { Darwin.close(listenFd) }

    var reuse: Int32 = 1
    _ = setsockopt(listenFd, SOL_SOCKET, SO_REUSEADDR, &reuse, socklen_t(MemoryLayout<Int32>.size))

    var addr = sockaddr_in()
    addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
    addr.sin_family = sa_family_t(AF_INET)
    addr.sin_port = 0
    addr.sin_addr = in_addr(s_addr: inet_addr("127.0.0.1"))

    let bindRes = withUnsafePointer(to: &addr) { ptr in
        ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
            Darwin.bind(listenFd, sa, socklen_t(MemoryLayout<sockaddr_in>.size))
        }
    }
    #expect(bindRes == 0)
    #expect(Darwin.listen(listenFd, 4) == 0)

    var boundAddr = sockaddr_in()
    var addrLen = socklen_t(MemoryLayout<sockaddr_in>.size)
    let nameRes = withUnsafeMutablePointer(to: &boundAddr) { ptr in
        ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
            Darwin.getsockname(listenFd, sa, &addrLen)
        }
    }
    #expect(nameRes == 0)
    let port = UInt16(bigEndian: boundAddr.sin_port)

    final class HttpCapture: @unchecked Sendable {
        var requestHead: String = ""
        var bodyBytes: Data = Data()
    }
    let capture = HttpCapture()

    let serverTask = startDedicatedThread {
        let conn = Darwin.accept(listenFd, nil, nil)
        guard conn >= 0 else { return }
        defer { Darwin.close(conn) }

        var raw = Data()
        var chunk = [UInt8](repeating: 0, count: 4096)
        let sep = Data("\r\n\r\n".utf8)
        var contentLength = 0
        var headerEndOffset: Int?

        while true {
            let n = Darwin.read(conn, &chunk, chunk.count)
            if n <= 0 { break }
            raw.append(contentsOf: chunk[0..<n])
            if headerEndOffset == nil, let range = raw.range(of: sep) {
                headerEndOffset = range.upperBound
                let headStr = String(decoding: raw[..<range.lowerBound], as: UTF8.self)
                capture.requestHead = headStr
                for line in headStr.components(separatedBy: "\r\n") {
                    if line.lowercased().hasPrefix("content-length:") {
                        let val = line.dropFirst("content-length:".count).trimmingCharacters(in: .whitespaces)
                        contentLength = Int(val) ?? 0
                    }
                }
            }
            if let start = headerEndOffset, raw.count - start >= contentLength {
                capture.bodyBytes = Data(raw[start..<(start + contentLength)])
                break
            }
        }

        let respBody = Data("""
        {"upload_id":"http-up-9","filename":"notes.txt","content_type":"text/plain","size_bytes":\(capture.bodyBytes.count),"path":"/srv/uploads/http-up-9"}
        """.utf8)
        let respHead = "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: \(respBody.count)\r\nConnection: close\r\n\r\n"
        var fullResp = Data(respHead.utf8)
        fullResp.append(respBody)
        _ = fullResp.withUnsafeBytes { ptr in
            Darwin.write(conn, ptr.baseAddress, fullResp.count)
        }
    }

    let baseURL = try #require(URL(string: "http://127.0.0.1:\(port)"))
    let client = PlumeAPIClient(config: .remoteHTTP(baseURL: baseURL, token: "secret-tok"))
    let body = Data("hello remote binary".utf8)

    let res = try await client.uploadAttachment(
        filename: "notes.txt",
        contentType: "text/plain",
        data: body
    )
    await serverTask.value

    #expect(res.uploadId == "http-up-9")
    #expect(res.filename == "notes.txt")
    #expect(res.contentType == "text/plain")
    #expect(res.sizeBytes == body.count)
    #expect(capture.requestHead.hasPrefix("POST /api/attachments/upload?"))
    #expect(capture.requestHead.contains("filename=notes.txt"))
    #expect(capture.requestHead.lowercased().contains("authorization: bearer secret-tok"))
    #expect(capture.bodyBytes == body)
}

@Test func composeRecipientValidationAndAttachmentQuotaHelpersWorkCleanly() {
    // 1. Valid To + Cc + Bcc
    let full = ComposeRecipientValidation.validate(
        to: "Alice <alice@example.com>, bob@example.com",
        cc: "carol@example.com",
        bcc: "Audit <audit@example.com>"
    )
    #expect(full.isValid == true)
    #expect(full.to.map(\.address) == ["alice@example.com", "bob@example.com"])
    #expect(full.cc.map(\.address) == ["carol@example.com"])
    #expect(full.bcc.map(\.address) == ["audit@example.com"])

    // 2. Bcc-only send is allowed when Bcc is valid
    let bccOnly = ComposeRecipientValidation.validate(
        to: "",
        cc: "",
        bcc: "secret@example.com"
    )
    #expect(bccOnly.isValid == true)
    #expect(bccOnly.to.isEmpty)
    #expect(bccOnly.bcc.map(\.address) == ["secret@example.com"])

    // 3. Invalid Bcc fails validation even when To is valid
    let invalidBcc = ComposeRecipientValidation.validate(
        to: "alice@example.com",
        cc: "",
        bcc: "not-an-email"
    )
    #expect(invalidBcc.isValid == false)

    // 4. Empty To and empty Bcc fails validation even when Cc is present
    let ccOnly = ComposeRecipientValidation.validate(
        to: "",
        cc: "carol@example.com",
        bcc: ""
    )
    #expect(ccOnly.isValid == false)

    // 5. Cumulative attachment quota ignores failed attachments
    let attOk = ComposeAttachment(
        uploadId: "u1",
        filename: "deck.pdf",
        sizeBytes: 15 * 1024 * 1024,
        isUploading: false
    )
    let attFailed = ComposeAttachment(
        filename: "broken.zip",
        sizeBytes: 20 * 1024 * 1024,
        isUploading: false,
        error: "upload failed"
    )
    let attUploading = ComposeAttachment(
        filename: "img.png",
        sizeBytes: 5 * 1024 * 1024,
        isUploading: true
    )
    let list = [attOk, attFailed, attUploading]
    #expect(ComposeAttachmentLimits.totalBytes(of: list) == 20 * 1024 * 1024)
    #expect(ComposeAttachmentLimits.wouldExceedLimit(existingAttachments: list, addingBytes: 5 * 1024 * 1024) == false)
    #expect(ComposeAttachmentLimits.wouldExceedLimit(existingAttachments: list, addingBytes: 5 * 1024 * 1024 + 1) == true)

    // 6. Deterministic clipboard image filename
    let fixedDate = Date(timeIntervalSince1970: 1_767_000_000) // 2025-12-29 09:20:00 UTC
    #expect(ComposeAttachment.clipboardImageFilename(date: fixedDate) == "screenshot-20251229-092000.png")
}

@Test func composeSignatureHelperHandlesTrailingHorizontalWhitespace() {
    let sigSpaces = "Best,\nAlice "
    let sigTabs = "Best,  \t\nAlice \t"

    #expect(ComposeSignatureHelper.normalize(sigSpaces) == "Best,\nAlice")
    #expect(ComposeSignatureHelper.normalize(sigTabs) == "Best,\nAlice")

    // Idempotent initial insert (must not duplicate `-- ` on re-apply)
    let first = ComposeSignatureHelper.applyInitialSignature(body: "Hi Bob,", signature: sigSpaces)
    #expect(first == "Hi Bob,\n\n-- \nBest,\nAlice")
    let second = ComposeSignatureHelper.applyInitialSignature(body: first, signature: sigSpaces)
    #expect(second == first)

    // Clean replacement and clean removal via swapSignature
    let replaced = ComposeSignatureHelper.swapSignature(in: first, from: sigSpaces, to: "Cheers,\nBob ")
    #expect(replaced == "Hi Bob,\n\n-- \nCheers,\nBob")

    let removed = ComposeSignatureHelper.swapSignature(in: first, from: sigTabs, to: nil)
    #expect(removed == "Hi Bob,")
}

@Test func composePolishApplyDoesNotResurrectSignatureAfterAccountSwitch() {
    let workSig = "Work Sig"
    let personalSig = "Personal Sig"

    // 1. Account A ("Work Sig") starts polish
    let initialBody = ComposeSignatureHelper.applyInitialSignature(body: "Original draft", signature: workSig)
    #expect(initialBody == "Original draft\n\n-- \nWork Sig")
    let split = ComposeSignatureHelper.splitBodyAndSignature(initialBody, signature: workSig)
    #expect(split.editableBody == "Original draft")
    #expect(split.trailingSignatureBlock == "\n\n-- \nWork Sig")

    // 2. Staying on Account A -> applying polish preserves "Work Sig"
    let appliedSameAccount = ComposeSignatureHelper.applyPolishedBody(
        "Polished draft",
        toCurrentBody: initialBody,
        activeSignature: workSig
    )
    #expect(appliedSameAccount == "Polished draft\n\n-- \nWork Sig")

    // 3. Switching Account A ("Work Sig") -> Account B (nil) while polish is open -> applying polish
    //    must NOT resurrect "Work Sig"
    let bodyAfterSwitchToNil = ComposeSignatureHelper.swapSignature(
        in: initialBody,
        from: workSig,
        to: nil
    )
    #expect(bodyAfterSwitchToNil == "Original draft")
    let appliedAfterSwitchToNil = ComposeSignatureHelper.applyPolishedBody(
        "Polished draft",
        toCurrentBody: bodyAfterSwitchToNil,
        activeSignature: nil
    )
    #expect(appliedAfterSwitchToNil == "Polished draft")
    #expect(!appliedAfterSwitchToNil.contains("Work Sig"))

    // 4. Switching Account A ("Work Sig") -> Account C ("Personal Sig") -> applying polish
    //    preserves "Personal Sig" and does not resurrect "Work Sig"
    let bodyAfterSwitchToPersonal = ComposeSignatureHelper.swapSignature(
        in: initialBody,
        from: workSig,
        to: personalSig
    )
    let appliedAfterSwitchToPersonal = ComposeSignatureHelper.applyPolishedBody(
        "Polished draft",
        toCurrentBody: bodyAfterSwitchToPersonal,
        activeSignature: personalSig
    )
    #expect(appliedAfterSwitchToPersonal == "Polished draft\n\n-- \nPersonal Sig")
}

@Test func plumeApiClientRemoteHttpEncodesPlusSignsInUploadQuery() async throws {
    let listenFd = Darwin.socket(AF_INET, SOCK_STREAM, 0)
    #expect(listenFd >= 0)
    defer { Darwin.close(listenFd) }

    var reuse: Int32 = 1
    _ = setsockopt(listenFd, SOL_SOCKET, SO_REUSEADDR, &reuse, socklen_t(MemoryLayout<Int32>.size))

    var addr = sockaddr_in()
    addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
    addr.sin_family = sa_family_t(AF_INET)
    addr.sin_port = 0
    addr.sin_addr = in_addr(s_addr: inet_addr("127.0.0.1"))

    let bindRes = withUnsafePointer(to: &addr) { ptr in
        ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
            Darwin.bind(listenFd, sa, socklen_t(MemoryLayout<sockaddr_in>.size))
        }
    }
    #expect(bindRes == 0)
    #expect(Darwin.listen(listenFd, 4) == 0)

    var boundAddr = sockaddr_in()
    var addrLen = socklen_t(MemoryLayout<sockaddr_in>.size)
    let nameRes = withUnsafeMutablePointer(to: &boundAddr) { ptr in
        ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
            Darwin.getsockname(listenFd, sa, &addrLen)
        }
    }
    #expect(nameRes == 0)
    let port = UInt16(bigEndian: boundAddr.sin_port)

    final class HttpCapture: @unchecked Sendable {
        var requestLine: String = ""
    }
    let capture = HttpCapture()

    let serverTask = startDedicatedThread {
        let conn = Darwin.accept(listenFd, nil, nil)
        guard conn >= 0 else { return }
        defer { Darwin.close(conn) }

        var raw = Data()
        var chunk = [UInt8](repeating: 0, count: 4096)
        let sep = Data("\r\n\r\n".utf8)
        var contentLength = 0
        var headerEndOffset: Int?

        while true {
            let n = Darwin.read(conn, &chunk, chunk.count)
            if n <= 0 { break }
            raw.append(contentsOf: chunk[0..<n])
            if headerEndOffset == nil, let range = raw.range(of: sep) {
                headerEndOffset = range.upperBound
                let headStr = String(decoding: raw[..<range.lowerBound], as: UTF8.self)
                capture.requestLine = headStr.components(separatedBy: "\r\n").first ?? ""
                for line in headStr.components(separatedBy: "\r\n") {
                    if line.lowercased().hasPrefix("content-length:") {
                        let val = line.dropFirst("content-length:".count).trimmingCharacters(in: .whitespaces)
                        contentLength = Int(val) ?? 0
                    }
                }
            }
            if let start = headerEndOffset, raw.count - start >= contentLength {
                break
            }
        }

        let respBody = Data("""
        {"upload_id":"http-plus-1","filename":"C++_Notes.pdf","content_type":"image/svg+xml","size_bytes":4,"path":"/srv/uploads/http-plus-1"}
        """.utf8)
        let respHead = "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: \(respBody.count)\r\nConnection: close\r\n\r\n"
        var fullResp = Data(respHead.utf8)
        fullResp.append(respBody)
        _ = fullResp.withUnsafeBytes { ptr in
            Darwin.write(conn, ptr.baseAddress, fullResp.count)
        }
    }

    let baseURL = try #require(URL(string: "http://127.0.0.1:\(port)"))
    let client = PlumeAPIClient(config: .remoteHTTP(baseURL: baseURL, token: "tok"))

    _ = try await client.uploadAttachment(
        filename: "C++_Notes.pdf",
        contentType: "image/svg+xml",
        data: Data("svg!".utf8)
    )
    await serverTask.value

    // Extract raw query from "POST /api/attachments/upload?<query> HTTP/1.1"
    let parts = capture.requestLine.split(separator: " ")
    let target = parts.count >= 2 ? String(parts[1]) : ""
    let query = target.split(separator: "?", maxSplits: 1).dropFirst().first.map(String.init) ?? ""
    #expect(!query.contains("+"), "raw query must percent-encode '+' as %2B: \(query)")
    #expect(query.contains("C%2B%2B_Notes.pdf"), "filename '+' must be %2B: \(query)")
    #expect(query.contains("svg%2Bxml"), "content_type '+' must be %2B: \(query)")

    // Verify application/x-www-form-urlencoded decoding (as performed by Axum Query / serde_urlencoded)
    var decodedParams: [String: String] = [:]
    for pair in query.split(separator: "&") {
        let kv = pair.split(separator: "=", maxSplits: 1)
        if kv.count == 2 {
            let k = String(kv[0]).replacingOccurrences(of: "+", with: " ").removingPercentEncoding ?? ""
            let v = String(kv[1]).replacingOccurrences(of: "+", with: " ").removingPercentEncoding ?? ""
            decodedParams[k] = v
        }
    }
    #expect(decodedParams["filename"] == "C++_Notes.pdf")
    #expect(decodedParams["content_type"] == "image/svg+xml")
}
