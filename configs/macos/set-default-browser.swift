// Asks macOS to make Google Chrome the default browser. macOS shows its own dialog to confirm the change.
// Does nothing when Chrome is the default already. When macOS doesn't make the change this only warns, so that
// ./install carries on.
// Run: swift configs/macos/set-default-browser.swift
import AppKit

let chrome = "com.google.Chrome"

func warn(_ reason: String) -> Never {
    print("Warning: could not make Google Chrome the default browser: \(reason). Set it in System Settings > Desktop & Dock > Default web browser.")
    exit(0)
}

func set(_ schemes: ArraySlice<String>, to application: URL) {
    guard let scheme = schemes.first else {
        print("Google Chrome is now the default browser")
        exit(0)
    }
    NSWorkspace.shared.setDefaultApplication(at: application, toOpenURLsWithScheme: scheme) { error in
        if let error {
            warn(error.localizedDescription)
        }
        set(schemes.dropFirst(), to: application)
    }
}

guard let application = NSWorkspace.shared.urlForApplication(withBundleIdentifier: chrome) else {
    warn("it is not installed")
}
let schemes = ["http", "https"].filter { scheme in
    let handler = NSWorkspace.shared.urlForApplication(toOpen: URL(string: "\(scheme)://example.com")!)
    return handler.flatMap { Bundle(url: $0)?.bundleIdentifier } != chrome
}
if schemes.isEmpty {
    print("Google Chrome is already the default browser")
    exit(0)
}
print("Asking macOS to make Google Chrome the default browser: confirm its dialog")
set(schemes[...], to: application)
RunLoop.main.run()
