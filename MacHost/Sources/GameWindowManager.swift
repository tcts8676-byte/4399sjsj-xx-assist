import Cocoa

final class GameWindowManager {
    static let shared = GameWindowManager()

    private(set) var windows: [GameWindowController] = []
    private var nextInstanceId = 1

    private init() {}

    var isEmpty: Bool { windows.isEmpty }

    @discardableResult
    func open(username: String, uid: String, cookies: [String: String]) -> GameWindowController {
        let instanceId = nextInstanceId
        nextInstanceId += 1
        let wc = GameWindowController(
            username: username,
            uid: uid,
            cookies: cookies,
            instanceId: instanceId
        )
        windows.append(wc)
        wc.showWindow(nil)
        if let w = wc.window {
            // Cascade so multi-open windows are all reachable, staying inside
            // the visible frame (origin starts bottom-right of screen)
            let step = CGFloat((instanceId - 1) % 6) * 28
            var origin = w.frame.origin
            if let vf = NSScreen.main?.visibleFrame {
                origin.x = min(origin.x + step, vf.maxX - w.frame.width - 8)
                origin.y = min(origin.y + step, vf.maxY - w.frame.height - 8)
            } else {
                origin.x += step
                origin.y += step
            }
            w.setFrameOrigin(origin)
            w.makeKeyAndOrderFront(nil)
            w.orderFrontRegardless()
        }
        NSApp.activate(ignoringOtherApps: true)
        return wc
    }

    func remove(_ wc: GameWindowController) {
        windows.removeAll { $0 === wc }
    }

    func index(of wc: GameWindowController) -> Int? {
        windows.firstIndex(where: { $0 === wc })
    }
}
