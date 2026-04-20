import Strada
import WebKit

final class SwipeCardComponent: BridgeComponent {
    nonisolated override class var name: String { "swipe-card" }

    private var panGesture: UIPanGestureRecognizer?

    override func onReceive(message: Message) {
        guard message.event == "connect" else { return }

        if let existing = panGesture {
            delegate.webView?.removeGestureRecognizer(existing)
        }

        let pan = UIPanGestureRecognizer(target: self, action: #selector(handlePan))
        delegate.webView?.addGestureRecognizer(pan)
        panGesture = pan
    }

    @objc private func handlePan(_ gesture: UIPanGestureRecognizer) {
        guard gesture.state == .ended else { return }
        let velocity = gesture.velocity(in: delegate.webView)
        let direction = velocity.x > 0 ? "like" : "pass"
        reply(to: "connect", with: SwipeData(direction: direction))
    }

    private struct SwipeData: Encodable {
        let direction: String
    }
}
