import AppKit
import CoreServices
import LauncherCore

final class FolderWatcher {
    private var stream: FSEventStreamRef?
    private let handler: ([String]) -> Void

    static func normalized(_ path: String) -> String {
        var result = path
        if result.hasPrefix("/System/Volumes/Data/") { result.removeFirst("/System/Volumes/Data".count) }
        if result.count > 1 && result.hasSuffix("/") { result.removeLast() }
        return result
    }

    init(paths: [String], handler: @escaping ([String]) -> Void) {
        self.handler = handler
        var context = FSEventStreamContext(version: 0, info: Unmanaged.passUnretained(self).toOpaque(), retain: nil, release: nil, copyDescription: nil)
        let callback: FSEventStreamCallback = { _, info, _, eventPaths, _, _ in
            let watcher = Unmanaged<FolderWatcher>.fromOpaque(info!).takeUnretainedValue()
            watcher.handler((unsafeBitCast(eventPaths, to: NSArray.self) as! [String]).map(FolderWatcher.normalized))
        }
        guard let stream = FSEventStreamCreate(
            nil, callback, &context, paths as CFArray, FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 0.1,
            FSEventStreamCreateFlags(kFSEventStreamCreateFlagUseCFTypes)
        ) else { die("Can't watch \(paths.joined(separator: ", "))") }
        self.stream = stream
        FSEventStreamSetDispatchQueue(stream, .main)
        guard FSEventStreamStart(stream) else { die("Can't start watching \(paths.joined(separator: ", "))") }
    }
}

final class ClipboardWatcher {
    private enum Captured {
        case text(String)
        case image(Data, isPNG: Bool)
    }

    private let store: ClipboardStore
    private let queue = DispatchQueue(label: "local.dotfiles.launcher.clipboard")
    private let pasteboard = NSPasteboard.general
    private var lastChangeCount: Int
    private var timer: Timer?
    private var isLocked = false
    private var isAsleep = false
    private(set) var entries: [ClipboardEntry]

    init(store: ClipboardStore) {
        self.store = store
        entries = store.entries
        lastChangeCount = pasteboard.changeCount
        updateTimer()

        let distributed = DistributedNotificationCenter.default()
        distributed.addObserver(forName: Notification.Name("com.apple.screenIsLocked"), object: nil, queue: .main) { [weak self] _ in
            self?.isLocked = true
            self?.updateTimer()
        }
        distributed.addObserver(forName: Notification.Name("com.apple.screenIsUnlocked"), object: nil, queue: .main) { [weak self] _ in
            self?.isLocked = false
            self?.updateTimer()
        }
        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
            self?.isAsleep = true
            self?.updateTimer()
        }
        workspace.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.isAsleep = false
            self?.updateTimer()
        }
    }

    private func updateTimer() {
        if isLocked || isAsleep {
            timer?.invalidate()
            timer = nil
        } else if timer == nil {
            let timer = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in self?.check() }
            timer.tolerance = 0.05
            RunLoop.main.add(timer, forMode: .common)
            self.timer = timer
            check()
        }
    }

    func check() {
        guard pasteboard.changeCount != lastChangeCount else { return }
        lastChangeCount = pasteboard.changeCount
        let captured: Captured
        if let text = pasteboard.string(forType: .string), !text.isEmpty {
            captured = .text(text)
        } else if let png = pasteboard.data(forType: .png) {
            captured = .image(png, isPNG: true)
        } else if let tiff = pasteboard.data(forType: .tiff) {
            captured = .image(tiff, isPNG: false)
        } else {
            return
        }
        let types = (pasteboard.types ?? []).map(\.rawValue)
        let frontApp = NSWorkspace.shared.frontmostApplication
        let source = frontApp?.localizedName ?? "Unknown app"
        let bundleIdentifier = frontApp?.bundleIdentifier
        let date = Date()
        queue.async { [store] in
            do {
                switch captured {
                case .text(let text):
                    try store.add(.text(text), pasteboardTypes: types, sourceApp: source, sourceBundleIdentifier: bundleIdentifier, date: date)
                case .image(let data, let isPNG):
                    guard let png = isPNG ? data : NSBitmapImageRep(data: data)?.representation(using: .png, properties: [:]) else {
                        log("Can't convert the copied image to PNG")
                        return
                    }
                    try store.add(.image(png), pasteboardTypes: types, sourceApp: source, sourceBundleIdentifier: bundleIdentifier, date: date)
                }
            } catch {
                log("Can't keep the copy: \(error)")
            }
            let snapshot = store.entries
            DispatchQueue.main.async { self.entries = snapshot }
        }
    }

    func setIgnoredApps(_ apps: [String]) {
        queue.async { [store] in store.ignoredApps = apps }
    }

    func clear(completion: @escaping (Error?) -> Void) {
        queue.async { [store] in
            var failure: Error?
            do { try store.clear() } catch { failure = error }
            let snapshot = store.entries
            DispatchQueue.main.async {
                self.entries = snapshot
                completion(failure)
            }
        }
    }

    func imageData(for entry: ClipboardEntry) throws -> Data {
        try store.imageData(for: entry)
    }

    func write(_ content: ClipboardContent) {
        pasteboard.clearContents()
        switch content {
        case .text(let text): pasteboard.setString(text, forType: .string)
        case .image(let data): pasteboard.setData(data, forType: .png)
        }
        lastChangeCount = pasteboard.changeCount
    }
}
