import AppKit
@testable import PlumeAppCore
import Testing
import WebKit

struct EmailWebViewLoadingTests {
    private final class Navigation {}

    @Test @MainActor func spinnerDoesNotObstructTextOrPersistAfterLoading() throws {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = false
        let webView = WKWebView(frame: .zero, configuration: configuration)
        let container = EmailWebViewContainer(webView: webView)
        let progress = try #require(container.subviews.compactMap { $0 as? NSProgressIndicator }.first)
        #expect(progress.isHidden)
        container.reduceMotion = true
        container.showProgress(true)
        #expect(!progress.isHidden)
        #expect(progress.hitTest(.zero) == nil)
        #expect(webView.superview === container)
        container.showProgress(false)
        #expect(progress.isHidden)
    }

    @Test func fastLoadNeverShowsProgress() {
        var loading = EmailWebViewLoading<Navigation>()
        let generation = loading.begin()
        let navigation = Navigation()
        loading.track(navigation, for: generation)

        #expect(!loading.isVisible)
        loading.finish(navigation)
        loading.delayElapsed(for: generation)

        #expect(!loading.isVisible)
        #expect(!loading.isPending(generation))
    }

    @Test func slowLoadShowsProgressUntilBodyCommits() {
        var loading = EmailWebViewLoading<Navigation>()
        let generation = loading.begin()

        loading.delayElapsed(for: generation)
        #expect(loading.isVisible)

        let navigation = Navigation()
        loading.track(navigation, for: generation)
        loading.finish(navigation)

        #expect(!loading.isVisible)
    }

    @Test func supersededNavigationAndDelayCannotChangeNewLoad() {
        var loading = EmailWebViewLoading<Navigation>()
        let oldGeneration = loading.begin()
        let oldNavigation = Navigation()
        loading.track(oldNavigation, for: oldGeneration)
        loading.delayElapsed(for: oldGeneration)
        #expect(loading.isVisible)

        let newGeneration = loading.begin()
        #expect(!loading.isVisible)
        loading.delayElapsed(for: oldGeneration)
        #expect(!loading.isVisible)

        loading.track(oldNavigation, for: oldGeneration)
        loading.processTerminated()
        #expect(loading.isPending(newGeneration))

        let newNavigation = Navigation()
        loading.track(newNavigation, for: newGeneration)
        loading.delayElapsed(for: newGeneration)
        loading.finish(oldNavigation)

        #expect(loading.isVisible)
        loading.finish(newNavigation)
        #expect(!loading.isVisible)
    }

    @Test func failureClearsProgressEvenIfNavigationCouldNotStart() {
        var loading = EmailWebViewLoading<Navigation>()
        let generation = loading.begin()
        loading.delayElapsed(for: generation)

        loading.track(nil, for: generation)

        #expect(!loading.isVisible)
        #expect(!loading.isPending(generation))
    }

    @Test func cancellationInvalidatesPendingRuleCompilationAndDelay() {
        var loading = EmailWebViewLoading<Navigation>()
        let generation = loading.begin()
        loading.delayElapsed(for: generation)

        loading.cancel()
        loading.track(Navigation(), for: generation)
        loading.delayElapsed(for: generation)

        #expect(!loading.isVisible)
        #expect(!loading.isPending(generation))
    }

    @Test func webProcessTerminationClearsActiveNavigationProgress() {
        var loading = EmailWebViewLoading<Navigation>()
        let generation = loading.begin()
        loading.track(Navigation(), for: generation)
        loading.delayElapsed(for: generation)

        loading.processTerminated()

        #expect(!loading.isVisible)
        #expect(!loading.isPending(generation))
    }
}
