# Claude Suggestions Audit Log
_Last updated: 2026-04-13 — session paused at ~2% usage, resuming after 6pm_

---

## Active Issue: Cold-Start Nav Bar Flash

### Symptom
On simulator/device cold start the native iOS navigation bar briefly shows "AppIdea" (the app's bundle name) before discovery loads. After navigating away to another tab and back, discovery shows correctly with no bar.

### Root Cause Analysis
Three compounding causes:
1. **UINavigationController defaults to bar-visible** — there is a gap between `AppNavigator()` object creation and `start()` being called where the nav bar state is the OS default (visible).
2. **`willShow` delegate does not fire for non-animated `setViewControllers`** — `UINavigationControllerDelegate.navigationController(_:willShow:animated:)` is not reliably triggered when `setViewControllers([vc], animated: false)` is called, which is what we use for `.restore` and `.replace` actions on cold start.
3. **Initial visit to `"/"` triggered a redirect** — app was visiting `http://localhost:3000` (root "/") which the server HTTP-302 redirects to `/discovery`. During this redirect Turbo briefly rendered the WKWebView with the page title "AppIdea", and the nav bar was momentarily visible before the redirect proposal arrived.

---

## Changes Applied (need Xcode rebuild to verify)

### `TurboNavigator.swift`
**Change 1:** `rootViewController` initialised with nav bar already hidden via a closure, before `start()` is even called:
```swift
private let rootViewController: UINavigationController = {
    let nc = UINavigationController()
    nc.setNavigationBarHidden(true, animated: false)
    return nc
}()
```

**Change 2:** `rootViewController.delegate = self` set in `start()` to wire `UINavigationControllerDelegate`.

**Change 3:** `UINavigationControllerDelegate.willShow` extension added — fires before animated push/pop animations:
```swift
extension AppNavigator: UINavigationControllerDelegate {
    func navigationController(_ navigationController: UINavigationController,
                               willShow viewController: UIViewController,
                               animated: Bool) {
        guard let vc = viewController as? TurboWebViewController else { return }
        navigationController.setNavigationBarHidden(vc.hidesNativeNavBar, animated: animated)
    }
}
```

**Change 4 (most impactful):** Changed start URL from `"http://localhost:3000"` to `"http://localhost:3000/discovery"` to skip the `/ → /discovery` redirect that was the primary cause of the flash. Server redirects unauthenticated users to `/login`, so both logged-in and logged-out cold starts are handled correctly.
```swift
visit(url: URL(string: "http://localhost:3000/discovery")!, action: .restore)
```

**Change 5:** Removed pre-`setViewControllers` `setNavigationBarHidden` call from `visit()` — delegate + VC lifecycle handles it.

### `TurboWebViewController.swift`
**Change 1:** `hidesNativeNavBar` changed from `private` to `internal` so the `UINavigationControllerDelegate` in `AppNavigator` can read it.

**Change 2:** Restored `setNavigationBarHidden` in both `viewDidLoad` AND `viewWillAppear` as belt-and-suspenders for the non-animated `setViewControllers` paths the delegate misses:
```swift
override func viewDidLoad() {
    super.viewDidLoad()
    bridgeDelegate.onViewDidLoad()
    navigationController?.setNavigationBarHidden(hidesNativeNavBar, animated: false)
}

override func viewWillAppear(_ animated: Bool) {
    super.viewWillAppear(animated)
    bridgeDelegate.onViewWillAppear()
    navigationController?.setNavigationBarHidden(hidesNativeNavBar, animated: animated)
}
```

---

## Defence Layers (current state)
| Layer | What it covers |
|-------|---------------|
| `rootViewController` init closure | Gap between `AppNavigator()` creation and `start()` |
| Start URL = `/discovery` | Eliminates `/ → /discovery` redirect flash |
| `UINavigationControllerDelegate.willShow` | Animated pushes and pops |
| `viewDidLoad` + `viewWillAppear` in TurboWebViewController | Non-animated `setViewControllers` calls |

---

## Status After Latest Build
- **Not yet verified** — user hit usage limit before rebuild could confirm fix.
- All four changes are in place in the Swift files.

---

## Other Known Issues (deferred)
- **Matches tab**: layout issues (not yet addressed)
- **Registry tab**: layout issues (not yet addressed)

---

## Rails-side Files Modified (for reference)
- `app/views/discovery/show.html.erb` — `position: fixed` layout for header, card area, bottom nav
- `app/views/discovery/_profile_card.html.erb` — photo `height: 40dvh`, no `max-w-sm`
- `app/views/shared/_native_bottom_nav.html.erb` — `position: fixed; bottom: 0`
- `app/views/conversations/index.html.erb` — `content_for :full_bleed`, removed double header
- `app/views/conversations/show.html.erb` — `position: fixed` container for keyboard safety
- `app/views/layouts/turbo_native.html.erb` — dynamic `<title>` tag
- `config/turbo_native/path_configuration.json` — discovery rule: `context: modal, presentation: fullScreen`

---

## Resume Checklist
1. [ ] Rebuild iOS app in Xcode (⌘B + run on simulator)
2. [ ] Cold start: verify no "AppIdea" flash on discovery screen
3. [ ] Navigate away to another tab, back to discovery: verify still clean
4. [ ] If flash persists: investigate whether `willShow` is firing (add a `print()` statement inside the delegate method to confirm)
5. [ ] If flash still persists: consider using a `UINavigationController` subclass that overrides `isNavigationBarHidden` to always return `true` for full-screen VCs
6. [ ] After flash confirmed fixed: address Matches tab layout
7. [ ] After Matches: address Registry tab layout
