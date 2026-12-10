import AppKit
import Carbon

final class GameWindow: NSWindow {
    var onMove: ((Direction) -> Void)?
    override func sendEvent(_ event: NSEvent) {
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
    private var window: GameWindow!
    private var tiles: [NSTextField] = []
    private var scoreLabel: NSTextField!
    private var bestLabel: NSTextField!
    private var stateLabel: NSTextField!
    private var opacityLabel: NSTextField!
    private var opacitySlider: NSSlider!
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
        floating = defaults.object(forKey: "floating") == nil || defaults.bool(forKey: "floating")
        makeWindow()
        makeStatusMenu()
        hotKeyOK = registerHotKey()
        render()
        showWindow()
        if !hotKeyOK {
            let alert = NSAlert()
            alert.messageText = "⌘ + 2 단축키를 등록하지 못했습니다."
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

    private func makeWindow() {
        window = GameWindow(contentRect: NSRect(x: 0, y: 0, width: 272, height: 365),
                            styleMask: [.titled, .closable, .miniaturizable],
                            backing: .buffered, defer: false)
        window.title = "2048"
        window.isReleasedWhenClosed = false
        window.isMovableByWindowBackground = true
        window.delegate = self
        window.level = floating ? .floating : .normal
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        window.onMove = { [weak self] in self?.move($0) }
        window.center()
        window.setFrameAutosaveName("2048-main-window")

        scoreLabel = label("", size: 14, bold: true)
        bestLabel = label("", size: 14, bold: true)
        bestLabel.alignment = .right
        stateLabel = label("", size: 11)
        stateLabel.textColor = .secondaryLabelColor
        place(scoreLabel, 12, 337, 124, 20)
        place(bestLabel, 136, 337, 124, 20)
        place(stateLabel, 12, 316, 248, 16)

        for i in 0..<16 {
            let tile = label("", size: 23, bold: true)
            tile.alignment = .center
            tile.maximumNumberOfLines = 1
            let box = NSView()
            box.wantsLayer = true
            box.layer?.cornerRadius = 6
            tile.frame = NSRect(x: 1, y: 15, width: 57, height: 29)
            box.addSubview(tile)
            place(box, CGFloat(12 + (i % 4) * 63),
                  CGFloat(64 + (3 - i / 4) * 63), 59, 59)
            tiles.append(tile)
        }

        let savedOpacity = defaults.object(forKey: "opacity") == nil ? 0.65 : defaults.double(forKey: "opacity")
        opacitySlider = NSSlider(value: min(1, max(0.15, savedOpacity)), minValue: 0.15,
                                 maxValue: 1, target: self, action: #selector(changeOpacity))
        opacitySlider.isContinuous = true
        opacitySlider.setAccessibilityLabel("창 불투명도")
        opacityLabel = label("", size: 11)
        place(opacityLabel, 12, 35, 83, 17)
        place(opacitySlider, 96, 33, 164, 21)
        changeOpacity()

        let newButton = NSButton(title: "새 게임", target: self, action: #selector(newGame))
        newButton.bezelStyle = .rounded
        place(newButton, 9, 5, 83, 26)
        let hint = label("↑ ↓ ← → / WASD · ⌘2", size: 11)
        hint.alignment = .right
        hint.textColor = .secondaryLabelColor
        place(hint, 91, 10, 169, 17)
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
        let resetOpacity = NSMenuItem(title: "불투명도 100%", action: #selector(restoreOpacity), keyEquivalent: "")
        resetOpacity.target = self
        menu.addItem(resetOpacity)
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
        let registered = RegisterEventHotKey(UInt32(kVK_ANSI_2), UInt32(cmdKey), identifier,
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

    @objc private func restoreOpacity() {
        opacitySlider.doubleValue = 1
        changeOpacity()
    }

    @objc private func changeOpacity() {
        let opacity = opacitySlider.doubleValue
        window.alphaValue = CGFloat(opacity)
        opacityLabel.stringValue = "불투명도 \(Int((opacity * 100).rounded()))%"
        defaults.set(opacity, forKey: "opacity")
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
            alert.informativeText = "현재 게임은 초기화되며 최고 점수는 유지됩니다."
            alert.addButton(withTitle: "새 게임")
            alert.addButton(withTitle: "취소")
            guard alert.runModal() == .alertFirstButtonReturn else { return }
        }
        game = Game.fresh()
        render()
        save()
    }

    private func move(_ direction: Direction) {
        guard game.move(direction) else { return }
        best = max(best, game.score)
        render()
        save()
    }

    private func save() {
        if let data = try? JSONEncoder().encode(game) { defaults.set(data, forKey: "game") }
        defaults.set(best, forKey: "best")
    }

    private func render() {
        scoreLabel.stringValue = "점수 \(game.score)"
        bestLabel.stringValue = "최고 \(best)"
        if game.isOver { stateLabel.stringValue = "게임 오버 · 새 게임을 시작하세요" }
        else if game.reached2048 { stateLabel.stringValue = "2048 달성! 계속 플레이할 수 있어요" }
        else { stateLabel.stringValue = "같은 숫자를 합쳐 2048을 만드세요" }

        let palette: [Int: UInt32] = [0: 0xCDC1B4, 2: 0xEEE4DA, 4: 0xEDE0C8,
            8: 0xF2B179, 16: 0xF59563, 32: 0xF67C5F, 64: 0xF65E3B,
            128: 0xEDCF72, 256: 0xEDCC61, 512: 0xEDC850, 1024: 0xEDC53F, 2048: 0xEDC22E]
        for (i, tile) in tiles.enumerated() {
            let value = game.cells[i]
            let rgb = palette[value] ?? 0x3C3A32
            let color = NSColor(srgbRed: CGFloat((rgb >> 16) & 255) / 255,
                                green: CGFloat((rgb >> 8) & 255) / 255,
                                blue: CGFloat(rgb & 255) / 255, alpha: 1)
            tile.superview?.layer?.backgroundColor = color.cgColor
            tile.stringValue = value == 0 ? "" : String(value)
            tile.textColor = value <= 4 ? NSColor(srgbRed: 0.27, green: 0.24, blue: 0.21, alpha: 1) : .white
            tile.font = .monospacedDigitSystemFont(ofSize: value >= 10000 ? 14 : value >= 1000 ? 18 : 23, weight: .bold)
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
