import UIKit
import Turbo
import Strada
import WebKit

final class TurboWebViewController: VisitableViewController, BridgeDestination {
    private lazy var bridgeDelegate = BridgeDelegate(
        location: visitableURL.absoluteString,
        destination: self,
        componentTypes: [SwipeCardComponent.self]
    )

    // MARK: - Nav bar visibility

    /// Full-screen web views that manage their own navigation chrome.
    /// The native nav bar is hidden for these paths so the web header fills edge-to-edge.
    /// `internal` so AppNavigator's UINavigationControllerDelegate can read it in `willShow`.
    var hidesNativeNavBar: Bool {
        let path = visitableURL.path
        // Full-screen web views that own their own navigation chrome — hide the native bar
        // so the web header fills edge-to-edge without a double-header.
        let rootPaths: Set<String> = ["/", "/discovery", "/likes", "/conversations", "/profile", "/enclave"]
        return path.isEmpty
            || rootPaths.contains(path)
            || path.hasPrefix("/discovery?")
    }

    // MARK: - Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        bridgeDelegate.onViewDidLoad()
        // Belt-and-suspenders: willShow (delegate) fires for animated pushes/pops,
        // but NOT reliably for non-animated setViewControllers calls used on cold start.
        // viewDidLoad is the earliest hook to cover those paths.
        navigationController?.setNavigationBarHidden(hidesNativeNavBar, animated: false)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        bridgeDelegate.onViewWillAppear()
        navigationController?.setNavigationBarHidden(hidesNativeNavBar, animated: animated)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        bridgeDelegate.onViewDidAppear()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        bridgeDelegate.onViewWillDisappear()
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        bridgeDelegate.onViewDidDisappear()
    }

    // MARK: - Web view bridge

    /// Called by Turbo session when this VC receives the shared web view.
    override func visitableDidActivateWebView(_ webView: WKWebView) {
        bridgeDelegate.webViewDidBecomeActive(webView)
        // Sync page <title> → native nav bar title for pushed screens
        webView.addObserver(self, forKeyPath: #keyPath(WKWebView.title), options: .new, context: nil)
    }

    /// Called by Turbo session when the web view moves to another VC.
    override func visitableDidDeactivateWebView() {
        bridgeDelegate.webViewDidBecomeDeactivated()
        visitableView.webView?.removeObserver(self, forKeyPath: #keyPath(WKWebView.title))
    }

    override func observeValue(forKeyPath keyPath: String?,
                               of object: Any?,
                               change: [NSKeyValueChangeKey: Any]?,
                               context: UnsafeMutableRawPointer?) {
        guard keyPath == #keyPath(WKWebView.title) else { return }
        if let title = change?[.newKey] as? String,
           !title.isEmpty,
           title != "Nocturne",
           !title.hasPrefix("Nocturne") {
            navigationItem.title = title
        } else {
            navigationItem.title = nil
        }
    }
}
