import Foundation
import PlumeModels
import PlumeProductivityKit

/// Delegate that unconditionally rejects HTTP redirects to prevent SSRF bypasses
/// (e.g. an allowed HTTPS endpoint returning `302 Location: http://169.254.169.254/`).
package final class WebhookNoRedirectDelegate: NSObject, URLSessionTaskDelegate, Sendable {
    package func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }
}

/// Executes rate-limited, timeout-bounded outbound webhook HTTP POST requests
/// while strictly isolating `--demo` mode with zero external network calls.
@MainActor
public final class WebhookNotifierService {
    public static let shared = WebhookNotifierService()
    private static let redirectBlocker = WebhookNoRedirectDelegate()

    private let store: WebhookNotifierStore
    private let session: URLSession
    private var lastSentByRuleId: [String: Int64] = [:]
    private var inFlightCount: Int = 0
    private let maxConcurrentRequests = 4

    public static func makeHardenedSession() -> URLSession {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.waitsForConnectivity = false
        cfg.timeoutIntervalForRequest = 10
        cfg.timeoutIntervalForResource = 15
        cfg.httpCookieStorage = nil
        cfg.urlCredentialStorage = nil
        cfg.urlCache = nil
        return URLSession(configuration: cfg, delegate: redirectBlocker, delegateQueue: nil)
    }

    public init(
        store: WebhookNotifierStore = .shared,
        session: URLSession? = nil
    ) {
        self.store = store
        self.session = session ?? Self.makeHardenedSession()
    }

    /// Evaluates matching rules for an incoming mail event and dispatches outbound webhooks.
    public func dispatchEvent(_ event: WebhookEventPayload, isDemo: Bool) async {
        store.configureDemoModeIfNeeded(isDemo: isDemo)
        let nowTs = Int64(Date().timeIntervalSince1970)
        let targets = WebhookNotifierEngine.matchingRules(
            rules: store.rules,
            event: event,
            lastSentByRuleId: lastSentByRuleId,
            nowTs: nowTs
        )
        guard !targets.isEmpty else { return }

        for rule in targets {
            guard inFlightCount < maxConcurrentRequests else { break }
            lastSentByRuleId[rule.id] = nowTs
            inFlightCount += 1
            defer { inFlightCount = max(0, inFlightCount - 1) }
            _ = await deliver(rule: rule, event: event, isDemo: isDemo, nowTs: nowTs)
        }
    }

    /// Sends a test ping (or simulated 200 OK in Demo Mode) for the given rule and logs the outcome.
    @discardableResult
    public func sendTestPing(
        rule: WebhookRule,
        eventKind: WebhookEventKind,
        isDemo: Bool
    ) async -> WebhookDeliveryRecord {
        store.configureDemoModeIfNeeded(isDemo: isDemo)
        let nowTs = Int64(Date().timeIntervalSince1970)
        let sample = WebhookNotifierEngine.sampleEvent(for: eventKind, nowTs: nowTs)
        return await deliver(rule: rule, event: sample, isDemo: isDemo, nowTs: nowTs)
    }

    private func deliver(
        rule: WebhookRule,
        event: WebhookEventPayload,
        isDemo: Bool,
        nowTs: Int64
    ) async -> WebhookDeliveryRecord {
        guard let built = WebhookNotifierEngine.buildRequest(rule: rule, event: event, nowTs: nowTs) else {
            let record = WebhookDeliveryRecord(
                ruleId: rule.id,
                ruleName: rule.name,
                channel: rule.channel,
                eventKind: event.kind,
                endpointHost: WebhookNotifierEngine.maskedEndpointHost(for: rule.endpointUrl),
                statusCode: nil,
                latencyMs: 0,
                success: false,
                isSimulated: isDemo,
                errorSummary: "Blocked or invalid endpoint URL",
                attemptedAtTs: nowTs
            )
            store.appendLog(record)
            return record
        }

        if isDemo {
            let record = WebhookDeliveryRecord(
                ruleId: rule.id,
                ruleName: rule.name,
                channel: rule.channel,
                eventKind: event.kind,
                endpointHost: built.maskedEndpointHost,
                statusCode: 200,
                latencyMs: 18,
                success: true,
                isSimulated: true,
                errorSummary: nil,
                attemptedAtTs: nowTs
            )
            store.appendLog(record)
            return record
        }

        var request = URLRequest(url: built.url, timeoutInterval: 10)
        request.httpMethod = built.method
        request.httpBody = built.bodyData
        for (key, value) in built.headers {
            request.setValue(value, forHTTPHeaderField: key)
        }

        let start = ContinuousClock.now
        do {
            let (_, response) = try await session.data(for: request)
            let elapsedMs = max(1, Int(start.duration(to: .now).components.seconds * 1000)
                + Int(start.duration(to: .now).components.attoseconds / 1_000_000_000_000_000))
            let httpStatus = (response as? HTTPURLResponse)?.statusCode
            let ok = httpStatus.map { (200..<300).contains($0) } ?? false
            let errorSummary: String? = {
                if ok { return nil }
                guard let code = httpStatus else { return "HTTP unknown" }
                if (300..<400).contains(code) {
                    return "HTTP \(code) (redirect blocked)"
                }
                return "HTTP \(code)"
            }()
            let record = WebhookDeliveryRecord(
                ruleId: rule.id,
                ruleName: rule.name,
                channel: rule.channel,
                eventKind: event.kind,
                endpointHost: built.maskedEndpointHost,
                statusCode: httpStatus,
                latencyMs: elapsedMs,
                success: ok,
                isSimulated: false,
                errorSummary: errorSummary,
                attemptedAtTs: nowTs
            )
            store.appendLog(record)
            return record
        } catch {
            let elapsedMs = max(1, Int(start.duration(to: .now).components.seconds * 1000)
                + Int(start.duration(to: .now).components.attoseconds / 1_000_000_000_000_000))
            let record = WebhookDeliveryRecord(
                ruleId: rule.id,
                ruleName: rule.name,
                channel: rule.channel,
                eventKind: event.kind,
                endpointHost: built.maskedEndpointHost,
                statusCode: nil,
                latencyMs: elapsedMs,
                success: false,
                isSimulated: false,
                errorSummary: error.localizedDescription,
                attemptedAtTs: nowTs
            )
            store.appendLog(record)
            return record
        }
    }
}
