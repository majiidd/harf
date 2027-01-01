import AppKit
import Combine
import HarfCore
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let settings = Settings()
    private var model: AppModel!
    private var hotKey: HotKey!
    private var statusItem: NSStatusItem!
    private let popover = NSPopover()
    private var monitors: [Any?] = []
    private var subscriptions: Set<AnyCancellable> = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        do {
            model = AppModel(store: try .standard(resources: Bundle.main.resourceURL!), settings: settings)
        } catch {
            NSAlert(error: error).runModal()
            return NSApp.terminate(nil)
        }
        NSApp.mainMenu = makeMainMenu()
        setUpStatusItem()
        setUpPopover()

        hotKey = HotKey { [weak self] in self?.hotKeyPressed() }
        settings.$shortcut.sink { [weak self] shortcut in
            guard let self else { return }
            self.model.shortcutIsTaken = !self.hotKey.register(shortcut)
        }.store(in: &subscriptions)
        model.$phase.sink { [weak self] phase in
            self?.statusItem.button?.image = phase == .recording ? Theme.recordingMenuBarIcon : Theme.menuBarIcon
        }.store(in: &subscriptions)
        model.onPasted = { [weak self] in self?.popover.performClose(nil) }
    }

    /// Files opened with Harf from Finder.
    func application(_ application: NSApplication, open urls: [URL]) {
        guard let url = urls.first, model != nil else { return }
        showPopover(activating: true)
        model.transcribe(url)
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        showPopover(activating: true)
        return false
    }

    // MARK: Menu bar item

    private func setUpStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        guard let button = statusItem.button else { return }
        button.image = Theme.menuBarIcon
        button.setAccessibilityLabel("Harf")
        button.target = self
        button.action = #selector(statusItemClicked)
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        button.window?.registerForDraggedTypes([.fileURL])
        button.window?.delegate = self
    }

    @objc private func statusItemClicked() {
        if NSApp.currentEvent?.type == .rightMouseUp {
            showMenu()
        } else if popover.isShown {
            popover.performClose(nil)
        } else {
            showPopover(activating: true)
        }
    }

    private func showMenu() {
        let t = settings.interface
        let menu = NSMenu()
        menu.userInterfaceLayoutDirection = t.isRightToLeft ? .rightToLeft : .leftToRight
        func add(_ title: String, _ action: Selector, enabled: Bool = true) {
            let item = menu.addItem(withTitle: title, action: enabled ? action : nil, keyEquivalent: "")
            item.target = self
        }
        add(t(model.phase == .recording ? .stop : .record), #selector(hotKeyPressed))
        add(t(.copy), #selector(copyText), enabled: !model.text.isEmpty && !model.isBusy)
        add(t(.openFile), #selector(openFile), enabled: !model.isBusy)
        menu.addItem(.separator())
        add(t(.settings), #selector(openSettings))
        add(t(.quit), #selector(quit))
        // Attached only while open, so that a left click still opens the popover.
        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    @objc private func copyText() { model.copy() }
    @objc private func quit() { NSApp.terminate(nil) }

    @objc private func openFile() {
        showPopover(activating: true)
        FilePicker.open(for: model)
    }

    @objc private func openSettings() {
        model.page = .settings
        showPopover(activating: true)
    }

    /// Leaves the current app active, so that the text can be typed into it.
    @objc private func hotKeyPressed() {
        if model.phase != .recording { showPopover(activating: false) }
        model.toggleRecording()
    }

    // MARK: Popover

    private func setUpPopover() {
        popover.behavior = .applicationDefined
        popover.contentSize = Theme.size
        popover.contentViewController = NSHostingController(rootView: RootView(model: model, settings: settings))
        // Mouse up rather than down: a file dragged from Finder can still be dropped on the popover.
        monitors.append(NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseUp, .rightMouseUp]) { [weak self] _ in
            guard let self, self.popover.isShown, !self.model.isBusy, !FilePicker.isOpen,
                  let frame = self.popover.contentViewController?.view.window?.frame,
                  !frame.contains(NSEvent.mouseLocation) else { return }
            self.popover.performClose(nil)
        })
        monitors.append(NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, event.keyCode == 53, self.popover.isShown, !FilePicker.isOpen else { return event }
            if self.model.isBusy { self.model.cancel() } else { self.popover.performClose(nil) }
            return nil
        })
    }

    private func showPopover(activating: Bool) {
        guard let button = statusItem.button else { return }
        if activating { NSApp.activate(ignoringOtherApps: true) }
        if !popover.isShown {
            model.prepare()
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        }
        if activating { popover.contentViewController?.view.window?.makeKey() }
    }

    /// Never on screen, but ⌘C, ⌘V and ⌘A in the text only work with an Edit menu.
    private func makeMainMenu() -> NSMenu {
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll), keyEquivalent: "a")
        let main = NSMenu()
        main.addItem(withTitle: "", action: nil, keyEquivalent: "").submenu = NSMenu()
        main.addItem(withTitle: "Edit", action: nil, keyEquivalent: "").submenu = edit
        return main
    }
}

/// Files dropped on the menu bar icon.
extension AppDelegate: NSWindowDelegate, NSDraggingDestination {
    func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation { model.isBusy ? [] : .copy }

    func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let objects = sender.draggingPasteboard.readObjects(
            forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]
        )
        guard let url = objects?.first as? URL, !model.isBusy else { return false }
        showPopover(activating: true)
        model.transcribe(url)
        return true
    }
}
