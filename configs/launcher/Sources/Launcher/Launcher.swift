import AppKit
import Carbon.HIToolbox
import Design
import LauncherCore

struct ProviderKey: Hashable {
    var name: String
    var arguments: [String]
}

struct OpenedMenu {
    enum Content {
        case provider(ProviderKey)
        case settings([SettingEntry])
    }

    var content: Content
    var title: String
    var savedText: String
    var savedSelection: Int
}

struct QueryState {
    var requested = ""
    var loaded: (text: String, output: ProviderOutput)?
    var failed: (text: String, failure: ProviderFailure)?
}

enum ProviderState {
    case loading
    case loaded(ProviderOutput, Date)
    case failed(ProviderFailure)
}

enum RowSource {
    case entry(MenuEntry)
    case app(AppEntry)
    case setting(SettingEntry)
    case settingGroup(SettingEntry, options: [SettingEntry])
    case item(ProviderItem)
    case copy(ClipboardEntry)
    case clearHistory
}

final class Launcher: NSObject, NSApplicationDelegate, NSTextFieldDelegate {
    private let home = FileManager.default.homeDirectoryForCurrentUser
    private lazy var menuLink = home.appendingPathComponent(".config/launcher/menu.json")
    private lazy var providersDirectory = home.appendingPathComponent(".config/launcher/providers")

    private var menu: MenuFile!
    private var entryById: [String: MenuEntry] = [:]
    private var apps: [AppEntry] = []
    private var settings: [SettingEntry] = []
    private var topLevelCandidates: [SearchCandidate] = []
    private var clipboard: ClipboardWatcher!
    private var providerStates: [ProviderKey: ProviderState] = [:]
    private var queryStates: [String: QueryState] = [:]
    private var queryRun: DispatchWorkItem?
    private var openedMenus: [OpenedMenu] = []
    private var toggleStates: [String: Bool] = [:]
    private var toggleChecksRunning: Set<String> = []
    private var toggleCheckDates: [String: Date] = [:]
    private var toggleRechecks: Set<String> = []
    private let loadQueue = DispatchQueue(label: "local.dotfiles.launcher.load")

    private lazy var panel = LauncherPanel()
    private lazy var content = PanelContentView()
    private var panelTop: CGFloat = 0
    private var panelLeft: CGFloat = 0

    private var currentMenuId: String?
    private var typedText: String { content.field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var queryEntry: MenuEntry? {
        guard openedMenus.isEmpty, let id = currentMenuId, let entry = entryById[id], entry.isQuery else { return nil }
        return entry
    }
    private var currentKey: ProviderKey? {
        if let opened = openedMenus.last {
            guard case .provider(let key) = opened.content else { return nil }
            return key
        }
        guard let id = currentMenuId, let entry = entryById[id], !entry.isQuery, case .menu(.provider(let name)) = entry.kind else { return nil }
        return ProviderKey(name: name, arguments: [])
    }
    private var currentLabel: String? { openedMenus.last?.title ?? currentMenuId.flatMap { entryById[$0]?.label } }
    private var currentFailure: ProviderFailure? {
        if let entry = queryEntry {
            guard let failed = queryStates[entry.id]?.failed, failed.text == typedText else { return nil }
            return failed.failure
        }
        guard let key = currentKey, case .failed(let failure)? = providerStates[key] else { return nil }
        return failure
    }
    private var rows: [Row] = []
    private var shown: [RowSource] = []
    private var emptyState: (title: String, text: String)?
    private var selection = 0
    private var isAltHeld = false
    private var banner: Banner?
    private var menuErrorBanner: Banner?
    private var previewCache: (id: String, preview: Preview)?
    private var askedForAccessibility = false
    private var appRescan: DispatchWorkItem?
    private var menuReload: DispatchWorkItem?
    private var appWatcher: FolderWatcher?
    private var menuWatcher: FolderWatcher?
    private var hotKey: EventHotKeyRef?
    private var toggleRecheck: Timer?
    private var cpuBaseline: (ticks: [CPUTicks], date: Date)?
    private var systemStorage: (reading: StorageReading, date: Date)?
    private var isReadingStorage = false
    private var machineFacts: MachineFacts?
    private var systemInfoItems: [ProviderItem] = []
    private var colorSampler: NSColorSampler?

    private static let relativeTime: RelativeDateTimeFormatter = {
        let formatter = RelativeDateTimeFormatter()
        formatter.dateTimeStyle = .named
        formatter.unitsStyle = .full
        return formatter
    }()

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        do { Theme.tokens = try Tokens.load(from: home.appendingPathComponent(".config/design/tokens.json")) } catch { die("\(error)") }
        do { (menu, apps) = try Launcher.loadMenu(at: menuLink, home: home) } catch { die("\(error)") }
        do {
            let directory = home.appendingPathComponent("Library/Application Support/Launcher/clipboard")
            clipboard = ClipboardWatcher(store: try ClipboardStore(directory: directory))
        } catch { die("\(error)") }
        do {
            settings = try SettingsIndex.scan(folder: URL(fileURLWithPath: "/System/Library/ExtensionKit/Extensions"))
            log("Loaded System Settings: \(settings.filter(\.isPane).count) panes, \(settings.filter { !$0.isPane }.count) options")
        } catch { die("\(error)") }
        indexMenu()

        panel.contentView = content
        content.field.delegate = self
        content.onClick = { [weak self] index in
            guard let self else { return }
            self.selection = index
            self.banner = nil
            self.activate(alt: false)
        }
        panel.keyHandler = { [weak self] event in self?.handleKey(event) ?? false }
        panel.modifiersHandler = { [weak self] flags in
            guard let self, self.isAltHeld != flags.contains(.option) else { return }
            self.isAltHeld = flags.contains(.option)
            self.present(rowsChanged: false)
        }
        panel.resignHandler = { [weak self] in self?.hide() }
        installEditMenu()
        reloadRows()
        registerHotKey()

        let appFolders = AppIndex.standardSources(home: home).compactMap { source -> String? in
            if case .folder(let url, _, _) = source { return FolderWatcher.normalized(url.path) }
            return nil
        }
        appWatcher = FolderWatcher(paths: appFolders) { [weak self] paths in
            let relevant = paths.contains { path in
                guard let root = appFolders.first(where: { path == $0 || path.hasPrefix($0 + "/") }) else { return false }
                return path.dropFirst(root.count).split(separator: "/").count <= 1 || path.hasSuffix(".app/Contents")
            }
            guard relevant else { return }
            self?.appRescan?.cancel()
            let work = DispatchWorkItem { self?.rescanApps() }
            self?.appRescan = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: work)
        }
        guard let resolvedMenu = realpath(menuLink.path, nil) else { die("Can't resolve \(menuLink.path)") }
        defer { free(resolvedMenu) }
        let menuFolder = FolderWatcher.normalized(URL(fileURLWithPath: String(cString: resolvedMenu)).deletingLastPathComponent().path)
        menuWatcher = FolderWatcher(paths: [menuFolder]) { [weak self] paths in
            guard paths.contains(menuFolder) else { return }
            self?.menuReload?.cancel()
            let work = DispatchWorkItem { self?.reloadMenu() }
            self?.menuReload = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2, execute: work)
        }
    }

    private static func loadMenu(at url: URL, home: URL) throws -> (MenuFile, [AppEntry]) {
        let menu = try MenuFile.load(from: url)
        let apps = try AppIndex.scan(sources: AppIndex.standardSources(home: home), hiddenApps: menu.hiddenApps, aliases: menu.appAliases)
        for entry in menu.entries {
            guard let icon = entry.icon else { continue }
            if icon.hasPrefix("app:") {
                let target = String(icon.dropFirst(4))
                if !apps.contains(where: { $0.label == target || $0.bundleIdentifier == target }) {
                    throw MenuFileError(file: url.path, line: nil, reason: "entry \"\(entry.id)\": icon \"\(icon)\" names an app that isn't installed")
                }
            } else if NSImage(systemSymbolName: icon, accessibilityDescription: nil) == nil {
                throw MenuFileError(file: url.path, line: nil, reason: "entry \"\(entry.id)\": icon \"\(icon)\" is not an SF Symbol")
            }
        }
        return (menu, apps)
    }

    private func indexMenu() {
        entryById = Dictionary(uniqueKeysWithValues: menu.entries.map { ($0.id, $0) })
        topLevelCandidates = menu.topLevelSearchCandidates(apps: apps, settings: settings)
        clipboard.setIgnoredApps(menu.clipboardIgnoredApps)
    }

    private func installEditMenu() {
        let mainMenu = NSMenu()
        let editItem = NSMenuItem()
        mainMenu.addItem(editItem)
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = edit
        NSApp.mainMenu = mainMenu
    }

    private func registerHotKey() {
        var specification = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let installed = InstallEventHandler(GetApplicationEventTarget(), { _, _, userData in
            Unmanaged<Launcher>.fromOpaque(userData!).takeUnretainedValue().togglePanel()
            return noErr
        }, 1, &specification, Unmanaged.passUnretained(self).toOpaque(), nil)
        guard installed == noErr else { die("InstallEventHandler failed with OSStatus \(installed)") }
        let registered = RegisterEventHotKey(
            UInt32(kVK_Space), UInt32(cmdKey), EventHotKeyID(signature: OSType(0x4C4E4348), id: 1), GetApplicationEventTarget(), 0, &hotKey
        )
        guard registered == noErr else { die("RegisterEventHotKey for cmd + space failed with OSStatus \(registered)") }
    }

    private func togglePanel() {
        if panel.isVisible { hide() } else { showFresh() }
    }

    private func showFresh() {
        currentMenuId = nil
        openedMenus = []
        queryRun?.cancel()
        content.field.stringValue = ""
        selection = 0
        isAltHeld = false
        banner = menuErrorBanner
        reloadRows()
        place()
        DispatchQueue.main.async { self.clipboard.check() }
        content.window?.makeFirstResponder(content.field)
        refreshToggleChecks()
    }

    private func place() {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.screens[0]
        let visible = screen.visibleFrame
        panelTop = visible.maxY - visible.height * 0.15
        panelLeft = visible.midX - PanelContentView.width / 2
        takeCPUBaseline()
        present(rowsChanged: true)
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(content.field)
        toggleRecheck?.invalidate()
        toggleRecheck = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            self?.toggleCheckDates.removeAll()
            self?.refreshToggleChecks()
            guard let self else { return }
            if self.isShowingSystemInfo { self.readSystemInfo() } else { self.takeCPUBaseline() }
        }
        toggleRecheck?.tolerance = 0.1
    }

    private func hide() {
        isAltHeld = false
        toggleRecheck?.invalidate()
        toggleRecheck = nil
        panel.orderOut(nil)
    }

    private func showAgain() {
        if !panel.isVisible { place() } else { present(rowsChanged: true) }
    }

    private func fail(_ message: String, retry: (() -> Void)?) {
        banner = Banner(message: message, action: retry.map { RowCommand(label: "Retry", perform: $0) })
        showAgain()
    }

    func controlTextDidChange(_ notification: Notification) {
        banner = nil
        selection = 0
        queryRun?.cancel()
        if let entry = queryEntry, case .menu(.provider(let name)) = entry.kind {
            let text = typedText
            queryStates[entry.id, default: QueryState()].requested = text
            if !text.isEmpty {
                let work = DispatchWorkItem { [weak self] in self?.startQuery(entry: entry, name: name, text: text) }
                queryRun = work
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15, execute: work)
            }
        }
        reloadRows()
        refreshToggleChecks()
    }

    private func handleKey(_ event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection([.command, .control, .option, .shift])
        switch event.keyCode {
        case UInt16(kVK_UpArrow) where flags.isEmpty:
            move(-1)
        case UInt16(kVK_DownArrow) where flags.isEmpty:
            move(1)
        case UInt16(kVK_Return), UInt16(kVK_ANSI_KeypadEnter):
            guard flags.subtracting([.option, .shift]).isEmpty else { return false }
            activate(alt: flags.contains(.option))
        case UInt16(kVK_Escape) where flags.isEmpty:
            if banner != nil {
                banner = nil
                present(rowsChanged: false)
            } else if currentLabel != nil {
                goBack()
            } else {
                hide()
            }
        case UInt16(kVK_Delete) where flags.isEmpty && content.field.stringValue.isEmpty:
            guard currentLabel != nil else { return false }
            goBack()
        default:
            guard flags == .control, let key = event.charactersIgnoringModifiers else { return false }
            switch key {
            case "n", "j": move(1)
            case "p", "k": move(-1)
            default: return false
            }
        }
        return true
    }

    private func move(_ delta: Int) {
        banner = nil
        guard !rows.isEmpty else {
            present(rowsChanged: false)
            return
        }
        selection = max(0, min(selection + delta, rows.count - 1))
        present(rowsChanged: false)
    }

    private func goBack() {
        if let opened = openedMenus.popLast() {
            content.field.stringValue = opened.savedText
            selection = opened.savedSelection
            banner = nil
            reloadRows(keepingSelection: true)
            refreshToggleChecks()
            return
        }
        open(menu: currentMenuId.flatMap { entryById[$0]?.parentId })
    }

    private func activate(alt: Bool) {
        if let banner {
            if let action = banner.action {
                self.banner = nil
                action.perform()
            } else {
                self.banner = nil
                present(rowsChanged: false)
            }
            return
        }
        if currentFailure != nil {
            if let entry = queryEntry, case .menu(.provider(let name)) = entry.kind {
                startQuery(entry: entry, name: name, text: typedText)
            } else if let key = currentKey {
                startProvider(key)
            }
            return
        }
        guard rows.indices.contains(selection) else { return }
        (alt ? rows[selection].secondary : rows[selection].primary)?.perform()
    }

    private func open(menu id: String?) {
        currentMenuId = id
        openedMenus = []
        queryRun?.cancel()
        content.field.stringValue = ""
        selection = 0
        if banner?.isPersistent == false { banner = nil }
        if let id, entryById[id]?.isQuery == true {
            queryStates[id] = QueryState()
        } else if let key = currentKey {
            startProviderIfStale(key)
        } else if isShowingSystemInfo {
            systemStorage = nil
            readSystemInfo()
        }
        reloadRows()
        refreshToggleChecks()
    }

    private func open(item menu: ProviderMenu, title: String) {
        let key = ProviderKey(name: menu.provider, arguments: menu.arguments)
        openedMenus.append(OpenedMenu(content: .provider(key), title: title, savedText: content.field.stringValue, savedSelection: selection))
        content.field.stringValue = ""
        selection = 0
        if banner?.isPersistent == false { banner = nil }
        startProviderIfStale(key)
        reloadRows()
        refreshToggleChecks()
    }

    private func open(options: [SettingEntry], of pane: SettingEntry) {
        var openPane = pane
        openPane.label = "Open \(pane.label)"
        openedMenus.append(OpenedMenu(content: .settings([openPane] + options), title: pane.label, savedText: content.field.stringValue, savedSelection: selection))
        content.field.stringValue = ""
        selection = 0
        if banner?.isPersistent == false { banner = nil }
        reloadRows()
        refreshToggleChecks()
    }

    private var isShowingSystemInfo: Bool {
        guard openedMenus.isEmpty, let id = currentMenuId, case .menu(.builtin(.systemInfo))? = entryById[id]?.kind else { return false }
        return true
    }

    private func takeCPUBaseline() {
        do {
            cpuBaseline = (try SystemReadings.cpuTicks(), Date())
        } catch {
            fail("System info couldn't read the CPU: \(error)", retry: nil)
        }
    }

    private func readSystemInfo() {
        let now = Date()
        do {
            let ticks = try SystemReadings.cpuTicks()
            var cores: [Double]?
            if let baseline = cpuBaseline, now.timeIntervalSince(baseline.date) >= 0.2 {
                cores = try SystemInfo.shares(from: baseline.ticks, to: ticks)
                cpuBaseline = (ticks, now)
            } else {
                if cpuBaseline == nil { cpuBaseline = (ticks, now) }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
                    guard let self, self.panel.isVisible, self.isShowingSystemInfo else { return }
                    self.readSystemInfo()
                }
            }
            if systemStorage == nil {
                systemStorage = (try SystemReadings.storage(), now)
            } else if let storage = systemStorage, now.timeIntervalSince(storage.date) >= 10, !isReadingStorage {
                isReadingStorage = true
                DispatchQueue.global(qos: .utility).async {
                    let result = Result { try SystemReadings.storage() }
                    DispatchQueue.main.async { [weak self] in
                        guard let self else { return }
                        self.isReadingStorage = false
                        switch result {
                        case .success(let reading): self.systemStorage = (reading, Date())
                        case .failure(let error): self.fail("System info couldn't read the startup disk: \(error)", retry: nil)
                        }
                    }
                }
            }
            if machineFacts == nil { machineFacts = try SystemReadings.facts() }
            let reading = SystemReading(
                cores: cores, loadAverage: try SystemReadings.loadAverage(), memory: try SystemReadings.memory(), storage: systemStorage!.reading,
                battery: try SystemReadings.battery(), bootDate: try SystemReadings.bootDate()
            )
            systemInfoItems = SystemInfo.items(reading, facts: machineFacts!, now: now, timeZone: .current)
        } catch {
            fail("System info couldn't be read: \(error)", retry: nil)
            return
        }
        reloadRows(keepingSelection: true)
    }

    private func startProviderIfStale(_ key: ProviderKey) {
        var isFresh = false
        if case .loaded(let output, let date)? = providerStates[key], Date() < date.addingTimeInterval(output.cacheSeconds) { isFresh = true }
        if case .loading? = providerStates[key] { isFresh = true }
        if !isFresh { startProvider(key) }
    }

    private func reloadRows(keepingSelection: Bool = false) {
        let query = content.field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let menuEntry = currentMenuId.flatMap { entryById[$0] }
        var sources: [RowSource] = []
        var candidates: [SearchCandidate] = []
        var rows: [Row] = []
        emptyState = nil
        let depth = (menuEntry?.depth ?? -1) + 1
        var queryHighlights: [[Range<String.Index>]]?
        let label = currentLabel ?? ""
        let loadingRow = { (name: String) in
            [Row(
                label: "Loading \(label.lowercased())", highlights: [], detail: "\(name) is running", tone: "app",
                icon: .symbol("arrow.triangle.2.circlepath"), accessory: .none, footer: "", footerMonospaced: false
            )]
        }

        switch menuEntry?.kind {
        case nil:
            if case .settings(let entries)? = openedMenus.last?.content {
                sources = entries.map(RowSource.setting)
                candidates = entries.enumerated().map { $1.searchCandidate(order: $0) }
            } else if query.isEmpty {
                sources = menu.topLevel.map(RowSource.entry)
            } else {
                sources = menu.entries.map(RowSource.entry) + apps.map(RowSource.app) + settings.map(RowSource.setting)
                candidates = topLevelCandidates
            }
        case .menu(.children)?:
            sources = menu.children(of: menuEntry!.id).map(RowSource.entry)
            candidates = menu.childSearchCandidates(of: menuEntry!.id)
        case .menu(.builtin(.apps))?:
            sources = apps.map(RowSource.app)
            candidates = apps.enumerated().map { SearchCandidate(kind: .app, label: $1.label, aliases: $1.aliases, depth: depth, order: $0) }
        case .menu(.builtin(.clipboard))?:
            let copies = clipboard.entries
            sources = copies.map(RowSource.copy) + [.clearHistory]
            candidates = (copies.map { clipTitle($0) } + ["Clear clipboard history"]).enumerated().map {
                SearchCandidate(kind: .other, label: $1, depth: depth, order: $0)
            }
        case .menu(.builtin(.systemInfo))?:
            sources = systemInfoItems.map(RowSource.item)
            candidates = systemInfoItems.enumerated().map {
                SearchCandidate(kind: .other, label: $1.title, subtitle: $1.subtitle ?? "", depth: depth, order: $0)
            }
        case .menu(.provider(let name))?:
            if let entry = queryEntry {
                let state = queryStates[entry.id]
                if query.isEmpty || currentFailure != nil {
                    break
                } else if let loaded = state?.loaded, !loaded.output.items.isEmpty || loaded.text == state?.requested {
                    sources = loaded.output.items.map(RowSource.item)
                    let words = query.split(whereSeparator: \.isWhitespace)
                    queryHighlights = loaded.output.items.map { item in
                        words.compactMap { item.title.range(of: String($0), options: [.caseInsensitive, .diacriticInsensitive]) }
                            .sorted { $0.lowerBound < $1.lowerBound }
                    }
                } else {
                    rows = loadingRow(name)
                }
            } else if let key = currentKey {
                switch providerStates[key] {
                case .loaded(let output, _)?:
                    sources = output.items.map(RowSource.item)
                    candidates = output.items.enumerated().map {
                        SearchCandidate(kind: .other, label: $1.title, subtitle: $1.subtitle ?? "", depth: depth, order: $0)
                    }
                case .failed?:
                    break
                default:
                    rows = loadingRow(key.name)
                }
            }
        case .action?, .builtinAction?:
            fatalError("The current menu \(menuEntry!.id) is an action")
        }

        var highlights: [[Range<String.Index>]] = sources.map { _ in [] }
        if let queryHighlights {
            highlights = queryHighlights
        } else if !query.isEmpty && !candidates.isEmpty {
            if currentLabel == nil {
                let hits = Search.rank(candidates, query: query, limit: candidates.count)
                let grouped = SettingsIndex.grouped(hits, settings: settings, offset: menu.entries.count + apps.count).prefix(Search.resultLimit)
                highlights = grouped.map(\.hit.labelRanges)
                sources = grouped.map { row in
                    guard !row.options.isEmpty, case .setting(let pane) = sources[row.hit.index] else { return sources[row.hit.index] }
                    return .settingGroup(pane, options: row.options)
                }
            } else {
                let hits = Search.rank(candidates, query: query)
                highlights = hits.map(\.labelRanges)
                sources = hits.map { sources[$0.index] }
            }
        } else if !query.isEmpty && queryEntry == nil {
            sources = []
        }
        if rows.isEmpty { rows = zip(sources, highlights).map { row(for: $0, highlights: $1) } }
        shown = rows.count == sources.count ? sources : []

        if rows.isEmpty {
            if let failure = currentFailure {
                emptyState = ("\(label) couldn't load", failure.description)
            } else if queryEntry != nil && query.isEmpty {
                emptyState = ("Type to search \(label)", "Results follow what you type")
            } else if !query.isEmpty {
                emptyState = (
                    currentLabel == nil ? "No apps or actions match \u{201C}\(query)\u{201D}" : "Nothing in \(label) matches \u{201C}\(query)\u{201D}",
                    queryEntry == nil && (menuEntry != nil || currentLabel == nil) ? "To find something by another word, add an alias in ~/.config/launcher/menu.json" : "Try other words"
                )
            } else if menuEntry != nil {
                emptyState = ("\(label) is empty", "There is nothing to list here yet")
            }
        }
        self.rows = rows
        selection = keepingSelection ? min(selection, max(rows.count - 1, 0)) : 0
        if panel.isVisible || !keepingSelection { present(rowsChanged: true) }
    }

    private func present(rowsChanged: Bool) {
        var screen = Screen()
        var chain: [String] = []
        var cursor = currentMenuId
        while let id = cursor, let entry = entryById[id] {
            chain.insert(entry.label, at: 0)
            cursor = entry.parentId
        }
        chain += openedMenus.map(\.title)
        if let currentLabel {
            screen.chip = (chain.joined(separator: " \u{203A} "), currentMenuId.flatMap { entryById[$0]?.tone } ?? "app")
            screen.placeholder = "Search \(currentLabel)"
        }
        screen.rows = rows
        screen.selection = selection
        screen.isAltHeld = isAltHeld
        screen.emptyState = emptyState
        screen.banner = banner
        if currentFailure != nil, let id = currentMenuId, case .menu(.provider(let entryName))? = entryById[id]?.kind {
            screen.retryLabel = "Retry"
            screen.providerFooter = providersDirectory.path.replacingOccurrences(of: home.path, with: "~") + "/" + (currentKey?.name ?? entryName)
        }
        if shown.indices.contains(selection), case .copy(let entry) = shown[selection] { screen.preview = preview(of: entry) }
        if shown.contains(where: { if case .item(let item) = $0 { item.detail != nil } else { false } }) {
            var blocks: [DetailBlock] = []
            if shown.indices.contains(selection), case .item(let item) = shown[selection] { blocks = item.detail ?? [] }
            screen.detail = (blocks, rows.indices.contains(selection) ? rows[selection].tone : "app")
        }
        let height = content.apply(screen, rowsChanged: rowsChanged)
        panel.setFrame(NSRect(x: panelLeft, y: panelTop - height, width: PanelContentView.width, height: height), display: true)
        panel.invalidateShadow()
    }

    private func clipTitle(_ entry: ClipboardEntry) -> String {
        guard entry.kind == .text, let text = entry.text else { return "Image" }
        let line = text.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.first { !$0.isEmpty }
        return line ?? "Blank text"
    }

    private func timeAgo(_ date: Date) -> String {
        Launcher.relativeTime.localizedString(for: date, relativeTo: Date())
    }

    private func preview(of entry: ClipboardEntry) -> Preview? {
        if let cached = previewCache, cached.id == entry.id { return cached.preview }
        var preview = Preview(text: nil, image: nil, lines: ["Copied from \(entry.sourceApp)", timeAgo(entry.date)])
        if entry.kind == .image {
            preview.lines.append("Loading the image")
            previewCache = (entry.id, preview)
            DispatchQueue.global().async { [clipboard] in
                var loaded = preview
                loaded.lines.removeLast()
                do {
                    let data = try clipboard!.imageData(for: entry)
                    var size = ByteCountFormatter.string(fromByteCount: Int64(data.count), countStyle: .file)
                    if let source = CGImageSourceCreateWithData(data as CFData, nil) {
                        if let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
                           let width = properties[kCGImagePropertyPixelWidth] as? Int, let height = properties[kCGImagePropertyPixelHeight] as? Int {
                            size = "\(width) \u{D7} \(height) px, PNG, \(size)"
                        }
                        let options = [
                            kCGImageSourceCreateThumbnailFromImageAlways: true,
                            kCGImageSourceCreateThumbnailWithTransform: true,
                            kCGImageSourceShouldCacheImmediately: true,
                            kCGImageSourceThumbnailMaxPixelSize: 1200,
                        ] as CFDictionary
                        if let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, options) {
                            loaded.image = NSImage(cgImage: thumbnail, size: NSSize(width: thumbnail.width / 2, height: thumbnail.height / 2))
                        }
                    }
                    loaded.lines.append(size)
                } catch {
                    loaded.lines.append("\(error)")
                }
                DispatchQueue.main.async {
                    self.previewCache = (entry.id, loaded)
                    if self.shown.indices.contains(self.selection), case .copy(let selected) = self.shown[self.selection], selected.id == entry.id, self.panel.isVisible {
                        self.present(rowsChanged: false)
                    }
                }
            }
            return preview
        }
        if let text = entry.text {
            preview.text = text
            let lines = text.split(separator: "\n", omittingEmptySubsequences: false).count
            var size = "\(text.count) character\(text.count == 1 ? "" : "s")"
            if lines > 1 { size += ", \(lines) lines" }
            preview.lines.append(size)
        }
        previewCache = (entry.id, preview)
        return preview
    }

    private func icon(named name: String?) -> RowIcon {
        guard let name else { return .blank }
        guard name.hasPrefix("app:") else { return .symbol(name) }
        let target = String(name.dropFirst(4))
        if let app = apps.first(where: { $0.label == target || $0.bundleIdentifier == target }) { return .app(app.url) }
        return .symbol("square.dashed")
    }

    private func icon(for setting: SettingEntry) -> RowIcon {
        switch setting.icon {
        case .file(let url): .app(url)
        case .type(let type): .type(type)
        }
    }

    private func row(for source: RowSource, highlights: [Range<String.Index>]) -> Row {
        switch source {
        case .entry(let entry):
            return entryRow(entry, highlights: highlights)
        case .app(let app):
            return Row(
                label: app.label, highlights: highlights, detail: app.detail, tone: "app", icon: .app(app.url), accessory: .none,
                footer: app.url.path, footerMonospaced: true,
                primary: RowCommand(label: "Open") { [weak self] in self?.openApp(app) },
                secondary: RowCommand(label: "Show in Finder") { [weak self] in
                    self?.hide()
                    NSWorkspace.shared.activateFileViewerSelecting([app.url])
                }
            )
        case .setting(let setting):
            var detail = ""
            if setting.isPane { detail = "System Settings" } else if openedMenus.isEmpty { detail = "System Settings, \(setting.pane)" }
            return Row(
                label: setting.label, highlights: highlights, detail: detail, tone: "app", icon: icon(for: setting), accessory: .none,
                footer: setting.url, footerMonospaced: true,
                primary: RowCommand(label: "Open") { [weak self] in self?.openSetting(setting) }
            )
        case .settingGroup(let pane, let options):
            return Row(
                label: pane.label, highlights: highlights, detail: "System Settings, \(options.count) options", tone: "app", icon: icon(for: pane),
                accessory: .chevron, footer: pane.url, footerMonospaced: true,
                primary: RowCommand(label: "Show options") { [weak self] in self?.open(options: options, of: pane) },
                secondary: RowCommand(label: "Open") { [weak self] in self?.openSetting(pane) }
            )
        case .item(let item):
            var secondary: RowCommand?
            if let alt = item.alt { secondary = RowCommand(label: alt.label) { [weak self] in self?.perform(alt, name: item.title) } }
            let primary: RowCommand
            let footer: String
            switch item.action {
            case .action(let action):
                primary = RowCommand(label: action.label) { [weak self] in self?.perform(action, name: item.title) }
                footer = firstLine(action.value)
            case .menu(let menu):
                primary = RowCommand(label: menu.label) { [weak self] in self?.open(item: menu, title: item.title) }
                footer = "\(menu.provider) \(menu.arguments.joined(separator: " "))"
            }
            return Row(
                label: item.title, highlights: highlights, detail: item.subtitle ?? "", tone: item.tone ?? "app", icon: icon(named: item.icon),
                accessory: .none, footer: footer, footerMonospaced: true, primary: primary, secondary: secondary
            )
        case .copy(let entry):
            var symbol = "doc.text"
            if entry.kind == .image {
                symbol = "photo"
            } else if let text = entry.text, text.hasPrefix("http://") || text.hasPrefix("https://"), !text.contains(where: \.isWhitespace) {
                symbol = "link"
            }
            return Row(
                label: clipTitle(entry), highlights: highlights, detail: "\(entry.sourceApp), \(timeAgo(entry.date))", tone: "app",
                icon: .symbol(symbol), accessory: .none, footer: "Copied from \(entry.sourceApp), \(timeAgo(entry.date))", footerMonospaced: false,
                primary: RowCommand(label: "Paste") { [weak self] in
                    self?.withContent(of: entry, failureLabel: "Paste") { self?.paste($0) }
                },
                secondary: RowCommand(label: "Copy") { [weak self] in
                    self?.hide()
                    self?.withContent(of: entry, failureLabel: "Copy") { self?.clipboard.write($0) }
                }
            )
        case .clearHistory:
            return Row(
                label: "Clear clipboard history", highlights: highlights, detail: "", tone: "app", icon: .symbol("trash"), accessory: .none,
                footer: "Deletes every copy kept by the launcher", footerMonospaced: false,
                primary: RowCommand(label: "Clear") { [weak self] in
                    self?.hide()
                    self?.clipboard.clear { error in
                        if let error { self?.fail("Clearing the clipboard history failed. \(error)", retry: nil) }
                    }
                }
            )
        }
    }

    private func entryRow(_ entry: MenuEntry, highlights: [Range<String.Index>]) -> Row {
        let icon = icon(named: entry.icon)
        switch entry.kind {
        case .menu(let source):
            var detail = entry.description
            var footer = "Opens the \(entry.label) menu"
            var monospaced = false
            switch source {
            case .children:
                let count = menu.children(of: entry.id).count
                if detail.isEmpty { detail = "\(count) entr\(count == 1 ? "y" : "ies")" }
            case .builtin(.apps):
                if detail.isEmpty { detail = "\(apps.count) app\(apps.count == 1 ? "" : "s")" }
            case .builtin(.systemInfo):
                break
            case .builtin(.clipboard):
                if detail.isEmpty { detail = "\(clipboard.entries.count) \(clipboard.entries.count == 1 ? "copy" : "copies")" }
            case .provider(let name):
                footer = providersDirectory.path.replacingOccurrences(of: home.path, with: "~") + "/" + name
                monospaced = true
            }
            return Row(
                label: entry.label, highlights: highlights, detail: detail, tone: entry.tone, icon: icon, accessory: .chevron,
                footer: footer, footerMonospaced: monospaced,
                primary: RowCommand(label: "Open menu") { [weak self] in self?.open(menu: entry.id) }
            )
        case .action(let run, let checked, let alt):
            let isOn = checked == nil ? nil : (toggleStates[entry.id] ?? false)
            let symbols = ["shift": "\u{21E7}", "alt": "\u{2325}", "option": "\u{2325}", "cmd": "\u{2318}", "command": "\u{2318}", "ctrl": "\u{2303}", "control": "\u{2303}"]
            let keycaps = entry.keys.map { symbols[$0.lowercased()] ?? ($0.count == 1 ? $0.uppercased() : $0.capitalized) }
            var accessory = Accessory.none
            if !keycaps.isEmpty { accessory = .keycaps(keycaps, isChecked: isOn == true) } else if isOn == true { accessory = .check }
            let primaryLabel = checked == nil ? "Run" : (isOn == true ? "Turn off" : "Turn on")
            let secondaryAction = alt ?? Action(kind: .copy, value: run, label: "Copy command")
            return Row(
                label: entry.label, highlights: highlights, detail: entry.parentId.flatMap { entryById[$0]?.label } ?? "", tone: entry.tone,
                icon: icon, accessory: accessory, footer: firstLine(run), footerMonospaced: true,
                primary: RowCommand(label: primaryLabel) { [weak self] in
                    self?.runShell(run, label: entry.label, keepsPanelOpen: checked != nil) {
                        guard let self else { return }
                        if self.toggleChecksRunning.contains(entry.id) {
                            self.toggleRechecks.insert(entry.id)
                        } else {
                            self.toggleCheckDates[entry.id] = nil
                            self.refreshToggleChecks()
                        }
                    }
                },
                secondary: RowCommand(label: secondaryAction.label) { [weak self] in self?.perform(secondaryAction, name: entry.label) }
            )
        case .builtinAction(.colorPicker):
            return Row(
                label: entry.label, highlights: highlights, detail: entry.parentId.flatMap { entryById[$0]?.label } ?? "", tone: entry.tone,
                icon: icon, accessory: .none, footer: "Copies the colour under the pointer as hex", footerMonospaced: false,
                primary: RowCommand(label: "Pick") { [weak self] in self?.pickColor(label: entry.label) }
            )
        }
    }

    private func pickColor(label: String) {
        hide()
        let sampler = NSColorSampler()
        colorSampler = sampler
        sampler.show { [weak self] color in
            DispatchQueue.main.async {
                guard let self else { return }
                self.colorSampler = nil
                guard let color else { return }
                guard let srgb = color.usingColorSpace(.sRGB) else {
                    self.fail("\(label) failed. The colour couldn't be converted to sRGB.", retry: { [weak self] in self?.pickColor(label: label) })
                    return
                }
                self.clipboard.write(.text(hexColor(red: srgb.redComponent, green: srgb.greenComponent, blue: srgb.blueComponent)))
            }
        }
    }

    private func firstLine(_ text: String) -> String {
        text.split(separator: "\n", omittingEmptySubsequences: false).first.map(String.init) ?? text
    }

    private func openApp(_ app: AppEntry) {
        hide()
        NSWorkspace.shared.openApplication(at: app.url, configuration: NSWorkspace.OpenConfiguration()) { [weak self] _, error in
            guard let error else { return }
            DispatchQueue.main.async {
                self?.fail("\(app.label) failed. \(error.localizedDescription)", retry: { self?.openApp(app) })
            }
        }
    }

    private func openSetting(_ setting: SettingEntry) {
        hide()
        guard let target = URL(string: setting.url), NSWorkspace.shared.open(target) else {
            fail("\(setting.label) failed. Can't open \(setting.url)", retry: { [weak self] in self?.openSetting(setting) })
            return
        }
    }

    private func perform(_ action: Action, name: String) {
        switch action.kind {
        case .run:
            runShell(action.value, label: name, keepsPanelOpen: false)
        case .open:
            hide()
            let target = action.value.contains("://") ? URL(string: action.value) : URL(fileURLWithPath: (action.value as NSString).expandingTildeInPath)
            guard let target, NSWorkspace.shared.open(target) else {
                fail("\(name) failed. Can't open \(action.value)", retry: { [weak self] in self?.perform(action, name: name) })
                return
            }
        case .copy:
            hide()
            clipboard.write(.text(action.value))
        case .paste:
            paste(.text(action.value))
        }
    }

    private func runShell(_ command: String, label: String, keepsPanelOpen: Bool, completion: (() -> Void)? = nil) {
        if !keepsPanelOpen { hide() }
        let retry: () -> Void = { [weak self] in self?.runShell(command, label: label, keepsPanelOpen: keepsPanelOpen, completion: completion) }
        DispatchQueue.global().async { [weak self] in
            let result: ShellResult
            do { result = try ShellCommand.run(command) } catch {
                DispatchQueue.main.async { self?.fail("\(label) failed. \(error.localizedDescription)", retry: retry) }
                return
            }
            DispatchQueue.main.async {
                var lines = ["\(label): exit \(result.status)"]
                for (name, text) in [("stdout", result.standardOutput), ("stderr", result.standardError)] {
                    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmed.isEmpty { lines.append("\(name): \(trimmed)") }
                }
                log(lines.joined(separator: "\n"))
                if !result.succeeded { self?.fail(result.failureMessage(label: label), retry: retry) }
                completion?()
            }
        }
    }

    private func withContent(of entry: ClipboardEntry, failureLabel: String, then: @escaping (ClipboardContent) -> Void) {
        if entry.kind == .text {
            then(.text(entry.text ?? ""))
            return
        }
        DispatchQueue.global().async { [clipboard] in
            let result = Result { try clipboard!.imageData(for: entry) }
            DispatchQueue.main.async {
                switch result {
                case .success(let data): then(.image(data))
                case .failure(let error): self.fail("\(failureLabel) failed. \(error)", retry: nil)
                }
            }
        }
    }

    private func paste(_ content: ClipboardContent) {
        clipboard.write(content)
        hide()
        guard AXIsProcessTrusted() else {
            if !askedForAccessibility {
                askedForAccessibility = true
                AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue(): true] as CFDictionary)
            }
            banner = Banner(message: "Copied. Pasting needs Accessibility permission.", action: RowCommand(label: "Open settings") { [weak self] in
                self?.hide()
                let settings = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!
                if !NSWorkspace.shared.open(settings) { self?.fail("Opening the Accessibility settings failed. Can't open \(settings.absoluteString)", retry: nil) }
            })
            showAgain()
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            let source = CGEventSource(stateID: .hidSystemState)
            for isDown in [true, false] {
                let event = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: isDown)
                event?.flags = .maskCommand
                event?.post(tap: .cghidEventTap)
            }
        }
    }

    private static func runProvider(executable: URL, arguments: [String]) -> ProviderState {
        let name = executable.lastPathComponent
        do {
            let output = try Provider.run(executable: executable, arguments: arguments, environment: ProcessInfo.processInfo.environment)
            for (index, item) in output.items.enumerated() {
                if let tone = item.tone, !MenuFile.accentTones.contains(tone) {
                    throw ProviderFailure.unreadableOutput(name: name, reason: "items[\(index)]: tone must be one of \(MenuFile.accentTones.joined(separator: ", ")), got \"\(tone)\"")
                }
                if let icon = item.icon, !icon.hasPrefix("app:"), NSImage(systemSymbolName: icon, accessibilityDescription: nil) == nil {
                    throw ProviderFailure.unreadableOutput(name: name, reason: "items[\(index)]: icon \"\(icon)\" is not an SF Symbol")
                }
            }
            return .loaded(output, Date())
        } catch {
            return .failed(error as? ProviderFailure ?? .couldNotStart(name: name, reason: "\(error)"))
        }
    }

    private func startProvider(_ key: ProviderKey) {
        providerStates[key] = .loading
        banner = banner?.isPersistent == true ? banner : nil
        reloadRows(keepingSelection: false)
        let executable = providersDirectory.appendingPathComponent(key.name)
        DispatchQueue.global().async {
            let state = Launcher.runProvider(executable: executable, arguments: key.arguments)
            DispatchQueue.main.async {
                self.providerStates[key] = state
                if case .failed(let failure) = state { log("Provider \(failure)") }
                self.reloadRows(keepingSelection: true)
            }
        }
    }

    private func startQuery(entry: MenuEntry, name: String, text: String) {
        if queryStates[entry.id]?.failed != nil {
            queryStates[entry.id]?.failed = nil
            reloadRows(keepingSelection: true)
        }
        let executable = providersDirectory.appendingPathComponent(name)
        DispatchQueue.global().async {
            let state = Launcher.runProvider(executable: executable, arguments: [text])
            DispatchQueue.main.async {
                guard self.queryStates[entry.id]?.requested == text else { return }
                switch state {
                case .loaded(let output, _):
                    self.queryStates[entry.id]?.loaded = (text, output)
                case .failed(let failure):
                    self.queryStates[entry.id]?.failed = (text, failure)
                    log("Provider \(failure)")
                case .loading:
                    fatalError("A finished provider run is loading")
                }
                if self.queryEntry?.id == entry.id { self.reloadRows(keepingSelection: false) }
            }
        }
    }

    private func refreshToggleChecks() {
        for source in shown {
            guard case .entry(let entry) = source, case .action(_, let command?, _) = entry.kind else { continue }
            if toggleChecksRunning.contains(entry.id) { continue }
            if let date = toggleCheckDates[entry.id], Date().timeIntervalSince(date) < 1 { continue }
            toggleChecksRunning.insert(entry.id)
            DispatchQueue.global().async {
                var isOn = false
                do { isOn = try ShellCommand.isChecked(command) } catch { log("Check of \(entry.label) failed: \(error)") }
                DispatchQueue.main.async {
                    self.toggleChecksRunning.remove(entry.id)
                    self.toggleCheckDates[entry.id] = Date()
                    if self.toggleStates[entry.id] != isOn {
                        self.toggleStates[entry.id] = isOn
                        self.reloadRows(keepingSelection: true)
                    }
                    if self.toggleRechecks.remove(entry.id) != nil {
                        self.toggleCheckDates[entry.id] = nil
                        self.refreshToggleChecks()
                    }
                }
            }
        }
    }

    private func reloadMenu() {
        let link = menuLink
        let home = home
        loadQueue.async { [weak self] in
            let result = Result { try Launcher.loadMenu(at: link, home: home) }
            DispatchQueue.main.async {
                guard let self else { return }
                switch result {
                case .success(let (loaded, scanned)):
                    self.menu = loaded
                    self.apps = scanned
                    self.menuErrorBanner = nil
                    if self.banner?.isPersistent == true { self.banner = nil }
                    self.indexMenu()
                    if let id = self.currentMenuId {
                        var isMenu = false
                        if case .menu? = self.entryById[id]?.kind { isMenu = true }
                        if !isMenu {
                            self.currentMenuId = nil
                            self.openedMenus = []
                            self.content.field.stringValue = ""
                        }
                    }
                    log("Loaded menu.json: \(loaded.entries.count) entries, \(scanned.count) apps")
                    self.reloadRows(keepingSelection: true)
                case .failure(let error):
                    let failed = Banner(message: "\(error)", action: RowCommand(label: "Retry") { [weak self] in self?.reloadMenu() }, isPersistent: true)
                    self.menuErrorBanner = failed
                    self.banner = failed
                    log("menu.json not reloaded: \(error)")
                    if self.panel.isVisible { self.present(rowsChanged: false) }
                }
            }
        }
    }

    private func rescanApps() {
        let sources = AppIndex.standardSources(home: home)
        loadQueue.async { [weak self] in
            guard let self else { return }
            let (hidden, aliases) = DispatchQueue.main.sync { (self.menu.hiddenApps, self.menu.appAliases) }
            let result = Result { try AppIndex.scan(sources: sources, hiddenApps: hidden, aliases: aliases) }
            DispatchQueue.main.async {
                switch result {
                case .success(let scanned):
                    self.apps = scanned
                    self.topLevelCandidates = self.menu.topLevelSearchCandidates(apps: scanned, settings: self.settings)
                    log("Scanned the app folders: \(scanned.count) apps")
                    self.reloadRows(keepingSelection: true)
                case .failure(let error):
                    log("Scanning the app folders failed: \(error)")
                }
            }
        }
    }
}
