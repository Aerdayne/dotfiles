import AppKit

let application = NSApplication.shared
let launcher = Launcher()
application.delegate = launcher
application.run()
