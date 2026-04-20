import UIKit
import WebKit
import Turbo
import Strada

class AppNavigator: NSObject {
    private let rootViewController: UINavigationController = {
        let nc = UINavigationController()
        nc.setNavigationBarHidden(true, animated: false)
        return nc
    }()

    private lazy var session: Session = makeSession()
    private lazy var modalSession: Session = makeSession()

    private func makeSession() -> Session {
        let configuration = WKWebViewConfiguration()
        configuration.applicationNameForUserAgent = "hotwire-native-ios"
        let session = Session(webViewConfiguration: configuration)
        Bridge.initialize(session.webView)
        session.webView.isInspectable = true
        session.delegate = self
        session.pathConfiguration = PathConfigurationLoader.shared
        return session
    }

    func start(in window: UIWindow) {
        rootViewController.delegate = self
        rootViewController.setNavigationBarHidden(true, animated: false)
        window.rootViewController = rootViewController
        visit(url: URL(string: "http://localhost:3000/discovery")!, action: .restore)
    }

    private func visit(url: URL, action: VisitAction = .advance) {
        let vc = TurboWebViewController(url: url)

        switch action {
        case .advance:
            rootViewController.pushViewController(vc, animated: true)
        case .replace:
            var stack = rootViewController.viewControllers
            stack[stack.count - 1] = vc
            rootViewController.setViewControllers(stack, animated: false)
        default: // .restore - resets the entire navigation stack (tab roots, cold start)
            rootViewController.setViewControllers([vc], animated: false)
        }

        session.visit(vc)
    }

    private func presentModal(url: URL) {
        let vc = TurboWebViewController(url: url)
        vc.navigationItem.rightBarButtonItem = UIBarButtonItem(
            systemItem: .close,
            primaryAction: UIAction { [weak self] _ in
                self?.rootViewController.dismiss(animated: true)
            }
        )
        let modalNav = UINavigationController(rootViewController: vc)
        modalNav.modalPresentationStyle = .pageSheet
        rootViewController.present(modalNav, animated: true)
        modalSession.visit(vc)
    }

    private func presentation(for url: URL) -> String {
        let props = session.pathConfiguration?.properties(for: url) ?? [:]
        return props["presentation"] as? String ?? "default"
    }
}

extension AppNavigator: UINavigationControllerDelegate {
    func navigationController(_ navigationController: UINavigationController,
                               willShow viewController: UIViewController,
                               animated: Bool) {
        guard let vc = viewController as? TurboWebViewController else { return }
        navigationController.setNavigationBarHidden(vc.hidesNativeNavBar, animated: animated)
    }
}

extension AppNavigator: SessionDelegate {
    func session(_ session: Session, didProposeVisit proposal: VisitProposal) {
        if session === modalSession {
            // Navigation proposed from within a modal (e.g. form submission redirect).
            // If the destination is itself a modal, replace the modal content;
            // otherwise dismiss and navigate in the main stack.
            if presentation(for: proposal.url) == "modal" {
                presentModal(url: proposal.url)
            } else {
                rootViewController.dismiss(animated: true)
                visit(url: proposal.url, action: .restore)
            }
            return
        }

        switch presentation(for: proposal.url) {
        case "replace":
            // Tab roots and auth screens — reset the navigation stack so the back
            // button never appears for these root-level destinations.
            visit(url: proposal.url, action: .restore)
        case "modal":
            presentModal(url: proposal.url)
        default:
            visit(url: proposal.url, action: proposal.options.action)
        }
    }

    func session(_ session: Session, didFailRequestForVisitable visitable: Visitable, error: Error) {
        print("[Turbo] Visit failed: \(error)")
    }

    func sessionWebViewProcessDidTerminate(_ session: Session) {
        session.reload()
    }
}
