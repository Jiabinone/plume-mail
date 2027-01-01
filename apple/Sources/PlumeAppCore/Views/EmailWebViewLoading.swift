import AppKit
import WebKit

package struct EmailWebViewLoading<Navigation: AnyObject> {
    private(set) var generation = 0
    private var isWaiting = false
    private var navigation: Navigation?
    package private(set) var isVisible = false

    package init() {}

    package mutating func begin() -> Int {
        cancel()
        generation += 1
        isWaiting = true
        return generation
    }

    package func isPending(_ generation: Int) -> Bool {
        isWaiting && self.generation == generation
    }

    package mutating func track(_ navigation: Navigation?, for generation: Int) {
        guard isPending(generation) else { return }
        self.navigation = navigation
        if navigation == nil { cancel() }
    }

    package mutating func delayElapsed(for generation: Int) {
        guard isPending(generation) else { return }
        isVisible = true
    }

    package mutating func finish(_ navigation: Navigation?) {
        guard let navigation, self.navigation === navigation else { return }
        cancel()
    }

    package mutating func processTerminated() {
        // 等待规则编译时，新邮件尚未发起 WebKit 导航。
        guard navigation != nil else { return }
        cancel()
    }

    package mutating func cancel() {
        isWaiting = false
        isVisible = false
        navigation = nil
    }
}

package final class EmailWebViewContainer: NSView {
    let webView: WKWebView
    private let progress = EmailWebViewProgressIndicator()
    var reduceMotion = false {
        didSet {
            if reduceMotion != oldValue && !progress.isHidden { updateProgressAnimation() }
        }
    }

    init(webView: WKWebView) {
        self.webView = webView
        super.init(frame: .zero)
        webView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(webView)
        progress.style = .spinning
        progress.controlSize = .small
        progress.isIndeterminate = true
        progress.isDisplayedWhenStopped = true
        progress.isHidden = true
        progress.translatesAutoresizingMaskIntoConstraints = false
        addSubview(progress)
        NSLayoutConstraint.activate([
            webView.topAnchor.constraint(equalTo: topAnchor),
            webView.leadingAnchor.constraint(equalTo: leadingAnchor),
            webView.bottomAnchor.constraint(equalTo: bottomAnchor),
            webView.trailingAnchor.constraint(equalTo: trailingAnchor),
            progress.topAnchor.constraint(equalTo: topAnchor, constant: 18),
            progress.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 26),
            progress.widthAnchor.constraint(equalToConstant: 16),
            progress.heightAnchor.constraint(equalToConstant: 16),
        ])
    }

    required init?(coder: NSCoder) { nil }

    func setProgressLabel(_ label: String) {
        progress.setAccessibilityLabel(label)
    }

    func showProgress(_ isVisible: Bool) {
        guard progress.isHidden == isVisible else { return }
        progress.isHidden = !isVisible
        updateProgressAnimation()
    }

    private func updateProgressAnimation() {
        if progress.isHidden || reduceMotion {
            progress.stopAnimation(nil)
        } else {
            progress.startAnimation(nil)
        }
    }
}

private final class EmailWebViewProgressIndicator: NSProgressIndicator {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}
