import AppKit
import Carbon.HIToolbox

extension NSScreen {
    var displayID: CGDirectDisplayID? {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }
}

final class Cover: NSView {
    var restore: (() -> Void)?

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { restore?() }
    override func rightMouseDown(with event: NSEvent) { restore?() }
}

final class BlackPanel: NSPanel {
    override var canBecomeKey: Bool { true }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == kVK_Escape {
            (contentView as? Cover)?.restore?()
        } else {
            super.keyDown(with: event)
        }
    }
}

final class DisplayTile: NSButton {
    var displayID: CGDirectDisplayID = 0
    var covered = false
    private var hovered = false { didSet { needsDisplay = true } }
    private var hoverArea: NSTrackingArea?

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        // The tracking area follows visibleRect, including after a resize.
        if hoverArea == nil {
            let area = NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                      owner: self, userInfo: nil)
            addTrackingArea(area)
            hoverArea = area
        }
        hovered = window.map { bounds.contains(convert($0.mouseLocationOutsideOfEventStream, from: nil)) } ?? false
    }

    override func mouseEntered(with event: NSEvent) { hovered = true }
    override func mouseExited(with event: NSEvent) { hovered = false }

    override func draw(_ dirtyRect: NSRect) {
        let inset: CGFloat = hovered ? 2 : 1
        let path = NSBezierPath(roundedRect: bounds.insetBy(dx: inset, dy: inset), xRadius: 6, yRadius: 6)
        let blue = NSColor(srgbRed: 0.10, green: 0.36, blue: 0.72, alpha: 1)
        (isHighlighted ? NSColor.systemIndigo : covered ? .black : blue).setFill()
        path.fill()
        if hovered {
            NSColor.white.withAlphaComponent(0.16).setFill()
            path.fill()
        }
        path.lineWidth = hovered ? 3 : 1
        NSColor.white.withAlphaComponent(hovered ? 1 : 0.45).setStroke()
        path.stroke()
        let style = NSMutableParagraphStyle()
        style.alignment = .center
        style.lineBreakMode = .byTruncatingTail
        let label = NSRect(x: 5, y: bounds.midY - 8, width: max(0, bounds.width - 10), height: 16)
        (title as NSString).draw(in: label, withAttributes: [
            .foregroundColor: NSColor.white, .font: NSFont.systemFont(ofSize: 12, weight: .medium),
            .paragraphStyle: style
        ])
    }
}

@MainActor
final class Controller: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var status: NSStatusItem?
    private var active: (id: CGDirectDisplayID, panel: BlackPanel)?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        status = item
        let menu = NSMenu()
        menu.delegate = self
        menu.autoenablesItems = false
        item.menu = menu
        item.button?.image = Self.displayIcon()
        item.button?.toolTip = "Display Blackout"
    }

    private static func displayIcon() -> NSImage {
        let icon = NSImage(size: NSSize(width: 20, height: 18), flipped: false) { _ in
            let dark = NSAppearance.currentDrawing().bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            let rim: NSColor = dark ? .white : .black
            func fill(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat,
                      _ radius: CGFloat, _ color: NSColor) {
                color.setFill()
                let rect = NSRect(x: x, y: y, width: w, height: h)
                NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
            }
            fill(7, 1, 6, 1.5, 0.75, rim)
            fill(9, 2, 2, 3, 0, rim)
            fill(1, 4, 18, 12.5, 2, rim)
            fill(2.25, 5.25, 15.5, 10, 1, dark ? .black : .white)
            fill(3, 6, 14, 8.5, 0.5, .black)
            return true
        }
        icon.accessibilityDescription = "Display Blackout"
        return icon
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let screens = NSScreen.screens
        let desktop = screens.reduce(NSRect.null) { $0.union($1.frame) }
        if !desktop.isEmpty, let widest = screens.map({ $0.frame.width }).max(), widest > 0 {
            // Both NSScreen and this unflipped view use a bottom-left origin.
            let scale = min(320 / desktop.width, 210 / desktop.height, 180 / widest)
            let width = desktop.width * scale
            let heading = NSTextField(labelWithString: String(localized: "menu.heading"))
            heading.font = .systemFont(ofSize: 13, weight: .semibold)
            heading.alignment = NSApp.userInterfaceLayoutDirection == .rightToLeft ? .right : .left
            let labelSize = heading.intrinsicContentSize
            let map = NSView(frame: NSRect(x: 0, y: 0,
                width: max(234, width + 24, ceil(labelSize.width) + 32),
                height: desktop.height * scale + ceil(labelSize.height) + 28))
            // Keep physical coordinates independent of the interface language.
            map.userInterfaceLayoutDirection = .leftToRight
            heading.frame = NSRect(x: 15, y: desktop.height * scale + 18,
                                   width: map.bounds.width - 30, height: ceil(labelSize.height))
            map.addSubview(heading)
            for (index, screen) in screens.enumerated() {
                guard let id = screen.displayID else { continue }
                let f = screen.frame
                let rect = NSRect(x: (f.minX - desktop.minX) * scale + (map.bounds.width - width) / 2,
                                  y: (f.minY - desktop.minY) * scale + 10,
                                  width: f.width * scale, height: f.height * scale)
                let tile = DisplayTile(frame: rect.insetBy(dx: min(2, rect.width / 8), dy: min(2, rect.height / 8)))
                tile.isBordered = false
                let name = screen.localizedName
                tile.title = name.isEmpty || name == "Unknown Display" || name.hasPrefix("Unknown Display (")
                    ? String.localizedStringWithFormat(String(localized: "display.number"), Int32(index + 1))
                    : name
                tile.displayID = id
                tile.covered = active?.id == id
                let format = tile.covered ? String(localized: "display.restore") : String(localized: "display.blackout")
                tile.toolTip = String.localizedStringWithFormat(format, tile.title)
                tile.setAccessibilityLabel(tile.toolTip)
                tile.target = self
                tile.action = #selector(selectScreen(_:))
                map.addSubview(tile)
            }
            let entry = NSMenuItem()
            entry.view = map
            menu.addItem(entry)
        }
        menu.addItem(.separator())
        menu.addItem(withTitle: String(localized: "menu.quit"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q").target = NSApp
    }

    @objc private func selectScreen(_ sender: DisplayTile) {
        let id = sender.displayID
        sender.superview?.enclosingMenuItem?.menu?.cancelTracking()
        let previous = active?.id
        restore()
        guard id != previous,
              let screen = NSScreen.screens.first(where: { $0.displayID == id }) else { return }

        // NSScreen.frame is already in global coordinates.
        let panel = BlackPanel(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel],
                               backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.backgroundColor = .black
        panel.hasShadow = false
        panel.level = .screenSaver
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.animationBehavior = .none
        let cover = Cover()
        cover.restore = { [weak self] in self?.restore() }
        panel.contentView = cover
        active = (id, panel)
        #if TEST
        panel.alphaValue = 0
        panel.ignoresMouseEvents = true
        panel.orderFrontRegardless()
        #else
        panel.makeKeyAndOrderFront(nil)
        #endif
    }

    private func restore() {
        active?.panel.orderOut(nil)
        active = nil
    }

    func applicationDidChangeScreenParameters(_ notification: Notification) {
        status?.menu?.cancelTracking()
        restore()
    }
    func applicationWillTerminate(_ notification: Notification) { restore() }

    #if TEST
    func check() {
        let menu = NSMenu()
        menuNeedsUpdate(menu)
        guard let map = menu.items.first?.view else {
            preconditionFailure("Tests require a logged-in macOS desktop with a display")
        }
        func render() -> Data {
            let preview = NSImage(size: map.bounds.size)
            preview.lockFocus()
            NSColor.windowBackgroundColor.setFill()
            map.bounds.fill()
            map.displayIgnoringOpacity(map.bounds, in: NSGraphicsContext.current!)
            preview.unlockFocus()
            return NSBitmapImageRep(data: preview.tiffRepresentation!)!.representation(using: .png, properties: [:])!
        }
        let entries = map.subviews.compactMap { $0 as? DisplayTile }
        precondition(!entries.isEmpty && entries.count == NSScreen.screens.count)
        let language = Bundle.main.preferredLocalizations.first!
        precondition(language == ProcessInfo.processInfo.environment["EXPECTED_LANGUAGE"])
        let heading = map.subviews.first as! NSTextField
        precondition(heading.frame.width >= heading.intrinsicContentSize.width)
        precondition(heading.stringValue != "menu.heading" && menu.items.last!.title != "menu.quit")
        print(language, heading.stringValue, menu.items.last!.title, entries[0].toolTip!)
        precondition(entries.allSatisfy { $0.toolTip?.contains($0.title) == true })
        let normal = render()
        let tile = entries[0]
        tile.updateTrackingAreas()
        tile.mouseEntered(with: NSEvent())
        let highlight = render()
        precondition(highlight != normal && active == nil)
        try! highlight.write(to: URL(fileURLWithPath: "build/hover-\(language).png"))
        tile.mouseExited(with: NSEvent())
        precondition(render() == normal && active == nil)
        for (entry, screen) in zip(entries, NSScreen.screens) {
            entry.performClick(nil)
            let panel = active!.panel
            precondition(panel.frame == screen.frame && panel.isVisible)
            let updated = NSMenu()
            menuNeedsUpdate(updated)
            let tiles = updated.items.first!.view!.subviews.compactMap { $0 as? DisplayTile }
            let selected = tiles.first { $0.displayID == entry.displayID }!
            precondition(selected.toolTip != entry.toolTip && selected.toolTip!.contains(entry.title))
            print(selected.toolTip!, entry.frame, panel.frame)
            for other in entries where other !== entry {
                precondition(!entry.frame.intersects(other.frame))
                let f = NSScreen.screens.first { $0.displayID == other.displayID }!.frame
                precondition((entry.frame.midX - other.frame.midX) * (screen.frame.midX - f.midX) >= 0)
                precondition((entry.frame.midY - other.frame.midY) * (screen.frame.midY - f.midY) >= 0)
            }
            entry.performClick(nil)
            precondition(active == nil && !panel.isVisible)
            for type in [NSEvent.EventType.leftMouseDown, .rightMouseDown, .keyDown] {
                entry.performClick(nil)
                let window = active!.panel
                let cover = window.contentView as! Cover
                precondition(cover.bounds.size == screen.frame.size)
                if type == .keyDown {
                    let escape = NSEvent.keyEvent(with: type, location: .zero, modifierFlags: [],
                        timestamp: 0, windowNumber: window.windowNumber, context: nil,
                        characters: "\u{1b}", charactersIgnoringModifiers: "\u{1b}",
                        isARepeat: false, keyCode: UInt16(kVK_Escape))!
                    window.keyDown(with: escape)
                } else {
                    let click = NSEvent.mouseEvent(with: type, location: .zero, modifierFlags: [],
                        timestamp: 0, windowNumber: window.windowNumber, context: nil,
                        eventNumber: 1, clickCount: 1, pressure: 1)!
                    precondition(cover.acceptsFirstMouse(for: click))
                    if type == .leftMouseDown {
                        cover.mouseDown(with: click)
                    } else {
                        cover.rightMouseDown(with: click)
                    }
                }
                precondition(active == nil && !window.isVisible, "Failed to restore: \(type)")
            }
            entry.performClick(nil)
            applicationDidChangeScreenParameters(Notification(name: NSApplication.didChangeScreenParametersNotification))
            precondition(active == nil)
        }
        for (entry, screen) in zip(entries, NSScreen.screens) {
            let previous = active?.panel
            entry.performClick(nil)
            precondition(previous?.isVisible != true)
            precondition(active?.id == screen.displayID)
            precondition(active?.panel.isVisible == true && active?.panel.frame == screen.frame)
        }
        applicationWillTerminate(Notification(name: NSApplication.willTerminateNotification))
        precondition(active == nil)
        print("OK")
    }
    #endif
}

let app = NSApplication.shared
let controller = Controller()
#if TEST
controller.check()
#else
app.delegate = controller
app.run()
#endif
