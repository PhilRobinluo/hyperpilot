import AppKit
import ApplicationServices
import Foundation
import HyperPilotCore

private let syntheticMarker: Int64 = 0x4859504552504C54

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private let store = ConfigStore()
    private var config = HyperPilotConfig()
    private var resolver = BindingResolver(config: HyperPilotConfig())
    private var eventService: EventTapService?
    private var isRunning = false
    private var lastStatus = "未启动"

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        setupStatusItem()
        loadConfig()
        if config.enabled {
            start()
        } else {
            updateMenu(status: "配置中已禁用")
        }
    }

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.title = "HP"
        updateMenu(status: lastStatus)
    }

    private func updateMenu(status: String) {
        lastStatus = status
        appendStatusLog(status)
        let menu = NSMenu()
        let state = isRunning ? "运行中" : "已停止"
        menu.addItem(NSMenuItem(title: "HyperPilot \(state)", action: nil, keyEquivalent: ""))
        menu.addItem(NSMenuItem(title: "状态：\(status)", action: nil, keyEquivalent: ""))
        menu.addItem(.separator())

        let toggle = NSMenuItem(title: isRunning ? "停用快捷键" : "启用快捷键", action: #selector(toggleService), keyEquivalent: "")
        toggle.target = self
        menu.addItem(toggle)

        let reload = NSMenuItem(title: "重载配置", action: #selector(reloadConfig), keyEquivalent: "r")
        reload.target = self
        menu.addItem(reload)

        let openConfig = NSMenuItem(title: "打开配置文件", action: #selector(openConfigFile), keyEquivalent: "o")
        openConfig.target = self
        menu.addItem(openConfig)

        let revealConfig = NSMenuItem(title: "在 Finder 显示配置", action: #selector(revealConfigFile), keyEquivalent: "")
        revealConfig.target = self
        menu.addItem(revealConfig)

        menu.addItem(.separator())
        let permission = NSMenuItem(title: "请求辅助功能权限", action: #selector(requestAccessibilityPermission), keyEquivalent: "")
        permission.target = self
        menu.addItem(permission)

        menu.addItem(.separator())
        let quit = NSMenuItem(title: "退出", action: #selector(quit), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)

        statusItem.menu = menu
        statusItem.button?.title = isRunning ? "HP●" : "HP"
    }

    private func appendStatusLog(_ message: String) {
        let directory = ConfigStore.defaultConfigURL().deletingLastPathComponent()
        let logURL = directory.appendingPathComponent("status.log")
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let timestamp = ISO8601DateFormatter().string(from: Date())
        let line = "[\(timestamp)] \(message)\n"
        if let data = line.data(using: .utf8) {
            if FileManager.default.fileExists(atPath: logURL.path),
               let handle = try? FileHandle(forWritingTo: logURL) {
                _ = try? handle.seekToEnd()
                _ = try? handle.write(contentsOf: data)
                try? handle.close()
            } else {
                try? data.write(to: logURL, options: [.atomic])
            }
        }
    }

    private func loadConfig() {
        do {
            config = try store.loadOrCreateDefault()
            resolver = BindingResolver(config: config)
            updateMenu(status: "配置已载入：\(config.bindings.count) 条")
        } catch {
            updateMenu(status: "配置错误：\(error.localizedDescription)")
        }
    }

    private func start() {
        eventService?.stop()
        logPermissionState(prefix: "权限预检")
        eventService = EventTapService(config: config, resolver: resolver) { [weak self] message in
            DispatchQueue.main.async {
                self?.updateMenu(status: message)
            }
        }
        do {
            try eventService?.start()
            isRunning = true
            updateMenu(status: "监听已启动")
        } catch {
            isRunning = false
            promptForAccessibilityPermission()
            updateMenu(status: "监听失败：\(error.localizedDescription)")
        }
    }

    private func stop() {
        eventService?.stop()
        eventService = nil
        isRunning = false
        updateMenu(status: "已停用")
    }

    @objc private func toggleService() {
        isRunning ? stop() : start()
    }

    @objc private func reloadConfig() {
        let wasRunning = isRunning
        if wasRunning {
            stop()
        }
        loadConfig()
        if wasRunning || config.enabled {
            start()
        }
    }

    @objc private func openConfigFile() {
        do {
            _ = try store.loadOrCreateDefault()
            NSWorkspace.shared.open(store.configURL)
            updateMenu(status: "已打开配置")
        } catch {
            updateMenu(status: "打开配置失败：\(error.localizedDescription)")
        }
    }

    @objc private func revealConfigFile() {
        NSWorkspace.shared.activateFileViewerSelecting([store.configURL])
    }

    @objc private func requestAccessibilityPermission() {
        let trusted = promptForAccessibilityPermission()
        updateMenu(status: trusted ? "已有辅助功能权限" : "已弹出权限请求")
    }

    @discardableResult
    private func promptForAccessibilityPermission() -> Bool {
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        let trusted = AXIsProcessTrustedWithOptions(options)
        let listenTrusted = CGPreflightListenEventAccess()
        if !listenTrusted {
            _ = CGRequestListenEventAccess()
        }
        if !trusted {
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent")!)
            }
        }
        appendStatusLog("权限请求：Accessibility=\(trusted ? "已允许" : "未允许") InputMonitoring=\(listenTrusted ? "已允许" : "未允许")")
        return trusted
    }

    private func logPermissionState(prefix: String) {
        let ax = AXIsProcessTrusted()
        let listen = CGPreflightListenEventAccess()
        appendStatusLog("\(prefix)：Accessibility=\(ax ? "已允许" : "未允许") InputMonitoring=\(listen ? "已允许" : "未允许")")
    }

    @objc private func quit() {
        stop()
        NSApp.terminate(nil)
    }
}

enum EventTapError: LocalizedError {
    case cannotCreateTap

    var errorDescription: String? {
        switch self {
        case .cannotCreateTap:
            return "无法创建键盘监听，请授予辅助功能/Input Monitoring 权限"
        }
    }
}

final class EventTapService {
    private let config: HyperPilotConfig
    private let resolver: BindingResolver
    private let status: (String) -> Void
    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var hyperActive = false
    private let hyperKeyCode: Int64

    init(config: HyperPilotConfig, resolver: BindingResolver, status: @escaping (String) -> Void) {
        self.config = config
        self.resolver = resolver
        self.status = status
        hyperKeyCode = KeyMapping.keyCode(for: config.hyperKey) ?? KeyMapping.keyCode(for: "caps_lock")!
    }

    func start() throws {
        let mask =
            (1 << CGEventType.keyDown.rawValue) |
            (1 << CGEventType.keyUp.rawValue) |
            (1 << CGEventType.flagsChanged.rawValue)

        let refcon = UnsafeMutableRawPointer(Unmanaged.passUnretained(self).toOpaque())
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: CGEventMask(mask),
            callback: eventTapCallback,
            userInfo: refcon
        ) else {
            throw EventTapError.cannotCreateTap
        }

        eventTap = tap
        runLoopSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        if let runLoopSource {
            CFRunLoopAddSource(CFRunLoopGetMain(), runLoopSource, .commonModes)
        }
        CGEvent.tapEnable(tap: tap, enable: true)
    }

    func stop() {
        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
        }
        if let runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), runLoopSource, .commonModes)
        }
        runLoopSource = nil
        eventTap = nil
        hyperActive = false
    }

    fileprivate func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if event.getIntegerValueField(.eventSourceUserData) == syntheticMarker {
            return Unmanaged.passRetained(event)
        }
        guard config.enabled else {
            return Unmanaged.passRetained(event)
        }

        let keyCode = event.getIntegerValueField(.keyboardEventKeycode)

        if keyCode == hyperKeyCode {
            return handleHyperKey(type: type, event: event)
        }

        guard type == .keyDown else {
            return Unmanaged.passRetained(event)
        }

        guard let keyName = KeyMapping.keyCodesByName.first(where: { $0.value == keyCode })?.key else {
            return Unmanaged.passRetained(event)
        }

        var modifiers = modifierNames(from: event.flags)
        if hyperActive {
            modifiers.insert("hyper")
        }
        let combo = TriggerCombo(modifiers: modifiers, key: keyName)
        guard let action = resolver.action(for: combo) else {
            return Unmanaged.passRetained(event)
        }

        perform(action)
        status("执行：\(comboLabel(combo))")
        return nil
    }

    private func handleHyperKey(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        switch config.hyperMode {
        case .toggle:
            if type == .flagsChanged || type == .keyDown {
                hyperActive.toggle()
                status(hyperActive ? "Hyper 开启" : "Hyper 关闭")
                return nil
            }
        case .hold:
            if type == .keyDown || type == .flagsChanged {
                hyperActive = true
                status("Hyper 按下")
                return nil
            }
            if type == .keyUp {
                hyperActive = false
                status("Hyper 松开")
                return nil
            }
        }
        return Unmanaged.passRetained(event)
    }

    private func modifierNames(from flags: CGEventFlags) -> Set<String> {
        var names = Set<String>()
        if flags.contains(.maskCommand) { names.insert("command") }
        if flags.contains(.maskControl) { names.insert("control") }
        if flags.contains(.maskAlternate) { names.insert("option") }
        if flags.contains(.maskShift) { names.insert("shift") }
        return names
    }

    private func comboLabel(_ combo: TriggerCombo) -> String {
        let mods = combo.modifiers.sorted().joined(separator: "+")
        return mods.isEmpty ? combo.key : "\(mods)+\(combo.key)"
    }

    private func perform(_ action: PilotAction) {
        switch action {
        case .key(let keyAction):
            postKey(action: keyAction)
        case .mouseMove(let mouseAction):
            moveMouse(action: mouseAction)
        case .mouseClick(let clickAction):
            clickMouse(action: clickAction)
        case .openApp(let appAction):
            openApp(action: appAction)
        }
    }

    private func postKey(action: KeyAction) {
        guard let keyCode = KeyMapping.keyCode(for: action.key) else {
            status("未知按键：\(action.key)")
            return
        }
        let flags = cgFlags(for: action.modifiers)
        let source = CGEventSource(stateID: .hidSystemState)
        let down = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(keyCode), keyDown: true)
        let up = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(keyCode), keyDown: false)
        down?.flags = flags
        up?.flags = flags
        down?.setIntegerValueField(.eventSourceUserData, value: syntheticMarker)
        up?.setIntegerValueField(.eventSourceUserData, value: syntheticMarker)
        down?.post(tap: .cghidEventTap)
        up?.post(tap: .cghidEventTap)
    }

    private func cgFlags(for modifiers: [String]) -> CGEventFlags {
        var flags = CGEventFlags()
        let normalized = modifiers.map(\.normalizedKeyName)
        if normalized.contains("command") { flags.insert(.maskCommand) }
        if normalized.contains("control") { flags.insert(.maskControl) }
        if normalized.contains("option") { flags.insert(.maskAlternate) }
        if normalized.contains("shift") { flags.insert(.maskShift) }
        return flags
    }

    private func moveMouse(action: MouseMoveAction) {
        guard let current = CGEvent(source: nil)?.location else {
            return
        }
        let next = CGPoint(x: current.x + CGFloat(action.x), y: current.y + CGFloat(action.y))
        let event = CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: next, mouseButton: .left)
        event?.setIntegerValueField(.eventSourceUserData, value: syntheticMarker)
        event?.post(tap: .cghidEventTap)
    }

    private func clickMouse(action: MouseClickAction) {
        guard let current = CGEvent(source: nil)?.location else {
            return
        }
        let button: CGMouseButton = action.button.normalizedKeyName == "right" ? .right : .left
        let downType: CGEventType = button == .right ? .rightMouseDown : .leftMouseDown
        let upType: CGEventType = button == .right ? .rightMouseUp : .leftMouseUp
        let down = CGEvent(mouseEventSource: nil, mouseType: downType, mouseCursorPosition: current, mouseButton: button)
        let up = CGEvent(mouseEventSource: nil, mouseType: upType, mouseCursorPosition: current, mouseButton: button)
        down?.setIntegerValueField(.eventSourceUserData, value: syntheticMarker)
        up?.setIntegerValueField(.eventSourceUserData, value: syntheticMarker)
        down?.post(tap: .cghidEventTap)
        up?.post(tap: .cghidEventTap)
    }

    private func openApp(action: OpenAppAction) {
        if let bundleIdentifier = action.bundleIdentifier,
           let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier) {
            NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
            return
        }
        if let path = action.path {
            NSWorkspace.shared.open(URL(fileURLWithPath: path))
        }
    }
}

private func eventTapCallback(
    proxy: CGEventTapProxy,
    type: CGEventType,
    event: CGEvent,
    refcon: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    guard let refcon else {
        return Unmanaged.passRetained(event)
    }
    let service = Unmanaged<EventTapService>.fromOpaque(refcon).takeUnretainedValue()
    return service.handle(type: type, event: event)
}

private func runSmokeTestAndExit() -> Never {
    do {
        let loaded = try ConfigStore().loadOrCreateDefault()
        let data = try JSONEncoder.hyperPilot.encode(loaded)
        print("HyperPilot smoke ok: bindings=\(loaded.bindings.count), configBytes=\(data.count)")
        Foundation.exit(0)
    } catch {
        fputs("HyperPilot smoke failed: \(error)\n", stderr)
        Foundation.exit(1)
    }
}

if CommandLine.arguments.contains("--smoke-test") {
    runSmokeTestAndExit()
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
