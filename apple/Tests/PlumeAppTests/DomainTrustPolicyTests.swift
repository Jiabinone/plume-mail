import Darwin
import Foundation
import XCTest
@testable import PlumeClient
@testable import PlumeModels

final class DomainTrustPolicyTests: XCTestCase {
    func testDomainTrustPolicyJSONRoundTrip() throws {
        let rawJSON = """
        {
          "domain": "stripe.com",
          "level": "trusted",
          "note": "Verified billing partner",
          "created_at_ts": 1767000000,
          "updated_at_ts": 1767000100
        }
        """
        let data = Data(rawJSON.utf8)
        let decoded = try JSONDecoder().decode(DomainTrustPolicy.self, from: data)
        XCTAssertEqual(decoded.domain, "stripe.com")
        XCTAssertEqual(decoded.level, .trusted)
        XCTAssertEqual(decoded.note, "Verified billing partner")
        XCTAssertEqual(decoded.createdAtTs, 1_767_000_000)
        XCTAssertEqual(decoded.updatedAtTs, 1_767_000_100)

        let encoded = try JSONEncoder().encode(decoded)
        let redecoded = try JSONDecoder().decode(DomainTrustPolicy.self, from: encoded)
        XCTAssertEqual(redecoded, decoded)
    }

    func testPrivacyShieldStatsJSONRoundTrip() throws {
        let rawJSON = """
        {
          "total_trackers_blocked": 14,
          "messages_scanned": 7,
          "messages_with_trackers": 5,
          "top_tracker_hosts": [
            { "host": "pixel.mailtrack.io", "blocked_count": 5, "message_count": 2 },
            { "host": "open.hubspot.net", "blocked_count": 3, "message_count": 2 }
          ],
          "trusted_policy_count": 1,
          "suspicious_policy_count": 1,
          "blocked_policy_count": 1
        }
        """
        let decoded = try JSONDecoder().decode(PrivacyShieldStats.self, from: Data(rawJSON.utf8))
        XCTAssertEqual(decoded.totalTrackersBlocked, 14)
        XCTAssertEqual(decoded.messagesScanned, 7)
        XCTAssertEqual(decoded.messagesWithTrackers, 5)
        XCTAssertEqual(decoded.totalPolicyCount, 3)
        XCTAssertEqual(decoded.topTrackerHosts.count, 2)
        XCTAssertEqual(decoded.topTrackerHosts[0].host, "pixel.mailtrack.io")
        XCTAssertEqual(decoded.topTrackerHosts[0].blockedCount, 5)
    }

    func testMessageSecurityReportPolicyFieldsDecode() throws {
        let rawJSON = """
        {
          "auth": { "spf": "pass", "dkim": "pass", "dmarc": "pass" },
          "risk_level": "high",
          "signals": [
            {
              "kind": "domain_policy_blocked",
              "severity": "high",
              "detail": "Domain 'tracking-promo.example' is blocked by local policy"
            }
          ],
          "mismatched_links": [],
          "blocked_tracker_count": 2,
          "tracker_hosts": ["pixel.mailtrack.io"],
          "applied_policy": "blocked",
          "policy_domain": "tracking-promo.example"
        }
        """
        let report = try JSONDecoder().decode(MessageSecurityReport.self, from: Data(rawJSON.utf8))
        XCTAssertEqual(report.appliedPolicy, .blocked)
        XCTAssertEqual(report.policyDomain, "tracking-promo.example")
        XCTAssertEqual(report.signals.first?.kind, .domainPolicyBlocked)
        XCTAssertEqual(report.riskLevel, .high)
    }

    func testNormalizeDomainInputValidation() {
        XCTAssertEqual(DomainTrustPolicyHelper.normalizeDomainInput("  Stripe.COM. "), "stripe.com")
        XCTAssertEqual(
            DomainTrustPolicyHelper.normalizeDomainInput("billing@mail.Partner.CO.UK"),
            "mail.partner.co.uk"
        )
        XCTAssertEqual(
            DomainTrustPolicyHelper.normalizeDomainInput("sub-1.example.org"),
            "sub-1.example.org"
        )
        XCTAssertEqual(
            DomainTrustPolicyHelper.normalizeDomainInput("partner.co.uk"),
            "partner.co.uk"
        )
        XCTAssertEqual(
            DomainTrustPolicyHelper.normalizeDomainInput("shop.co.jp"),
            "shop.co.jp"
        )

        let invalidInputs = [
            "",
            "   ",
            "localhost",
            "com",
            "co.uk",
            "com.cn",
            "co.jp",
            "COM.AU",
            "org.uk",
            "edu.cn",
            "com.hk",
            "com.tw",
            "billing@co.uk",
            "alerts@com.cn",
            "*.example.com",
            "https://example.com",
            "example.com/path",
            "example.com:443",
            "bad domain.com",
            "192.168.1.1",
            "-bad.example.com",
            "bad-.example.com",
            "a..b.com",
            "foo.123",
        ]
        for invalid in invalidInputs {
            XCTAssertNil(
                DomainTrustPolicyHelper.normalizeDomainInput(invalid),
                "Expected '\(invalid)' to be rejected"
            )
        }
    }

    func testNormalizeDomainInputSupportsUnicodeIDNMatchingRust() {
        XCTAssertEqual(
            DomainTrustPolicyHelper.normalizeDomainInput("bücher.de"),
            "xn--bcher-kva.de"
        )
        XCTAssertEqual(
            DomainTrustPolicyHelper.normalizeDomainInput("BÜCHER.DE"),
            "xn--bcher-kva.de"
        )
        XCTAssertEqual(
            DomainTrustPolicyHelper.normalizeDomainInput("alerts@bücher.de"),
            "xn--bcher-kva.de"
        )
        XCTAssertEqual(
            DomainTrustPolicyHelper.normalizeDomainInput("mail.bücher.de"),
            "mail.xn--bcher-kva.de"
        )
        XCTAssertEqual(
            DomainTrustPolicyHelper.normalizeDomainInput("测试.中国"),
            "xn--0zwm56d.xn--fiqs8s"
        )

        let invalidIDN = [
            "测试",
            "bücher",
            "alerts@测试",
            "bücher.de/path",
            "bad bücher.de",
        ]
        for bad in invalidIDN {
            XCTAssertNil(
                DomainTrustPolicyHelper.normalizeDomainInput(bad),
                "Expected invalid IDN '\(bad)' to be rejected"
            )
        }
    }

    func testBarWidthFractionIsSafeAndClamped() {
        XCTAssertEqual(DomainTrustPolicyHelper.barWidthFraction(count: 0, maxCount: 0), 0.0)
        XCTAssertEqual(DomainTrustPolicyHelper.barWidthFraction(count: 5, maxCount: 0), 0.0)
        XCTAssertEqual(DomainTrustPolicyHelper.barWidthFraction(count: -2, maxCount: 10), 0.0)
        XCTAssertEqual(DomainTrustPolicyHelper.barWidthFraction(count: 5, maxCount: 10), 0.5, accuracy: 0.0001)
        XCTAssertEqual(DomainTrustPolicyHelper.barWidthFraction(count: 20, maxCount: 10), 1.0, accuracy: 0.0001)
        XCTAssertFalse(DomainTrustPolicyHelper.barWidthFraction(count: 0, maxCount: 0).isNaN)
    }

    func testLocalizedPolicyLabelsExistInEnglishAndChinese() {
        for locale in ["en", "zh-Hans"] {
            for level in DomainTrustLevel.allCases {
                let title = level.localizedTitle(localeCode: locale)
                XCTAssertFalse(title.isEmpty)
                XCTAssertFalse(title.hasPrefix("security.policy.level."))
            }
            for kind in [SecuritySignalKind.domainPolicySuspicious, .domainPolicyBlocked] {
                let desc = kind.localizedDescription(localeCode: locale)
                XCTAssertFalse(desc.isEmpty)
                XCTAssertFalse(desc.hasPrefix("security.signal."))
            }
        }
    }

    func testLocalizedDemoPolicyNotes() {
        XCTAssertEqual(
            DomainTrustPolicyHelper.localizedNote("Verified billing & payment partner", localeCode: "zh-Hans"),
            "已认证的账单与支付合作方"
        )
        XCTAssertEqual(
            DomainTrustPolicyHelper.localizedNote("Unverified invoice notifications", localeCode: "zh-Hans"),
            "未经核验的发票通知域名"
        )
        XCTAssertEqual(
            DomainTrustPolicyHelper.localizedNote("Known aggressive tracking & spoofing domain", localeCode: "zh-Hans"),
            "已知高频追踪与仿冒风险域名"
        )
        XCTAssertEqual(
            DomainTrustPolicyHelper.localizedNote("Known aggressive tracking & spoofing domain", localeCode: "en"),
            "Known aggressive tracking & spoofing domain"
        )
        XCTAssertEqual(
            DomainTrustPolicyHelper.localizedNote("Custom partner note", localeCode: "zh-Hans"),
            "Custom partner note"
        )
    }

    func testUpsertDomainTrustPolicyWithNilNoteOmitsNoteFieldToPreserveExistingNote() async throws {
        let sockPath = "/tmp/plume-policy-note-\(UUID().uuidString.prefix(8)).sock"
        defer { unlink(sockPath) }

        let listenFd = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
        XCTAssertGreaterThanOrEqual(listenFd, 0)
        defer { Darwin.close(listenFd) }

        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        let pathBytes = Array(sockPath.utf8CString)
        withUnsafeMutablePointer(to: &addr.sun_path) { ptr in
            ptr.withMemoryRebound(to: CChar.self, capacity: pathBytes.count) { cPtr in
                for (idx, ch) in pathBytes.enumerated() {
                    cPtr[idx] = ch
                }
            }
        }
        let addrLen = socklen_t(MemoryLayout<sa_family_t>.size + pathBytes.count)
        let bindRes = withUnsafePointer(to: &addr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { saPtr in
                Darwin.bind(listenFd, saPtr, addrLen)
            }
        }
        XCTAssertEqual(bindRes, 0)
        XCTAssertEqual(Darwin.listen(listenFd, 4), 0)

        final class CapturedParams: @unchecked Sendable {
            var params: [String: Any]?
        }
        let captured = CapturedParams()

        let thread = Thread {
            let conn = Darwin.accept(listenFd, nil, nil)
            guard conn >= 0 else { return }
            defer { Darwin.close(conn) }

            var raw = Data()
            var buf = [UInt8](repeating: 0, count: 4096)
            while true {
                let n = Darwin.read(conn, &buf, buf.count)
                if n <= 0 { break }
                raw.append(contentsOf: buf[0..<n])
                if raw.contains(0x0A) { break }
            }
            guard let line = raw.split(separator: 0x0A).first.map(Data.init),
                  let reqObj = try? JSONSerialization.jsonObject(with: line) as? [String: Any],
                  let id = reqObj["id"] as? String else {
                return
            }
            captured.params = reqObj["params"] as? [String: Any]
            let respObj: [String: Any] = [
                "id": id,
                "result": [
                    "domain": "stripe.com",
                    "level": "suspicious",
                    "note": "Existing partner note",
                    "created_at_ts": 1_767_000_000,
                    "updated_at_ts": 1_767_000_200
                ]
            ]
            if let respData = try? JSONSerialization.data(withJSONObject: respObj) {
                var framed = respData
                framed.append(0x0A)
                _ = framed.withUnsafeBytes { rawBuf in
                    Darwin.write(conn, rawBuf.baseAddress, framed.count)
                }
            }
        }
        thread.start()

        let client = PlumeAPIClient(config: .localSocket(path: sockPath))
        let updated = try await client.upsertDomainTrustPolicy(
            domain: "stripe.com",
            level: .suspicious,
            note: nil
        )
        XCTAssertEqual(updated.note, "Existing partner note")
        XCTAssertEqual(captured.params?["domain"] as? String, "stripe.com")
        XCTAssertEqual(captured.params?["level"] as? String, "suspicious")
        XCTAssertNil(captured.params?["note"])
    }
}
