import Foundation
import Testing
@testable import PlumeApp
@testable import PlumeModels
@testable import PlumeAppCore

@Suite("Webhook Notifier Service Security Tests")
struct WebhookNotifierServiceTests {
    @MainActor
    @Test func redirectDelegateRejectsAllHttpRedirects() throws {
        let delegate = WebhookNoRedirectDelegate()
        let session = WebhookNotifierService.makeHardenedSession()
        #expect(session.delegate is WebhookNoRedirectDelegate)

        let sourceURL = try #require(URL(string: "https://hooks.example.com/start"))
        let targetURL = try #require(URL(string: "http://169.254.169.254/latest/meta-data/"))
        let response = try #require(
            HTTPURLResponse(
                url: sourceURL,
                statusCode: 302,
                httpVersion: "HTTP/1.1",
                headerFields: ["Location": targetURL.absoluteString]
            )
        )
        let dummyTask = session.dataTask(with: URLRequest(url: sourceURL))

        var receivedRequest: URLRequest? = URLRequest(url: targetURL)
        delegate.urlSession(
            session,
            task: dummyTask,
            willPerformHTTPRedirection: response,
            newRequest: URLRequest(url: targetURL)
        ) { request in
            receivedRequest = request
        }
        #expect(receivedRequest == nil)
        session.invalidateAndCancel()
    }
}
