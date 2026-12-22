import AppKit
import SwiftUI

/// A borderless-looking panel that can take keyboard focus without activating the app,
/// so the app you were typing in stays frontmost and receives the paste.
final class KeyPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class PanelController: NSObject, NSWindowDelegate {
    private let panel: KeyPanel
    private let store: ClipStore
    private let monitor: ClipboardMonitor
    private let model = PanelModel()
    private var keyMonitor: Any?

    init(store: ClipStore, monitor: ClipboardMonitor) {
        self.store = store
        self.monitor = monitor
        panel = KeyPanel(contentRect: NSRect(x: 0, y: 0, width: 400, height: 480),
                         styleMask: [.nonactivatingPanel, .titled, .fullSizeContentView],
                         backing: .buffered, defer: false)
        super.init()

        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        [.closeButton, .miniaturizeButton, .zoomButton].forEach { panel.standardWindowButton($0)?.isHidden = true }
        panel.isMovableByWindowBackground = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.hidesOnDeactivate = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.delegate = self

        var view = HistoryView(store: store, model: model, onChoose: { [weak self] in self?.choose($0) })
        #if !APPSTORE
        view.onEnableAutoPaste = { [weak self] in self?.openAccessibility() }
        #endif
        panel.contentView = NSHostingView(rootView: view)
    }

    var isVisible: Bool { panel.isVisible }

    func toggle() { panel.isVisible ? hide() : show() }

    func show() {
        model.query = ""
        model.selection = 0
        #if !APPSTORE
        model.autoPasteAllowed = AutoPaste.isAllowed
        #endif
        positionNearMouse()
        panel.makeKeyAndOrderFront(nil)
        model.focusToken += 1
        if keyMonitor == nil {
            keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                // Returning a Bool (not the NSEvent) keeps the event out of the main-actor hop.
                let consumed = MainActor.assumeIsolated { self?.handle(event) ?? false }
                return consumed ? nil : event
            }
        }
    }

    func hide() {
        panel.orderOut(nil)
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        keyMonitor = nil
    }

    func windowDidResignKey(_ notification: Notification) { hide() }

    private func positionNearMouse() {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main
        guard let vf = screen?.visibleFrame else { return }
        let size = panel.frame.size
        var x = mouse.x - size.width / 2
        var y = mouse.y - size.height - 12
        if y < vf.minY { y = mouse.y + 12 }
        x = min(max(x, vf.minX + 8), vf.maxX - size.width - 8)
        y = min(max(y, vf.minY + 8), vf.maxY - size.height - 8)
        panel.setFrameOrigin(NSPoint(x: x, y: y))
    }

    private func handle(_ event: NSEvent) -> Bool { // true = handled, swallow the key
        let items = model.visible(store)
        let flags = event.modifierFlags.intersection([.command, .option, .control, .shift])

        switch event.keyCode {
        case 53: // esc
            hide(); return true
        case 125: // down
            if !items.isEmpty { model.selection = min(model.selection + 1, items.count - 1) }
            return true
        case 126: // up
            model.selection = max(model.selection - 1, 0)
            return true
        case 36, 76: // return / enter; with ⇧ drops the formatting
            if items.indices.contains(model.selection) {
                choose(items[model.selection], plainText: flags == .shift)
            }
            return true
        default: break
        }

        guard flags == .command else { return false }
        let sel = items.indices.contains(model.selection) ? items[model.selection] : nil

        if event.keyCode == 51, let sel { // ⌘⌫
            store.remove(sel.id)
            model.selection = min(model.selection, max(model.visible(store).count - 1, 0))
            return true
        }
        switch event.charactersIgnoringModifiers?.lowercased() {
        case "p":
            if let sel { store.togglePin(sel.id) }
            return true
        case "w":
            hide(); return true
        case let c? where c.count == 1 && ("1"..."9").contains(c):
            let i = Int(c)! - 1
            if items.indices.contains(i) { choose(items[i]) }
            return true
        default:
            return false
        }
    }

    /// Puts the item on the clipboard and, in the direct-download version, pastes it too.
    func choose(_ item: ClipItem, plainText: Bool = false) {
        store.write(item, plainText: plainText)
        monitor.markOwnWrite()
        if !item.pinned { store.bumpToTop(item.id) }
        hide()
        #if !APPSTORE
        guard AutoPaste.isAllowed else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { AutoPaste.pressCommandV() }
        #endif
    }

    #if !APPSTORE
    func openAccessibility() {
        hide()
        AutoPaste.requestPermission()
    }
    #endif
}
