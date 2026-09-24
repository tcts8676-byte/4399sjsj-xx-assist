import Cocoa
import WebKit

class AppDelegate: NSObject, NSApplicationDelegate {
    var loginWindowController: LoginWindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let wc = LoginWindowController()
        wc.showWindow(nil)
        wc.window?.center()
        wc.window?.makeKeyAndOrderFront(nil)
        loginWindowController = wc
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        // Keep running briefly if login is only hidden behind a game window
        // that may still be opening; default true is fine for normal use.
        true
    }

    func applicationShouldTerminateAfterSendingEvent(
        _ sender: NSApplication, to event: NSEvent
    ) -> Bool {
        true
    }
}
