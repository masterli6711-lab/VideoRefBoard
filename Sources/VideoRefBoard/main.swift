import AppKit
import SwiftUI
import UniformTypeIdentifiers

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let store = BoardStore()
    private var window: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        setupMainMenu()

        let win = NSWindow(
            contentRect: NSRect(x: 100, y: 100, width: 1380, height: 840),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        win.title = "VideoRefBoard"
        win.titlebarAppearsTransparent = true
        win.appearance = NSAppearance(named: .darkAqua)
        win.backgroundColor = NSColor(calibratedRed: 0.105, green: 0.114, blue: 0.136, alpha: 1.0)
        win.minSize = NSSize(width: 1020, height: 520)
        win.hidesOnDeactivate = false
        win.isReleasedWhenClosed = false
        win.delegate = self

        let hostingView = NSHostingView(rootView: ContentView(store: store))
        win.contentView = hostingView
        win.center()

        self.window = win

        store.onWindowConfigChanged = { [weak self] in
            self?.syncWindowProperties()
        }
        store.onRequestImportPanel = { [weak self] in
            self?.presentImportPanel()
        }

        // Automatically restore last session (even if user didn't click Save)
        store.restoreLastSession()
        // If user already has saved boards, show the library sidebar cleanly on launch if canvas is empty
        if store.items.isEmpty && !store.savedBoards.isEmpty {
            store.showBoardsSidebar = true
        }

        win.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func syncWindowProperties() {
        guard let win = window else { return }
        if store.isAlwaysOnTop {
            win.level = .floating
            win.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        } else {
            win.level = .normal
            win.collectionBehavior = []
        }
        win.alphaValue = CGFloat(store.windowOpacity)
    }

    @objc func presentImportPanel() {
        let panel = NSOpenPanel()
        panel.title = "选择要导入的视频、图片或文本文件（可多选）"
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.allowedContentTypes = [
            .movie, .mpeg4Movie, .quickTimeMovie, .video,
            .image, .png, .jpeg, .webP, .heic, .gif,
            .plainText, .utf8PlainText, .text, .sourceCode, .json
        ]

        if let win = window {
            panel.beginSheetModal(for: win) { [weak self] response in
                guard response == .OK else { return }
                self?.store.addFiles(urls: panel.urls)
            }
        } else if panel.runModal() == .OK {
            store.addFiles(urls: panel.urls)
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            window?.makeKeyAndOrderFront(nil)
        }
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    func applicationWillTerminate(_ notification: Notification) {
        // Save session BEFORE releasing items
        store.saveLastSessionNow()
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        store.addFiles(urls: urls)
    }

    func windowWillClose(_ notification: Notification) {
        // Critical: save current session first, then release players without overwriting session
        store.saveLastSessionNow()
        store.releaseAllItemsOnly()
    }

    private func setupMainMenu() {
        let mainMenu = NSMenu()

        // App menu
        let appMenuItem = NSMenuItem()
        mainMenu.addItem(appMenuItem)
        let appMenu = NSMenu()
        appMenuItem.submenu = appMenu
        appMenu.addItem(withTitle: "关于 VideoRefBoard", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "退出 VideoRefBoard", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")

        // File menu
        let fileMenuItem = NSMenuItem()
        mainMenu.addItem(fileMenuItem)
        let fileMenu = NSMenu(title: "文件")
        fileMenuItem.submenu = fileMenu

        let newItem = NSMenuItem(title: "新建空白画布", action: #selector(handleNewBoard), keyEquivalent: "n")
        newItem.target = self
        fileMenu.addItem(newItem)

        let openItem = NSMenuItem(title: "导入素材（视频 / 图片 / 文本）…", action: #selector(presentImportPanel), keyEquivalent: "o")
        openItem.target = self
        fileMenu.addItem(openItem)

        fileMenu.addItem(.separator())

        let saveItem = NSMenuItem(title: "保存参考板", action: #selector(handleSaveBoard), keyEquivalent: "s")
        saveItem.target = self
        fileMenu.addItem(saveItem)

        let saveAsItem = NSMenuItem(title: "另存为新参考板…", action: #selector(handleSaveAsBoard), keyEquivalent: "S")
        saveAsItem.keyEquivalentModifierMask = [.command, .shift]
        saveAsItem.target = self
        fileMenu.addItem(saveAsItem)

        fileMenu.addItem(.separator())
        fileMenu.addItem(withTitle: "关闭窗口", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")

        // View & Controls menu
        let viewMenuItem = NSMenuItem()
        mainMenu.addItem(viewMenuItem)
        let viewMenu = NSMenu(title: "视图与控制")
        viewMenuItem.submenu = viewMenu

        let sidebarItem = NSMenuItem(title: "显示 / 隐藏参考库", action: #selector(handleToggleSidebar), keyEquivalent: "b")
        sidebarItem.target = self
        viewMenu.addItem(sidebarItem)

        let pinItem = NSMenuItem(title: "切换始终置顶", action: #selector(handleTogglePin), keyEquivalent: "t")
        pinItem.target = self
        viewMenu.addItem(pinItem)

        let gridItem = NSMenuItem(title: "一键网格排布", action: #selector(handleArrangeGrid), keyEquivalent: "g")
        gridItem.target = self
        viewMenu.addItem(gridItem)

        let muteItem = NSMenuItem(title: "全部静音 / 取消静音", action: #selector(handleToggleMute), keyEquivalent: "m")
        muteItem.target = self
        viewMenu.addItem(muteItem)

        viewMenu.addItem(.separator())

        let zoomInItem = NSMenuItem(title: "放大画布", action: #selector(handleZoomIn), keyEquivalent: "=")
        zoomInItem.target = self
        viewMenu.addItem(zoomInItem)

        let zoomOutItem = NSMenuItem(title: "缩小画布", action: #selector(handleZoomOut), keyEquivalent: "-")
        zoomOutItem.target = self
        viewMenu.addItem(zoomOutItem)

        let zoomResetItem = NSMenuItem(title: "重置画布 100%", action: #selector(handleZoomReset), keyEquivalent: "0")
        zoomResetItem.target = self
        viewMenu.addItem(zoomResetItem)

        let fitItem = NSMenuItem(title: "适应全部素材", action: #selector(handleFitView), keyEquivalent: "f")
        fitItem.target = self
        viewMenu.addItem(fitItem)

        NSApp.mainMenu = mainMenu
    }

    @objc private func handleNewBoard() { store.createNewBlankBoard() }
    @objc private func handleSaveBoard() { store.triggerSaveCurrentBoard() }
    @objc private func handleSaveAsBoard() { store.showSaveSheet = true }
    @objc private func handleToggleSidebar() {
        store.refreshSavedBoards()
        store.showBoardsSidebar.toggle()
    }
    @objc private func handleTogglePin() { store.isAlwaysOnTop.toggle() }
    @objc private func handleArrangeGrid() { store.arrangeInGrid() }
    @objc private func handleToggleMute() { store.toggleMuteAll() }
    @objc private func handleZoomIn() { store.zoomIn() }
    @objc private func handleZoomOut() { store.zoomOut() }
    @objc private func handleZoomReset() { store.resetViewport() }
    @objc private func handleFitView() { store.fitAllVideos() }
}

let app = NSApplication.shared
app.setActivationPolicy(.regular)
let delegate = AppDelegate()
app.delegate = delegate
app.run()
