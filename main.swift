import Cocoa
import ApplicationServices
import ScreenCaptureKit
import ServiceManagement

// Private but long-stable APIs (AltTab relies on both).
// Maps an AX window to its CGWindowID.
@_silgen_name("_AXUIElementGetWindow")
func _AXUIElementGetWindow(_ el: AXUIElement, _ id: UnsafeMutablePointer<CGWindowID>) -> AXError
// Builds an AX element from a raw id: the only way to reach windows on other Spaces (kAXWindows lists the current Space only).
@_silgen_name("_AXUIElementCreateWithRemoteToken")
func _AXUIElementCreateWithRemoteToken(_ data: CFData) -> Unmanaged<AXUIElement>?

struct Win { let id: CGWindowID; let pid: pid_t; let ax: AXUIElement; let title: String; let icon: NSImage? }

func step(_ i: Int, _ d: Int, _ n: Int) -> Int { ((i + d) % n + n) % n }

func windowID(_ el: AXUIElement) -> CGWindowID? {
    var id: CGWindowID = 0
    return _AXUIElementGetWindow(el, &id) == .success ? id : nil
}

func axString(_ el: AXUIElement, _ attr: String) -> String? {
    var ref: CFTypeRef?
    AXUIElementCopyAttributeValue(el, attr as CFString, &ref)
    return ref as? String
}

var axCache: [CGWindowID: AXUIElement] = [:]
var notWindows: Set<CGWindowID> = [] // CG windows with no AX window behind them (helpers, overlays): never brute-force them again

func resolveAX(pid: pid_t, missing: Set<CGWindowID>) {
    var missing = missing
    var ref: CFTypeRef?
    AXUIElementCopyAttributeValue(AXUIElementCreateApplication(pid), kAXWindowsAttribute as CFString, &ref)
    for w in (ref as? [AXUIElement]) ?? [] {
        if let id = windowID(w), missing.remove(id) != nil { axCache[id] = w }
    }
    // Remote token layout: pid(4) + 0(4) + "coco"(4) + element id(8).
    var token = Data(count: 20)
    token.replaceSubrange(0..<4, with: withUnsafeBytes(of: pid) { Data($0) })
    token.replaceSubrange(8..<12, with: withUnsafeBytes(of: Int32(0x636f636f)) { Data($0) })
    for eid in UInt64(0)..<1000 {
        if missing.isEmpty { break }
        token.replaceSubrange(12..<20, with: withUnsafeBytes(of: eid) { Data($0) })
        guard let el = _AXUIElementCreateWithRemoteToken(token as CFData)?.takeRetainedValue(),
              let id = windowID(el), missing.remove(id) != nil else { continue }
        axCache[id] = el
    }
    notWindows.formUnion(missing)
}

var mru: [CGWindowID] = [] // most recently focused first; windows never seen focused fall back to CG front-to-back order
var observers: [pid_t: AXObserver] = [:]

func touch(_ id: CGWindowID) {
    mru.removeAll { $0 == id }
    mru.insert(id, at: 0)
}

func focusedWindow(_ pid: pid_t) -> CGWindowID? {
    var ref: CFTypeRef?
    guard AXUIElementCopyAttributeValue(AXUIElementCreateApplication(pid), kAXFocusedWindowAttribute as CFString, &ref) == .success,
          let ref, CFGetTypeID(ref) == AXUIElementGetTypeID() else { return nil }
    return windowID(ref as! AXUIElement)
}

// Catches window changes inside an app (⌘`, clicks), which app activation alone misses.
func observe(_ app: NSRunningApplication) {
    let pid = app.processIdentifier
    guard app.activationPolicy == .regular, observers[pid] == nil else { return }
    var obs: AXObserver?
    guard AXObserverCreate(pid, { _, el, _, _ in if let id = windowID(el) { touch(id) } }, &obs) == .success, let obs else { return }
    AXObserverAddNotification(obs, AXUIElementCreateApplication(pid), kAXFocusedWindowChangedNotification as CFString, nil)
    CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(obs), .commonModes)
    observers[pid] = obs
}

func trackFocus() {
    NSWorkspace.shared.runningApplications.forEach(observe)
    let nc = NSWorkspace.shared.notificationCenter
    nc.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { n in
        guard let app = n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
        observe(app)
        if let id = focusedWindow(app.processIdentifier) { touch(id) }
    }
    nc.addObserver(forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main) { n in
        guard let app = n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
        observers.removeValue(forKey: app.processIdentifier)
    }
}

func mruSorted(_ wins: [Win]) -> [Win] {
    let rank = Dictionary(mru.enumerated().map { ($1, $0) }, uniquingKeysWith: min)
    return wins.enumerated().sorted { (rank[$0.element.id] ?? Int.max, $0.offset) < (rank[$1.element.id] ?? Int.max, $1.offset) }.map(\.element)
}

func listWindows() -> [Win] {
    let infos = CGWindowListCopyWindowInfo([.optionAll, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
    var cand: [(CGWindowID, NSRunningApplication)] = []
    for info in infos where (info[kCGWindowLayer as String] as? Int) == 0 {
        guard let pid = info[kCGWindowOwnerPID as String] as? pid_t,
              let wid = info[kCGWindowNumber as String] as? CGWindowID, !notWindows.contains(wid),
              let app = NSRunningApplication(processIdentifier: pid), app.activationPolicy == .regular else { continue }
        cand.append((wid, app))
    }
    let missing = Dictionary(grouping: cand.filter { axCache[$0.0] == nil }, by: { $0.1.processIdentifier })
    for (pid, c) in missing { resolveAX(pid: pid, missing: Set(c.map { $0.0 })) }
    return mruSorted(cand.compactMap { wid, app in
        guard let ax = axCache[wid],
              [kAXStandardWindowSubrole, kAXDialogSubrole].contains(axString(ax, kAXSubroleAttribute) ?? "") else { return nil }
        let title = axString(ax, kAXTitleAttribute).flatMap { $0.isEmpty ? nil : $0 } ?? app.localizedName ?? "?"
        return Win(id: wid, pid: app.processIdentifier, ax: ax, title: title, icon: app.icon)
    })
}

// activate() without .activateAllWindows brings only the main window forward; kAXFrontmostAttribute raises every window, like ⌘⇥.
func focus(_ w: Win) {
    touch(w.id)
    let app = NSRunningApplication(processIdentifier: w.pid)
    app?.unhide()
    AXUIElementSetAttributeValue(w.ax, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
    AXUIElementSetAttributeValue(w.ax, kAXMainAttribute as CFString, kCFBooleanTrue)
    AXUIElementPerformAction(w.ax, kAXRaiseAction as CFString)
    // Cooperative activation may refuse a background app; then fall back to AX, which focuses but raises all windows.
    if app?.activate() != true {
        AXUIElementSetAttributeValue(AXUIElementCreateApplication(w.pid), kAXFrontmostAttribute as CFString, kCFBooleanTrue)
    }
}

// Whole tile is one click target; acceptsFirstMouse because the switcher panel never becomes key.
final class Tile: NSStackView {
    var onClick: () -> Void = {}
    var onHover: () -> Void = {}
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        // activeAlways: the panel is never key, so the default (activeInKeyWindow) would never fire.
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect], owner: self))
    }
    override func mouseEntered(with event: NSEvent) { onHover() }
    override func mouseMoved(with event: NSEvent) { onHover() }
    override func hitTest(_ point: NSPoint) -> NSView? { frame.contains(point) ? self : nil }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) { onClick() }
}

final class Switcher {
    var wins: [Win] = []
    var sel = 0
    var tiles: [Tile] = []
    var previews: [CGWindowID: NSImageView] = [:]
    var thumbs: [CGWindowID: NSImage] = [:] // last capture, shown instantly next time while a fresh one loads
    let stack = NSStackView()
    let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    var active: Bool { panel.isVisible }
    var openedAt: NSPoint? // pointer position at open; hover is ignored until it moves, so a cursor resting there doesn't steal the selection

    init() {
        panel.level = .popUpMenu
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        let bg = NSVisualEffectView()
        bg.material = .hudWindow
        bg.state = .active
        bg.wantsLayer = true
        bg.layer?.cornerRadius = 14
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 8
        stack.edgeInsets = NSEdgeInsets(top: 12, left: 12, bottom: 12, right: 12)
        stack.translatesAutoresizingMaskIntoConstraints = false
        bg.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: bg.leadingAnchor), stack.trailingAnchor.constraint(equalTo: bg.trailingAnchor),
            stack.topAnchor.constraint(equalTo: bg.topAnchor), stack.bottomAnchor.constraint(equalTo: bg.bottomAnchor),
        ])
        panel.contentView = bg
    }

    func show(_ d: Int) {
        wins = listWindows()
        guard !wins.isEmpty else { return }
        let ids = Set(wins.map(\.id))
        thumbs = thumbs.filter { ids.contains($0.key) }
        mru.removeAll { !ids.contains($0) }
        build()
        select(step(0, d, wins.count))
        openedAt = NSEvent.mouseLocation
        panel.center()
        panel.orderFrontRegardless()
        if UserDefaults.standard.bool(forKey: "thumbnails") { loadThumbs() }
    }

    func move(_ d: Int) { select(step(sel, d, wins.count)) }
    func cancel() { panel.orderOut(nil) }
    func commit() {
        panel.orderOut(nil)
        if wins.indices.contains(sel) { focus(wins[sel]) }
    }

    func select(_ i: Int) {
        sel = i
        for (j, t) in tiles.enumerated() {
            t.layer?.backgroundColor = j == i ? NSColor.selectedContentBackgroundColor.cgColor : nil
        }
    }

    func build() {
        stack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        previews = [:]
        tiles = wins.map(tile)
        for (i, t) in tiles.enumerated() {
            t.onClick = { [unowned self] in self.select(i); self.commit() }
            t.onHover = { [unowned self] in
                if let p = self.openedAt, p == NSEvent.mouseLocation { return }
                self.openedAt = nil
                if self.sel != i { self.select(i) }
            }
        }
        for start in stride(from: 0, to: tiles.count, by: 5) {
            let row = NSStackView(views: Array(tiles[start..<min(start + 5, tiles.count)]))
            row.alignment = .top
            row.spacing = 8
            stack.addArrangedSubview(row)
        }
        panel.setContentSize(stack.fittingSize)
    }

    func tile(_ w: Win) -> Tile {
        let preview = NSImageView(image: thumbs[w.id] ?? w.icon ?? NSImage())
        preview.imageScaling = .scaleProportionallyUpOrDown
        preview.widthAnchor.constraint(equalToConstant: 200).isActive = true
        preview.heightAnchor.constraint(equalToConstant: 125).isActive = true
        previews[w.id] = preview
        let icon = NSImageView(image: w.icon ?? NSImage())
        icon.widthAnchor.constraint(equalToConstant: 16).isActive = true
        icon.heightAnchor.constraint(equalToConstant: 16).isActive = true
        let label = NSTextField(labelWithString: w.title)
        label.font = .systemFont(ofSize: 12)
        label.lineBreakMode = .byTruncatingTail
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let caption = NSStackView(views: [icon, label])
        caption.spacing = 4
        let t = Tile(views: [preview, caption])
        t.orientation = .vertical
        t.alignment = .leading
        t.edgeInsets = NSEdgeInsets(top: 8, left: 8, bottom: 8, right: 8)
        t.widthAnchor.constraint(equalToConstant: 216).isActive = true
        t.wantsLayer = true
        t.layer?.cornerRadius = 8
        t.setAccessibilityLabel(w.title)
        return t
    }

    // First use triggers the Screen Recording prompt; without it captures fail and tiles keep the app icon.
    func loadThumbs() {
        let ids = wins.map(\.id)
        Task { @MainActor in
            guard let content = try? await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: false) else { return }
            let byID = Dictionary(content.windows.map { ($0.windowID, $0) }, uniquingKeysWith: { a, _ in a })
            for id in ids {
                guard let w = byID[id] else { continue }
                Task { @MainActor in
                    let cfg = SCStreamConfiguration()
                    cfg.width = 400
                    cfg.height = max(1, Int(400 * w.frame.height / max(w.frame.width, 1)))
                    cfg.showsCursor = false
                    guard let img = try? await SCScreenshotManager.captureImage(contentFilter: SCContentFilter(desktopIndependentWindow: w), configuration: cfg) else { return }
                    let ns = NSImage(cgImage: img, size: NSSize(width: img.width, height: img.height))
                    self.thumbs[id] = ns
                    self.previews[id]?.image = ns
                }
            }
        }
    }
}

// MARK: - Updates (GitHub Releases)

let currentVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.0.0"

func semver(_ s: String) -> [Int] { s.trimmingCharacters(in: CharacterSet(charactersIn: "v")).split(separator: ".").map { Int($0) ?? 0 } }
func isNewer(_ a: String, than b: String) -> Bool { semver(b).lexicographicallyPrecedes(semver(a)) }

struct UpdateError: LocalizedError { let errorDescription: String? }

func run(_ path: String, _ args: [String]) throws {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: path)
    p.arguments = args
    try p.run()
    p.waitUntilExit()
    guard p.terminationStatus == 0 else { throw UpdateError(errorDescription: "\(path) exited with \(p.terminationStatus)") }
}

struct GHRelease: Decodable {
    struct Asset: Decodable { let name: String; let browser_download_url: URL }
    let tag_name: String
    let body: String?
    let html_url: URL
    let assets: [Asset]
}

final class Updater: NSObject {
    func start() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { self.check(userInitiated: false) }
        Timer.scheduledTimer(withTimeInterval: 24 * 3600, repeats: true) { _ in self.check(userInitiated: false) }
    }

    @objc func checkNow() { check(userInitiated: true) }

    func check(userInitiated: Bool) {
        // Local builds are 0.0.0: never replace a dev build with a release.
        guard currentVersion != "0.0.0" else {
            if userInitiated { info("Development build", "Updates are disabled for local builds.") }
            return
        }
        Task { @MainActor in
            do {
                var req = URLRequest(url: URL(string: "https://api.github.com/repos/antoniovizuete/tabalt/releases/latest")!)
                req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
                let (data, _) = try await URLSession.shared.data(for: req)
                let rel = try JSONDecoder().decode(GHRelease.self, from: data)
                if isNewer(rel.tag_name, than: currentVersion) { await prompt(rel) }
                else if userInitiated { info("You're up to date", "Tabalt \(currentVersion) is the latest version.") }
            } catch {
                if userInitiated { info("Couldn't check for updates", error.localizedDescription) }
            }
        }
    }

    @MainActor func prompt(_ rel: GHRelease) async {
        NSApp.activate()
        let a = NSAlert()
        a.messageText = "Tabalt \(rel.tag_name) is available"
        a.informativeText = "You have \(currentVersion).\n\n" + String((rel.body ?? "").replacingOccurrences(of: "### ", with: "").prefix(1500))
        a.addButton(withTitle: "Install and Relaunch")
        a.addButton(withTitle: "Later")
        a.addButton(withTitle: "View on GitHub")
        switch a.runModal() {
        case .alertFirstButtonReturn: await install(rel)
        case .alertThirdButtonReturn: NSWorkspace.shared.open(rel.html_url)
        default: break
        }
    }

    @MainActor func install(_ rel: GHRelease) async {
        let dest = Bundle.main.bundleURL
        guard let asset = rel.assets.first(where: { $0.name.hasSuffix(".zip") }),
              FileManager.default.isWritableFile(atPath: dest.deletingLastPathComponent().path) else {
            NSWorkspace.shared.open(rel.html_url) // can't self-update here (no zip, or read-only location): let the user do it
            return
        }
        do {
            let (zip, _) = try await URLSession.shared.download(from: asset.browser_download_url)
            let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try run("/usr/bin/ditto", ["-x", "-k", zip.path, dir.path])
            let new = dir.appendingPathComponent("Tabalt.app")
            // Trust boundary: only swap in a bundle that really is Tabalt at the advertised version.
            let b = Bundle(url: new)
            guard b?.bundleIdentifier == Bundle.main.bundleIdentifier,
                  let v = b?.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
                  semver(v) == semver(rel.tag_name) else {
                throw UpdateError(errorDescription: "The downloaded file isn't Tabalt \(rel.tag_name).")
            }
            // Swap once we've quit; keep the old app until the new one is in place so a failed move loses nothing.
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/bin/sh")
            p.arguments = ["-c", """
                while kill -0 "$1" 2>/dev/null; do sleep 0.2; done
                mv "$2" "$2.old" && if mv "$3" "$2"; then rm -rf "$2.old"; else mv "$2.old" "$2"; fi
                open "$2"
                """, "sh", "\(getpid())", dest.path, new.path]
            try p.run()
            NSApp.terminate(nil)
        } catch {
            info("Update failed", error.localizedDescription)
        }
    }

    func info(_ title: String, _ text: String) {
        NSApp.activate()
        let a = NSAlert()
        a.messageText = title
        a.informativeText = text
        a.runModal()
    }
}

let updater = Updater()

final class Menu: NSObject, NSMenuDelegate {
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    let thumbs = NSMenuItem(title: "Show thumbnails", action: #selector(toggleThumbs), keyEquivalent: "")
    let login = NSMenuItem(title: "Open at login", action: #selector(toggleLogin), keyEquivalent: "")

    override init() {
        super.init()
        item.button?.title = "⌥⇥"
        thumbs.target = self
        login.target = self
        let m = NSMenu()
        m.delegate = self
        m.addItem(thumbs)
        m.addItem(login)
        m.addItem(.separator())
        let version = NSMenuItem(title: "Tabalt \(currentVersion)", action: nil, keyEquivalent: "")
        version.isEnabled = false
        m.addItem(version)
        let check = NSMenuItem(title: "Check for Updates…", action: #selector(Updater.checkNow), keyEquivalent: "")
        check.target = updater
        m.addItem(check)
        m.addItem(.separator())
        m.addItem(withTitle: "Quit Tabalt", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        item.menu = m
    }

    func menuWillOpen(_ m: NSMenu) {
        thumbs.state = UserDefaults.standard.bool(forKey: "thumbnails") ? .on : .off
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
    }

    @objc func toggleThumbs() { UserDefaults.standard.set(thumbs.state != .on, forKey: "thumbnails") }

    @objc func toggleLogin() {
        do { try login.state == .on ? SMAppService.mainApp.unregister() : SMAppService.mainApp.register() }
        catch { NSAlert(error: error).runModal() }
    }
}

let switcher = Switcher()
var tap: CFMachPort?

let callback: CGEventTapCallBack = { _, type, event, _ in
    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
        if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
        return Unmanaged.passUnretained(event)
    }
    let flags = event.flags
    if type == .flagsChanged {
        if switcher.active && !flags.contains(.maskAlternate) { switcher.commit() } // Option released
        // Shift pressed (keycodes 56/60, flag set = down) steps back without needing Tab.
        else if switcher.active && flags.contains(.maskShift) && [56, 60].contains(event.getIntegerValueField(.keyboardEventKeycode)) { switcher.move(-1) }
        return Unmanaged.passUnretained(event)
    }
    let key = event.getIntegerValueField(.keyboardEventKeycode)
    let optOnly = flags.contains(.maskAlternate) && !flags.contains(.maskCommand) && !flags.contains(.maskControl)
    if key == 48 && optOnly { // Tab
        let d = flags.contains(.maskShift) ? -1 : 1
        switcher.active ? switcher.move(d) : switcher.show(d)
        return nil
    }
    if switcher.active && key == 53 { switcher.cancel(); return nil } // Esc
    return Unmanaged.passUnretained(event)
}

assert(step(0, 1, 3) == 1 && step(0, -1, 3) == 2 && step(2, 1, 3) == 0 && step(0, 1, 1) == 0)
assert(isNewer("v0.10.0", than: "0.9.9") && isNewer("v1.0.0", than: "0.3.1") && !isNewer("v0.3.1", than: "0.3.1") && !isNewer("v0.3.0", than: "0.3.1"))

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
UserDefaults.standard.register(defaults: ["thumbnails": true])

// Each build/update has a new ad-hoc signature, so old grants silently stop matching; drop them so macOS asks again cleanly.
if !AXIsProcessTrusted(), let id = Bundle.main.bundleIdentifier {
    for service in ["Accessibility", "ScreenCapture"] { try? run("/usr/bin/tccutil", ["reset", service, id]) }
}
let trusted = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)
tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                        eventsOfInterest: CGEventMask(1 << CGEventType.keyDown.rawValue | 1 << CGEventType.flagsChanged.rawValue),
                        callback: callback, userInfo: nil)
guard trusted, let tap else {
    let alert = NSAlert()
    alert.messageText = "Tabalt needs Accessibility permission"
    alert.informativeText = "Grant it in System Settings › Privacy & Security › Accessibility, then reopen Tabalt."
    alert.runModal()
    exit(1)
}
CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, tap, 0), .commonModes)
CGEvent.tapEnable(tap: tap, enable: true)

mru = listWindows().map(\.id) // also warms the AX cache so the first ⌥⇥ doesn't pay for the other-Spaces scan
trackFocus()
let menu = Menu()
updater.start()
app.run()
