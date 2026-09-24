import AppKit

// Entry: NSApplication with AppDelegate (no storyboard / no @main).
let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()
