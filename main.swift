import Cocoa
import ApplicationServices
import ScreenCaptureKit
import ServiceManagement
import SwiftUI

// Private but long-stable APIs (AltTab relies on both).
// Maps an AX window to its CGWindowID.
@_silgen_name("_AXUIElementGetWindow")
func _AXUIElementGetWindow(_ el: AXUIElement, _ id: UnsafeMutablePointer<CGWindowID>) -> AXError
// Builds an AX element from a raw id: the only way to reach windows on other Spaces (kAXWindows lists the current Space only).
@_silgen_name("_AXUIElementCreateWithRemoteToken")
func _AXUIElementCreateWithRemoteToken(_ data: CFData) -> Unmanaged<AXUIElement>?

// Space numbers for the status badge.
@_silgen_name("CGSMainConnectionID") func CGSMainConnectionID() -> Int32
@_silgen_name("CGSCopyManagedDisplaySpaces") func CGSCopyManagedDisplaySpaces(_ cid: Int32) -> Unmanaged<CFArray>
@_silgen_name("CGSCopySpacesForWindows") func CGSCopySpacesForWindows(_ cid: Int32, _ mask: Int32, _ wids: CFArray) -> Unmanaged<CFArray>

struct Win {
    let id: CGWindowID; let pid: pid_t; let ax: AXUIElement; let title: String; let icon: NSImage?
    var minimized = false, hidden = false
    var space: Int? = nil // 1-based Space number, only when the window is on a Space not currently shown
}

// Returns a lookup from window id to the number of its Space, nil when that Space is on screen.
func otherSpaceLookup() -> (CGWindowID) -> Int? {
    let cid = CGSMainConnectionID()
    var number: [Int: Int] = [:], current: Set<Int> = []
    for d in CGSCopyManagedDisplaySpaces(cid).takeRetainedValue() as? [[String: Any]] ?? [] {
        if let c = (d["Current Space"] as? [String: Any])?["ManagedSpaceID"] as? Int { current.insert(c) }
        for s in d["Spaces"] as? [[String: Any]] ?? [] { if let id = s["ManagedSpaceID"] as? Int { number[id] = number.count + 1 } }
    }
    return { wid in
        guard let s = (CGSCopySpacesForWindows(cid, 7, [wid] as CFArray).takeRetainedValue() as? [Int])?.first, !current.contains(s) else { return nil }
        return number[s]
    }
}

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
    let spaceOf = otherSpaceLookup()
    return mruSorted(cand.compactMap { wid, app in
        guard let ax = axCache[wid],
              [kAXStandardWindowSubrole, kAXDialogSubrole].contains(axString(ax, kAXSubroleAttribute) ?? "") else { return nil }
        let title = axString(ax, kAXTitleAttribute).flatMap { $0.isEmpty ? nil : $0 } ?? app.localizedName ?? "?"
        var ref: CFTypeRef?
        AXUIElementCopyAttributeValue(ax, kAXMinimizedAttribute as CFString, &ref)
        let minimized = ref as? Bool ?? false
        return Win(id: wid, pid: app.processIdentifier, ax: ax, title: title, icon: app.icon,
                   minimized: minimized, hidden: app.isHidden, space: minimized || app.isHidden ? nil : spaceOf(wid))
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
    var controls: NSView? // close/minimize/full-screen dots, shown on hover
    var actions: [(NSView, () -> Void)] = []
    override func mouseEntered(with event: NSEvent) { controls?.isHidden = false; onHover() }
    override func mouseExited(with event: NSEvent) { controls?.isHidden = true }
    override func mouseMoved(with event: NSEvent) { onHover() }
    override func hitTest(_ point: NSPoint) -> NSView? { frame.contains(point) ? self : nil }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        if controls?.isHidden == false, let hit = actions.first(where: { $0.0.convert($0.0.bounds, to: self).insetBy(dx: -2, dy: -2).contains(p) }) { return hit.1() }
        onClick()
    }
}

enum Style: Int { case thumbnails, icons, titles }
let defaults = UserDefaults.standard

func imageView(_ img: NSImage?, _ w: CGFloat, _ h: CGFloat) -> NSImageView {
    let v = NSImageView(image: img ?? NSImage())
    v.imageScaling = .scaleProportionallyUpOrDown
    v.widthAnchor.constraint(equalToConstant: w).isActive = true
    v.heightAnchor.constraint(equalToConstant: h).isActive = true
    return v
}

final class Switcher {
    var wins: [Win] = []
    var sel = 0
    var tiles: [Tile] = []
    var previews: [CGWindowID: NSImageView] = [:]
    var thumbs: [CGWindowID: NSImage] = [:] // last capture, shown instantly next time while a fresh one loads
    var scWindows: [CGWindowID: SCWindow] = [:]
    let stack = NSStackView()
    let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    // Full-size capture of the selected window, drawn over its real position, behind the switcher.
    let peek = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    let peekImage = NSImageView()
    var active: Bool { panel.isVisible }
    var openedAt: NSPoint? // pointer position at open; hover is ignored until it moves, so a cursor resting there doesn't steal the selection

    init() {
        for p in [panel, peek] {
            p.level = .popUpMenu
            p.isOpaque = false
            p.backgroundColor = .clear
            p.hasShadow = true
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        }
        peek.ignoresMouseEvents = true
        peekImage.imageScaling = .scaleAxesIndependently
        peekImage.wantsLayer = true
        peekImage.layer?.borderWidth = 4
        peekImage.layer?.cornerRadius = 12 // roughly the corner radius of macOS windows
        peekImage.layer?.masksToBounds = true
        peek.contentView = peekImage
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 8
        stack.edgeInsets = NSEdgeInsets(top: 12, left: 12, bottom: 12, right: 12)
        stack.translatesAutoresizingMaskIntoConstraints = false
        let bg = NSVisualEffectView()
        bg.material = .hudWindow
        bg.state = .active
        bg.wantsLayer = true
        bg.layer?.cornerRadius = 14
        bg.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: bg.leadingAnchor), stack.trailingAnchor.constraint(equalTo: bg.trailingAnchor),
            stack.topAnchor.constraint(equalTo: bg.topAnchor), stack.bottomAnchor.constraint(equalTo: bg.bottomAnchor),
        ])
        panel.contentView = bg
    }


    var style = Style.thumbnails

    func show(_ d: Int) {
        reload()
        guard !wins.isEmpty else { tapState.open = false; return }
        select(step(0, d, wins.count))
        openedAt = NSEvent.mouseLocation
        panel.orderFrontRegardless()
        loadCaptures(thumbnails: style == .thumbnails)
    }

    // Re-lists windows and rebuilds the tiles (on open, and after a window control changed the list).
    func reload() {
        let all = listWindows()
        let ids = Set(all.map(\.id))
        thumbs = thumbs.filter { ids.contains($0.key) }
        mru.removeAll { !ids.contains($0) }
        style = Style(rawValue: defaults.integer(forKey: "style")) ?? .thumbnails
        wins = style != .thumbnails ? all : all.filter {
            !($0.minimized && defaults.bool(forKey: "thumbHideMinimized")) && !($0.hidden && defaults.bool(forKey: "thumbHideHidden"))
                && !($0.space != nil && defaults.bool(forKey: "thumbHideSpaces"))
        }
        guard !wins.isEmpty else { return }
        panel.appearance = [NSAppearance(named: .aqua), NSAppearance(named: .darkAqua)][safe: defaults.integer(forKey: "theme")] ?? nil
        let size = defaults.integer(forKey: "size")
        if size < 3 { build(style, [0.75, 1, 1.3][size]) }
        else { // Auto: the largest size that fits the screen
            let fit = (NSScreen.main?.visibleFrame.size).map { NSSize(width: $0.width * 0.9, height: $0.height * 0.9) } ?? .zero
            for s in [1.3, 1, 0.75] {
                build(style, s)
                let f = stack.fittingSize
                if f.width <= fit.width && f.height <= fit.height { break }
            }
        }
        panel.center()
    }

    func close(_ w: Win) {
        var ref: CFTypeRef?
        if AXUIElementCopyAttributeValue(w.ax, kAXCloseButtonAttribute as CFString, &ref) == .success, let ref, CFGetTypeID(ref) == AXUIElementGetTypeID() {
            AXUIElementPerformAction(ref as! AXUIElement, kAXPressAction as CFString)
        }
        refreshSoon()
    }
    func minimize(_ w: Win) {
        AXUIElementSetAttributeValue(w.ax, kAXMinimizedAttribute as CFString, kCFBooleanTrue)
        refreshSoon()
    }
    func fullScreen(_ w: Win) {
        tapState.open = false
        cancel()
        focus(w)
        AXUIElementSetAttributeValue(w.ax, "AXFullScreen" as CFString, kCFBooleanTrue)
    }
    // Give the app a moment to apply the change, then redraw keeping the selection position.
    func refreshSoon() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [self] in
            guard active else { return }
            let keep = sel
            reload()
            if wins.isEmpty { tapState.open = false; return cancel() }
            select(min(keep, wins.count - 1))
            loadCaptures(thumbnails: style == .thumbnails)
        }
    }

    func move(_ d: Int) { select(step(sel, d, wins.count)) }
    func cancel() { panel.orderOut(nil); peek.orderOut(nil) }
    func commit() {
        cancel()
        if wins.indices.contains(sel) { focus(wins[sel]) }
    }

    func select(_ i: Int) {
        sel = i
        for (j, t) in tiles.enumerated() {
            t.layer?.backgroundColor = j == i ? NSColor.selectedContentBackgroundColor.cgColor : nil
        }
        updatePeek()
    }

    func build(_ style: Style, _ s: CGFloat) {
        stack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        previews = [:]
        tiles = wins.map { tile($0, style, s) }
        for (i, t) in tiles.enumerated() {
            t.onClick = { [unowned self] in tapState.open = false; self.select(i); self.commit() }
            t.onHover = { [unowned self] in
                if let p = self.openedAt, p == NSEvent.mouseLocation { return }
                self.openedAt = nil
                if self.sel != i { self.select(i) }
            }
        }
        let cols = [max(1, defaults.integer(forKey: "thumbColumns")), 8, 1][style.rawValue]
        for start in stride(from: 0, to: tiles.count, by: cols) {
            let row = NSStackView(views: Array(tiles[start..<min(start + cols, tiles.count)]))
            row.alignment = .top
            row.spacing = 8
            stack.addArrangedSubview(row)
        }
        panel.setContentSize(stack.fittingSize)
    }

    func tile(_ w: Win, _ style: Style, _ s: CGFloat) -> Tile {
        let label = NSTextField(labelWithString: w.title)
        label.font = .systemFont(ofSize: (style == .titles ? 13 : 12) * s)
        label.lineBreakMode = .byTruncatingTail
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let t: Tile
        switch style {
        case .thumbnails:
            let preview = imageView(thumbs[w.id] ?? w.icon, 200 * s, 125 * s)
            previews[w.id] = preview
            var parts: [NSView] = []
            if !defaults.bool(forKey: "thumbHideIcon") { parts.append(imageView(w.icon, 16 * s, 16 * s)) }
            if !defaults.bool(forKey: "thumbHideTitle") { parts.append(label) }
            if !defaults.bool(forKey: "thumbHideStatus"), let symbol = w.minimized ? "minus.circle" : w.hidden ? "eye.slash.circle" : w.space.map({ "\($0).circle" }) {
                let v = imageView(NSImage(systemSymbolName: symbol, accessibilityDescription: w.minimized ? "Minimized" : w.hidden ? "Hidden" : "Space \(w.space ?? 0)"), 14 * s, 14 * s)
                v.contentTintColor = .secondaryLabelColor
                if !parts.isEmpty { parts.append(NSView()) } // spacer pushes the badge to the trailing edge
                parts.append(v)
            }
            let caption = NSStackView(views: parts)
            caption.spacing = 4
            t = Tile(views: parts.isEmpty ? [preview] : [preview, caption])
            if !parts.isEmpty { caption.widthAnchor.constraint(equalToConstant: 200 * s).isActive = true }
            t.orientation = .vertical
            t.alignment = .leading
            t.widthAnchor.constraint(equalToConstant: 216 * s).isActive = true
            if !defaults.bool(forKey: "thumbHideControls") { addControls(t, on: preview, w, s) }
        case .icons:
            label.alignment = .center
            t = Tile(views: [imageView(w.icon, 96 * s, 96 * s), label])
            t.orientation = .vertical
            t.alignment = .centerX
            t.widthAnchor.constraint(equalToConstant: 112 * s).isActive = true
        case .titles:
            t = Tile(views: [imageView(w.icon, 20 * s, 20 * s), label])
            t.widthAnchor.constraint(equalToConstant: 480 * s).isActive = true
        }
        t.edgeInsets = NSEdgeInsets(top: 8 * s, left: 8 * s, bottom: 8 * s, right: 8 * s)
        t.wantsLayer = true
        t.layer?.cornerRadius = 8
        t.setAccessibilityLabel(w.title)
        return t
    }

    // Red/yellow/green dots over the thumbnail's top-left corner: close, minimize, full screen.
    func addControls(_ t: Tile, on preview: NSView, _ w: Win, _ s: CGFloat) {
        let d = 12 * s, gap = 6 * s
        // Constraints, not a frame: the preview has no size yet, so autoresizing would push the bar out of view.
        let bar = NSView()
        bar.translatesAutoresizingMaskIntoConstraints = false
        bar.isHidden = true
        let items: [(NSColor, String, () -> Void)] = [
            (.systemRed, "Close", { [unowned self] in self.close(w) }),
            (.systemYellow, "Minimize", { [unowned self] in self.minimize(w) }),
            (.systemGreen, "Full Screen", { [unowned self] in self.fullScreen(w) }),
        ]
        for (i, item) in items.enumerated() {
            let dot = NSView(frame: NSRect(x: CGFloat(i) * (d + gap), y: 0, width: d, height: d))
            dot.wantsLayer = true
            dot.layer?.backgroundColor = item.0.cgColor
            dot.layer?.cornerRadius = d / 2
            dot.setAccessibilityLabel(item.1)
            bar.addSubview(dot)
            t.actions.append((dot, item.2))
        }
        preview.addSubview(bar)
        NSLayoutConstraint.activate([
            bar.leadingAnchor.constraint(equalTo: preview.leadingAnchor, constant: 6 * s), bar.topAnchor.constraint(equalTo: preview.topAnchor, constant: 6 * s),
            bar.widthAnchor.constraint(equalToConstant: 3 * d + 2 * gap), bar.heightAnchor.constraint(equalToConstant: d),
        ])
        t.controls = bar
    }

    func capture(_ w: SCWindow, width: Int) async -> NSImage? {
        let cfg = SCStreamConfiguration()
        cfg.width = width
        cfg.height = max(1, Int(CGFloat(width) * w.frame.height / max(w.frame.width, 1)))
        cfg.showsCursor = false
        guard let img = try? await SCScreenshotManager.captureImage(contentFilter: SCContentFilter(desktopIndependentWindow: w), configuration: cfg) else { return nil }
        return NSImage(cgImage: img, size: NSSize(width: img.width, height: img.height))
    }

    // First use triggers the Screen Recording prompt; without it captures fail and tiles keep the app icon.
    func loadCaptures(thumbnails: Bool) {
        guard thumbnails || defaults.bool(forKey: "preview") else { return }
        let ids = wins.map(\.id)
        Task { @MainActor in
            guard let content = try? await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: false) else { return }
            scWindows = Dictionary(content.windows.map { ($0.windowID, $0) }, uniquingKeysWith: { a, _ in a })
            updatePeek()
            guard thumbnails else { return }
            for id in ids {
                guard let w = scWindows[id] else { continue }
                Task { @MainActor in
                    guard let ns = await self.capture(w, width: 400) else { return }
                    self.thumbs[id] = ns
                    self.previews[id]?.image = ns
                }
            }
        }
    }

    func updatePeek() {
        guard active, defaults.bool(forKey: "preview"), wins.indices.contains(sel), let w = scWindows[wins[sel].id] else { return peek.orderOut(nil) }
        let id = w.windowID
        // SCWindow.frame is top-left based on the primary display; Cocoa is bottom-left.
        let top = NSScreen.screens.first?.frame.maxY ?? 0
        peekImage.layer?.borderColor = NSColor.controlAccentColor.cgColor // read each time: the user may change it
        peek.setFrame(NSRect(x: w.frame.minX, y: top - w.frame.maxY, width: w.frame.width, height: w.frame.height), display: false)
        peekImage.image = thumbs[id]
        if thumbs[id] == nil { peek.orderOut(nil) } else { peek.order(.below, relativeTo: panel.windowNumber) }
        Task { @MainActor in
            let scale = NSScreen.main?.backingScaleFactor ?? 2
            guard let ns = await self.capture(w, width: Int(w.frame.width * scale)),
                  self.active, self.wins.indices.contains(self.sel), self.wins[self.sel].id == id else { return }
            self.peekImage.image = ns
            self.peek.order(.below, relativeTo: self.panel.windowNumber)
        }
    }
}

extension Array { subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil } }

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

// Mini mock-up of the switcher in each style, drawn over a gradient "wallpaper".
struct StyleCard: View {
    let style: Style
    let title: String
    let selected: Bool

    var body: some View {
        VStack(spacing: 8) {
            ZStack {
                LinearGradient(colors: [.orange, .pink, .purple, .blue], startPoint: .topLeading, endPoint: .bottomTrailing)
                mock.padding(6).background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 6))
            }
            .frame(width: 150, height: 92)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(selected ? Color.accentColor : .secondary.opacity(0.3), lineWidth: selected ? 3 : 1))
            Text(title).fontWeight(selected ? .semibold : .regular)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }

    @ViewBuilder var mock: some View {
        switch style {
        case .thumbnails:
            HStack(spacing: 4) { ForEach(0..<3, id: \.self) { _ in RoundedRectangle(cornerRadius: 2).fill(.white).frame(width: 30, height: 22) } }
        case .icons:
            HStack(spacing: 4) { ForEach([Color.blue, .teal, .yellow], id: \.self) { c in RoundedRectangle(cornerRadius: 5).fill(c.gradient).frame(width: 24, height: 24) } }
        case .titles:
            VStack(spacing: 3) { ForEach(0..<3, id: \.self) { _ in HStack(spacing: 3) { Circle().fill(.white).frame(width: 7); Capsule().fill(.white.opacity(0.8)).frame(width: 50, height: 5) } } }
        }
    }
}

// Options for the Thumbnails style, in a sheet like System Settings' "Customize…" panes.
struct ThumbnailOptions: View {
    @Environment(\.dismiss) var dismiss
    @State var tab = 0
    @AppStorage("thumbHideIcon") var hideIcon = false
    @AppStorage("thumbHideTitle") var hideTitle = false
    @AppStorage("thumbHideStatus") var hideStatus = false
    @AppStorage("thumbHideControls") var hideControls = false
    @AppStorage("thumbHideMinimized") var hideMinimized = false
    @AppStorage("thumbHideHidden") var hideHidden = false
    @AppStorage("thumbHideSpaces") var hideSpaces = false
    @AppStorage("thumbColumns") var columns = 5

    var body: some View {
        VStack(spacing: 0) {
            preview.padding([.horizontal, .top], 20)
            Picker("", selection: $tab) { Text("Show & Hide").tag(0); Text("Advanced").tag(1) }
                .pickerStyle(.segmented).labelsHidden().padding(.horizontal, 20).padding(.top, 16)
            Form {
                if tab == 0 {
                    Section {
                        Toggle("Hide app icon", isOn: $hideIcon)
                        Toggle("Hide window title", isOn: $hideTitle)
                        Toggle(isOn: $hideStatus) {
                            Text("Hide status icons")
                            Text("Minimized windows, windows of hidden apps and the Space number of windows on other Spaces.")
                        }
                        Toggle("Hide window controls on mouse hover", isOn: $hideControls)
                    }
                    Section("Windows") {
                        Toggle("Hide minimized windows", isOn: $hideMinimized)
                        Toggle("Hide windows of hidden apps", isOn: $hideHidden)
                        Toggle("Hide windows on other Spaces", isOn: $hideSpaces)
                    }
                } else {
                    Section {
                        Stepper("Thumbnails per row: \(columns)", value: $columns, in: 1...10)
                    }
                }
            }
            .formStyle(.grouped)
            .frame(height: 330)
            Divider()
            HStack { Spacer(); Button("Done") { dismiss() }.keyboardShortcut(.defaultAction) }.padding(16)
        }
        .frame(width: 520)
    }

    // Live mock-up that follows the toggles above.
    var preview: some View {
        ZStack {
            LinearGradient(colors: [.orange, .pink, .purple, .blue], startPoint: .topLeading, endPoint: .bottomTrailing)
            HStack(spacing: 8) {
                ForEach(["Documents", "Downloads", "Music"], id: \.self) { name in
                    VStack(alignment: .leading, spacing: 4) {
                        ZStack(alignment: .topLeading) {
                            RoundedRectangle(cornerRadius: 3).fill(.white).frame(width: 120, height: 72)
                            if !hideControls && name == "Documents" {
                                HStack(spacing: 4) { ForEach([Color.red, .yellow, .green], id: \.self) { Circle().fill($0).frame(width: 8) } }.padding(5)
                            }
                        }
                        HStack(spacing: 4) {
                            if !hideIcon { Image(systemName: "folder.fill").foregroundStyle(.blue) }
                            if !hideTitle { Text(name).lineLimit(1) }
                            Spacer(minLength: 0)
                            if !hideStatus && name == "Music" { Image(systemName: "2.circle").foregroundStyle(.secondary) }
                        }
                        .font(.caption)
                        .frame(width: 120)
                    }
                    .padding(6)
                    .background(name == "Documents" ? Color.accentColor.opacity(0.8) : .clear, in: RoundedRectangle(cornerRadius: 6))
                }
            }
            .padding(10)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 10))
        }
        .frame(height: 200)
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .accessibilityHidden(true)
    }
}

struct SettingsView: View {
    @State var customizing = false
    @AppStorage("style") var style = Style.thumbnails.rawValue
    @AppStorage("size") var size = 1
    @AppStorage("theme") var theme = 2
    @AppStorage("preview") var preview = false
    @State var login = SMAppService.mainApp.status == .enabled

    var body: some View {
        Form {
            Section {
                HStack(spacing: 16) {
                    ForEach([(Style.thumbnails, "Thumbnails"), (.icons, "App Icons"), (.titles, "Titles")], id: \.0) { s, title in
                        StyleCard(style: s, title: title, selected: style == s.rawValue).onTapGesture { style = s.rawValue }
                    }
                }
                .frame(maxWidth: .infinity)
                if style == Style.thumbnails.rawValue {
                    LabeledContent("Thumbnails") { Button("Customize…") { customizing = true } }
                }
                Picker("Size", selection: $size) {
                    Label("Small", systemImage: "circle.righthalf.filled").tag(0)
                    Label("Medium", systemImage: "circle.lefthalf.filled").tag(1)
                    Label("Large", systemImage: "circle.fill").tag(2)
                    Label("Auto", systemImage: "sparkles").tag(3)
                }
                Picker("Theme", selection: $theme) {
                    Label("Light", systemImage: "sun.max").tag(0)
                    Label("Dark", systemImage: "moon").tag(1)
                    Label("System", systemImage: "laptopcomputer").tag(2)
                }
                Toggle("Preview selected window", isOn: $preview)
            } header: {
                Text("Appearance")
            }
            Section {
                Toggle("Open at login", isOn: $login).onChange(of: login) { _, on in
                    guard on != (SMAppService.mainApp.status == .enabled) else { return } // also stops the revert below from re-triggering
                    do { try on ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister() }
                    catch { NSAlert(error: error).runModal() }
                    login = SMAppService.mainApp.status == .enabled
                }
            } header: {
                Text("General")
            }
        }
        .formStyle(.grouped)
        .pickerStyle(.segmented)
        .sheet(isPresented: $customizing) { ThumbnailOptions() }
        .frame(width: 560)
        .fixedSize()
    }
}

final class Settings: NSObject {
    var window: NSWindow?

    @objc func open() {
        if window == nil {
            let w = NSWindow(contentViewController: NSHostingController(rootView: SettingsView()))
            w.title = "Tabalt Settings"
            w.styleMask = [.titled, .closable]
            w.isReleasedWhenClosed = false
            w.collectionBehavior = .moveToActiveSpace // follow the user instead of staying on the Space it was first opened on
            w.center()
            window = w
        }
        // Cooperative activate() is often refused for a menu bar app while another app is frontmost.
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
        window?.orderFrontRegardless()
    }
}

let settings = Settings()

final class Menu: NSObject {
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)

    override init() {
        super.init()
        item.button?.title = "⌥⇥"
        let m = NSMenu()
        let prefs = NSMenuItem(title: "Settings…", action: #selector(Settings.open), keyEquivalent: ",")
        prefs.target = settings
        m.addItem(prefs)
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
}

let switcher = Switcher()
var tap: CFMachPort?

// Switcher state as seen by the tap thread; the tap must decide without waiting for the main thread.
final class TapState {
    private let lock = NSLock()
    private var _open = false
    var open: Bool {
        get { lock.withLock { _open } }
        set { lock.withLock { _open = newValue } }
    }
}
let tapState = TapState()

func onMain(_ f: @escaping () -> Void) { DispatchQueue.main.async(execute: f) }

// Runs on its own thread and only decides: every key press in the system waits for this callback,
// so the real work (listing windows, AX calls that can hang on a frozen app) goes to the main thread.
let callback: CGEventTapCallBack = { _, type, event, _ in
    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
        if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
        return Unmanaged.passUnretained(event)
    }
    let flags = event.flags
    if type == .flagsChanged {
        if tapState.open && !flags.contains(.maskAlternate) { // Option released
            tapState.open = false
            onMain { switcher.commit() }
        }
        // Shift pressed (keycodes 56/60, flag set = down) steps back without needing Tab.
        else if tapState.open && flags.contains(.maskShift) && [56, 60].contains(event.getIntegerValueField(.keyboardEventKeycode)) { onMain { switcher.move(-1) } }
        return Unmanaged.passUnretained(event)
    }
    let key = event.getIntegerValueField(.keyboardEventKeycode)
    let optOnly = flags.contains(.maskAlternate) && !flags.contains(.maskCommand) && !flags.contains(.maskControl)
    if key == 48 && optOnly { // Tab
        let d = flags.contains(.maskShift) ? -1 : 1
        if tapState.open { onMain { switcher.move(d) } } else { tapState.open = true; onMain { switcher.show(d) } }
        return nil
    }
    if tapState.open && key == 53 { // Esc
        tapState.open = false
        onMain { switcher.cancel() }
        return nil
    }
    return Unmanaged.passUnretained(event)
}

assert(step(0, 1, 3) == 1 && step(0, -1, 3) == 2 && step(2, 1, 3) == 0 && step(0, 1, 1) == 0)
assert(isNewer("v0.10.0", than: "0.9.9") && isNewer("v1.0.0", than: "0.3.1") && !isNewer("v0.3.1", than: "0.3.1") && !isNewer("v0.3.0", than: "0.3.1"))

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
// Carry over the old "Show thumbnails" toggle: off meant app icons.
if defaults.object(forKey: "style") == nil, defaults.object(forKey: "thumbnails") as? Bool == false { defaults.set(Style.icons.rawValue, forKey: "style") }
defaults.register(defaults: ["style": Style.thumbnails.rawValue, "thumbColumns": 5, "size": 1, "theme": 2, "preview": false])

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
// A frozen app would otherwise block each AX call for the 6 s default.
AXUIElementSetMessagingTimeout(AXUIElementCreateSystemWide(), 1)
let tapThread = Thread {
    CFRunLoopAddSource(CFRunLoopGetCurrent(), CFMachPortCreateRunLoopSource(nil, tap, 0), .commonModes)
    CGEvent.tapEnable(tap: tap, enable: true)
    CFRunLoopRun()
}
tapThread.qualityOfService = .userInteractive
tapThread.start()

mru = listWindows().map(\.id) // also warms the AX cache so the first ⌥⇥ doesn't pay for the other-Spaces scan
trackFocus()
let menu = Menu()
updater.start()
app.run()
