import AppKit
import Carbon

final class GameWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
    var onMove: ((Direction) -> Void)?
    var onHide: (() -> Void)?
    var onReset: (() -> Void)?

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown {
            let modifiers = event.modifierFlags.intersection([.command, .control, .option, .shift])
            if event.keyCode == UInt16(kVK_Escape) && modifiers.isEmpty {
                if !event.isARepeat { onHide?() }
                return
            }
            // Physical R key: works even when Option changes the generated character.
            if event.keyCode == UInt16(kVK_ANSI_R) && modifiers == .option {
                if !event.isARepeat { onReset?() }
                return
            }
        }
        if event.type == .keyDown &&
            event.modifierFlags.intersection([.command, .control, .option]).isEmpty {
            let direction: Direction?
            switch event.keyCode {
            case 123: direction = .left
            case 124: direction = .right
            case 125: direction = .down
            case 126: direction = .up
            default:
                switch event.charactersIgnoringModifiers?.lowercased() {
                case "a": direction = .left
                case "d": direction = .right
                case "s": direction = .down
                case "w": direction = .up
                default: direction = nil
                }
            }
            if let direction = direction {
                onMove?(direction)
                return
            }
        }
        super.sendEvent(event)
    }
}

final class Controller: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let defaults = UserDefaults.standard
    private var game = Game.fresh()
    private var best = 0
    private var bestTile = 0
    private var window: GameWindow!
    private var tiles: [NSTextField] = []
    private var scoreLabel: NSTextField!
    private var bestItem: NSMenuItem!
    private var currentTileItem: NSMenuItem!
    private var bestTileItem: NSMenuItem!
    private var opacityItem: NSMenuItem!
    private var opacityOptions: [NSMenuItem] = []
    private var opacity: Double = 0.55
    private var statusItem: NSStatusItem!
    private var hotKey: EventHotKeyRef?
    private var eventHandler: EventHandlerRef?
    private var floating = true
    private var floatingItem: NSMenuItem!
    private var visibilityItem: NSMenuItem!
    private var hotKeyOK = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        if let data = defaults.data(forKey: "game"),
           let saved = try? JSONDecoder().decode(Game.self, from: data),
           saved.isValid { game = saved }
        best = max(defaults.integer(forKey: "best"), game.score)
        bestTile = max(defaults.integer(forKey: "bestTile"), game.maxTile)
        save()
        floating = defaults.object(forKey: "floating") == nil || defaults.bool(forKey: "floating")
        makeWindow()
        makeStatusMenu()
        hotKeyOK = registerHotKey()
        render()
        showWindow()
        if !hotKeyOK {
            let alert = NSAlert()
            alert.messageText = "⌥ + 2 단축키를 등록하지 못했습니다."
            alert.informativeText = "다른 앱이 해당 단축키를 사용 중일 수 있습니다. 메뉴 막대의 2048 메뉴에서 창을 표시하거나 숨길 수 있습니다."
            alert.runModal()
        }
    }

    private func label(_ text: String, size: CGFloat = 12, bold: Bool = false) -> NSTextField {
        let field = NSTextField(labelWithString: text)
        field.font = .systemFont(ofSize: size, weight: bold ? .semibold : .regular)
        field.lineBreakMode = .byTruncatingTail
        return field
    }

    private func place(_ view: NSView, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) {
        view.frame = NSRect(x: x, y: y, width: w, height: h)
        window.contentView!.addSubview(view)
    }

    private func gray(_ value: CGFloat) -> NSColor {
        NSColor(srgbRed: value, green: value, blue: value, alpha: 1)
    }

    private func makeWindow() {
        // 126 pt board, with just enough room for a quiet score footer.
        window = GameWindow(contentRect: NSRect(x: 0, y: 0, width: 150, height: 157),
                            styleMask: [.borderless],
                            backing: .buffered, defer: false)
        window.title = "2048"
        window.isReleasedWhenClosed = false
        window.isMovableByWindowBackground = true
        window.hasShadow = false
        window.backgroundColor = gray(0.10)
        window.appearance = NSAppearance(named: .darkAqua)
        window.delegate = self
        window.level = floating ? .floating : .normal
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        window.onMove = { [weak self] in self?.move($0) }
        window.onHide = { [weak self] in self?.hideWindow() }
        window.onReset = { [weak self] in self?.resetGame() }
        window.center()
        // Use a new autosave key so the old large window cannot be restored.
        window.setFrameAutosaveName("2048-mini-window-v2")
        if !window.setFrameUsingName("2048-mini-window-v2") {
            window.center()
        }
        window.setContentSize(NSSize(width: 150, height: 157))

        for i in 0..<16 {
            let tile = label("", size: 13, bold: false)
            tile.alignment = .center
            tile.maximumNumberOfLines = 1
            tile.lineBreakMode = .byClipping
            let box = NSView()
            box.wantsLayer = true
            box.layer?.cornerRadius = 1
            tile.frame = NSRect(x: 0, y: 7, width: 30, height: 16)
            box.addSubview(tile)
            place(box, CGFloat(12 + (i % 4) * 32),
                  CGFloat(19 + (3 - i / 4) * 32), 30, 30)
            tiles.append(tile)
        }

        scoreLabel = label("", size: 9)
        scoreLabel.alignment = .center
        scoreLabel.font = .monospacedDigitSystemFont(ofSize: 9, weight: .regular)
        scoreLabel.textColor = gray(0.48)
        place(scoreLabel, 8, 4, 134, 12)

        let saved = defaults.object(forKey: "opacity") == nil ? 0.55 : defaults.double(forKey: "opacity")
        opacity = min(1, max(0.15, saved))
        window.alphaValue = CGFloat(opacity)
    }

    private func makeStatusMenu() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.title = "2048"
        let menu = NSMenu()
        visibilityItem = NSMenuItem(title: "창 숨기기 / 표시", action: #selector(toggleWindow), keyEquivalent: "")
        visibilityItem.target = self
        menu.addItem(visibilityItem)
        floatingItem = NSMenuItem(title: "항상 위에 표시", action: #selector(toggleFloating), keyEquivalent: "")
        floatingItem.target = self
        floatingItem.state = floating ? .on : .off
        menu.addItem(floatingItem)
        opacityItem = NSMenuItem(title: "불투명도", action: nil, keyEquivalent: "")
        let opacityMenu = NSMenu()
        for percent in stride(from: 15, through: 100, by: 5) {
            let option = NSMenuItem(title: "\(percent)%", action: #selector(selectOpacity(_:)), keyEquivalent: "")
            option.target = self
            option.tag = percent
            opacityMenu.addItem(option)
            opacityOptions.append(option)
        }
        opacityItem.submenu = opacityMenu
        menu.addItem(opacityItem)
        refreshOpacityMenu()

        menu.addItem(.separator())
        bestTileItem = NSMenuItem(title: "역대 최고 블록: \(bestTile)", action: nil, keyEquivalent: "")
        bestTileItem.isEnabled = false
        menu.addItem(bestTileItem)
        currentTileItem = NSMenuItem(title: "현재 최대 블록: \(game.maxTile)", action: nil, keyEquivalent: "")
        currentTileItem.isEnabled = false
        menu.addItem(currentTileItem)
        bestItem = NSMenuItem(title: "최고 누적 점수: \(best)", action: nil, keyEquivalent: "")
        bestItem.isEnabled = false
        menu.addItem(bestItem)
        let restart = NSMenuItem(title: "새 게임", action: #selector(newGame), keyEquivalent: "")
        restart.target = self
        menu.addItem(restart)
        menu.addItem(.separator())
        let quit = NSMenuItem(title: "종료", action: #selector(quitApp), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)
        statusItem.menu = menu
    }

    private func registerHotKey() -> Bool {
        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard),
                                      eventKind: UInt32(kEventHotKeyPressed))
        let install = InstallEventHandler(GetApplicationEventTarget(), { _, _, context in
            guard let context = context else { return OSStatus(eventNotHandledErr) }
            let controller = Unmanaged<Controller>.fromOpaque(context).takeUnretainedValue()
            controller.toggleWindow()
            return noErr
        }, 1, &eventType, Unmanaged.passUnretained(self).toOpaque(), &eventHandler)
        guard install == noErr else { return false }
        let identifier = EventHotKeyID(signature: OSType(0x32303438), id: 1)
        let registered = RegisterEventHotKey(UInt32(kVK_ANSI_2), UInt32(optionKey), identifier,
                                             GetApplicationEventTarget(), 0, &hotKey)
        if registered != noErr {
            if let handler = eventHandler { RemoveEventHandler(handler) }
            eventHandler = nil
            return false
        }
        return true
    }

    @objc private func toggleFloating() {
        floating.toggle()
        window.level = floating ? .floating : .normal
        floatingItem.state = floating ? .on : .off
        defaults.set(floating, forKey: "floating")
    }

    @objc private func selectOpacity(_ sender: NSMenuItem) {
        opacity = Double(sender.tag) / 100
        window.alphaValue = CGFloat(opacity)
        defaults.set(opacity, forKey: "opacity")
        refreshOpacityMenu()
    }

    private func refreshOpacityMenu() {
        let percent = Int((opacity * 100).rounded())
        opacityItem.title = "불투명도 (\(percent)%)"
        for item in opacityOptions {
            item.state = item.tag == percent ? .on : .off
        }
    }

    private func showWindow() {
        if window.isMiniaturized { window.deminiaturize(nil) }
        NSApp.unhide(nil)
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        visibilityItem?.title = "창 숨기기"
    }

    private func hideWindow() {
        window.orderOut(nil)
        if NSApp.isActive { NSApp.hide(nil) }
        visibilityItem?.title = "창 표시"
    }

    @objc func toggleWindow() {
        if window.isVisible && !window.isMiniaturized && !NSApp.isHidden { hideWindow() }
        else { showWindow() }
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        hideWindow()
        return false
    }

    @objc private func newGame() {
        if !game.isOver && game.score > 0 {
            let alert = NSAlert()
            alert.messageText = "새 게임을 시작할까요?"
            alert.informativeText = "현재 게임은 초기화되며 최고 블록과 최고 누적 점수는 유지됩니다."
            alert.addButton(withTitle: "새 게임")
            alert.addButton(withTitle: "취소")
            guard alert.runModal() == .alertFirstButtonReturn else { return }
        }
        resetGame()
    }

    private func resetGame() {
        best = max(best, game.score)
        bestTile = max(bestTile, game.maxTile)
        game = Game.fresh()
        bestTile = max(bestTile, game.maxTile)
        render()
        save()
    }

    private func move(_ direction: Direction) {
        guard game.move(direction) else { return }
        best = max(best, game.score)
        bestTile = max(bestTile, game.maxTile)
        render()
        save()
    }

    private func save() {
        if let data = try? JSONEncoder().encode(game) { defaults.set(data, forKey: "game") }
        defaults.set(best, forKey: "best")
        defaults.set(bestTile, forKey: "bestTile")
    }

    // Fit the complete decimal value, allowing for NSTextField's horizontal padding.
    // Measure the actual glyphs instead of abbreviating or truncating large tiles.
    private func fittedTileFont(for text: String, width: CGFloat) -> NSFont {
        let available = max(1, width - 6)
        let base = NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .medium)
        let measured = (text as NSString).size(withAttributes: [.font: base]).width
        guard measured > available else { return base }
        let fittedSize = max(1, floor(13 * available / measured * 2) / 2)
        return .monospacedDigitSystemFont(ofSize: fittedSize, weight: .medium)
    }

    private func render() {
        let suffix = game.isOver ? " · END" : game.reached2048 ? " · ✓" : ""
        scoreLabel.stringValue = "\(game.score)\(suffix)"
        bestItem?.title = "최고 누적 점수: \(best)"
        bestTileItem?.title = "역대 최고 블록: \(bestTile)"
        currentTileItem?.title = "현재 최대 블록: \(game.maxTile)"

        // One muted neutral palette: identify tiles by their numbers, not color.
        for (i, tile) in tiles.enumerated() {
            let value = game.cells[i]
            let rank = value > 0 ? Int.bitWidth - 1 - value.leadingZeroBitCount : 0
            let shade: CGFloat = value == 0 ? 0.13 : 0.17 + CGFloat(min(rank, 11)) * 0.008
            tile.superview?.layer?.backgroundColor = gray(shade).cgColor
            tile.stringValue = value == 0 ? "" : String(value)
            tile.textColor = gray(0.68)
            tile.font = fittedTileFont(for: tile.stringValue, width: tile.bounds.width)
            tile.setAccessibilityLabel(value == 0 ? "빈 칸" : "\(value)")
        }
    }

    @objc private func quitApp() { NSApp.terminate(nil) }

    func applicationWillTerminate(_ notification: Notification) {
        save()
        if let hotKey = hotKey { UnregisterEventHotKey(hotKey) }
        if let eventHandler = eventHandler { RemoveEventHandler(eventHandler) }
    }
}

let app = NSApplication.shared
let controller = Controller()
app.setActivationPolicy(.accessory)
app.delegate = controller
app.run()
