import AppKit
import ApplicationServices
import Foundation
import HyperPilotCore

private let syntheticMarker: Int64 = 0x4859504552504C54
private let hyperPilotHomeURL = URL(string: "https://luolaoshi.club/hyperpilot")!

private func statusLogURL() -> URL {
    ConfigStore.defaultConfigURL()
        .deletingLastPathComponent()
        .appendingPathComponent("status.log")
}

private func appendStatusLogLine(_ message: String) {
    let directory = ConfigStore.defaultConfigURL().deletingLastPathComponent()
    let logURL = statusLogURL()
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

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private let store = ConfigStore()
    private var config = HyperPilotConfig()
    private var resolver = BindingResolver(config: HyperPilotConfig())
    private var eventService: EventTapService?
    private var configEditor: ConfigEditorWindowController?
    private var isRunning = false
    private var lastStatus = "未启动"

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        setupStatusItem()
        if loadConfig() {
            if config.enabled {
                start()
            } else {
                updateMenu(status: "配置中已禁用")
            }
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
        menu.autoenablesItems = false
        let state = isRunning ? "运行中" : "已停止"
        menu.addItem(disabledMenuItem(title: "HyperPilot \(state)"))
        menu.addItem(disabledMenuItem(title: "状态：\(status)"))
        menu.addItem(.separator())

        menu.addItem(actionMenuItem(title: isRunning ? "停用快捷键" : "启用快捷键", action: #selector(toggleService)))
        menu.addItem(actionMenuItem(title: "重载配置", action: #selector(reloadConfig), keyEquivalent: "r"))
        menu.addItem(actionMenuItem(title: "打开配置面板", action: #selector(openConfigPanel), keyEquivalent: ","))

        menu.addItem(.separator())
        menu.addItem(actionMenuItem(title: "打开配置文件", action: #selector(openConfigFile), keyEquivalent: "o"))
        menu.addItem(actionMenuItem(title: "打开状态日志", action: #selector(openStatusLog), keyEquivalent: "l"))
        menu.addItem(actionMenuItem(title: "复制诊断信息", action: #selector(copyDiagnostics), keyEquivalent: "d"))
        menu.addItem(shortcutGuideMenuItem())

        menu.addItem(.separator())
        menu.addItem(actionMenuItem(title: "在 Finder 显示配置", action: #selector(revealConfigFile)))
        menu.addItem(actionMenuItem(title: "打开 Karabiner-Elements", action: #selector(openKarabinerElements)))
        menu.addItem(actionMenuItem(title: "打开项目主页", action: #selector(openHomePage)))
        menu.addItem(permissionMenuItem())

        menu.addItem(.separator())
        menu.addItem(actionMenuItem(title: "退出", action: #selector(quit), keyEquivalent: "q"))

        statusItem.menu = menu
        statusItem.button?.title = isRunning ? "HP●" : "HP"
    }

    private func actionMenuItem(title: String, action: Selector, keyEquivalent: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: keyEquivalent)
        item.target = self
        item.isEnabled = true
        return item
    }

    private func disabledMenuItem(title: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        return item
    }

    private func shortcutGuideMenuItem() -> NSMenuItem {
        let item = NSMenuItem(title: "快捷键速查", action: nil, keyEquivalent: "")
        item.submenu = shortcutGuideMenu()
        item.isEnabled = true
        return item
    }

    private func shortcutGuideMenu() -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        let bindings = Array(config.bindings.prefix(24))

        if bindings.isEmpty {
            menu.addItem(disabledMenuItem(title: "暂无快捷键"))
            return menu
        }

        for binding in bindings {
            let title = "\(displayTrigger(binding.trigger))  ->  \(binding.description ?? actionSummary(binding.action))"
            menu.addItem(disabledMenuItem(title: title))
        }

        if config.bindings.count > bindings.count {
            menu.addItem(.separator())
            menu.addItem(disabledMenuItem(title: "还有 \(config.bindings.count - bindings.count) 条，打开配置文件查看"))
        }
        return menu
    }

    private func permissionMenuItem() -> NSMenuItem {
        let item = NSMenuItem(title: "系统权限", action: nil, keyEquivalent: "")
        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.addItem(disabledMenuItem(title: permissionSummary()))
        menu.addItem(.separator())
        menu.addItem(actionMenuItem(title: "请求辅助功能权限", action: #selector(requestAccessibilityPermission)))
        menu.addItem(actionMenuItem(title: "打开辅助功能设置", action: #selector(openAccessibilitySettings)))
        menu.addItem(actionMenuItem(title: "打开输入监控设置", action: #selector(openInputMonitoringSettings)))
        item.submenu = menu
        item.isEnabled = true
        return item
    }

    private func appendStatusLog(_ message: String) {
        appendStatusLogLine(message)
    }

    @discardableResult
    private func loadConfig() -> Bool {
        do {
            config = try store.loadOrCreateDefault()
            resolver = BindingResolver(config: config)
            updateMenu(status: "配置已载入：\(config.bindings.count) 条")
            return true
        } catch {
            updateMenu(status: "配置错误：\(error.localizedDescription)")
            return false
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
        if isRunning {
            do {
                try setConfigEnabled(false)
                stop()
                updateMenu(status: "已停用并保存")
            } catch {
                stop()
                updateMenu(status: "已临时停用，保存失败：\(error.localizedDescription)")
            }
            return
        }

        do {
            try setConfigEnabled(true)
            start()
        } catch {
            updateMenu(status: "启用失败：无法保存配置：\(error.localizedDescription)")
        }
    }

    @objc private func reloadConfig() {
        let wasRunning = isRunning
        if wasRunning {
            stop()
        }
        guard loadConfig() else {
            return
        }
        if config.enabled {
            start()
        } else {
            updateMenu(status: "配置中已禁用")
        }
    }

    private func setConfigEnabled(_ enabled: Bool) throws {
        config = try store.updateEnabled(enabled)
        resolver = BindingResolver(config: config)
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

    @objc private func openConfigPanel() {
        if configEditor == nil {
            configEditor = ConfigEditorWindowController(store: store) { [weak self] in
                self?.reloadConfig()
            }
        }
        configEditor?.showWindow(nil)
        configEditor?.window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        updateMenu(status: "已打开配置面板")
    }

    @objc private func revealConfigFile() {
        NSWorkspace.shared.activateFileViewerSelecting([store.configURL])
    }

    @objc private func openStatusLog() {
        ensureStatusLogFile()
        NSWorkspace.shared.open(statusLogURL())
        updateMenu(status: "已打开状态日志")
    }

    @objc private func copyDiagnostics() {
        let diagnostics = [
            "HyperPilot 诊断信息",
            "服务状态：\(isRunning ? "运行中" : "已停止")",
            "最近状态：\(lastStatus)",
            "配置文件：\(store.configURL.path)",
            "状态日志：\(statusLogURL().path)",
            "配置启用：\(config.enabled ? "是" : "否")",
            "绑定数量：\(config.bindings.count)",
            "权限状态：\(permissionSummary())",
            "",
            "最近日志：",
            tailStatusLog(maxLines: 40)
        ].joined(separator: "\n")

        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(diagnostics, forType: .string)
        updateMenu(status: "诊断信息已复制")
    }

    @objc private func openKarabinerElements() {
        let bundleIdentifiers = [
            "org.pqrs.Karabiner-Elements.Settings",
            "org.pqrs.Karabiner-Elements"
        ]
        for bundleIdentifier in bundleIdentifiers {
            if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier) {
                NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
                updateMenu(status: "已打开 Karabiner-Elements")
                return
            }
        }

        let appURL = URL(fileURLWithPath: "/Applications/Karabiner-Elements.app")
        if FileManager.default.fileExists(atPath: appURL.path) {
            NSWorkspace.shared.open(appURL)
            updateMenu(status: "已打开 Karabiner-Elements")
        } else {
            updateMenu(status: "未找到 Karabiner-Elements")
        }
    }

    @objc private func openHomePage() {
        NSWorkspace.shared.open(hyperPilotHomeURL)
        updateMenu(status: "已打开项目主页")
    }

    @objc private func openAccessibilitySettings() {
        openPrivacySettings(anchor: "Privacy_Accessibility")
        updateMenu(status: "已打开辅助功能设置")
    }

    @objc private func openInputMonitoringSettings() {
        openPrivacySettings(anchor: "Privacy_ListenEvent")
        updateMenu(status: "已打开输入监控设置")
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
        let postTrusted = CGPreflightPostEventAccess()
        if !listenTrusted {
            _ = CGRequestListenEventAccess()
        }
        if !postTrusted {
            _ = CGRequestPostEventAccess()
        }
        if !trusted {
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent")!)
            }
        }
        appendStatusLog("权限请求：Accessibility=\(trusted ? "已允许" : "未允许") InputMonitoring=\(listenTrusted ? "已允许" : "未允许") PostEvent=\(postTrusted ? "已允许" : "未允许")")
        return trusted
    }

    private func logPermissionState(prefix: String) {
        let ax = AXIsProcessTrusted()
        let listen = CGPreflightListenEventAccess()
        let post = CGPreflightPostEventAccess()
        appendStatusLog("\(prefix)：Accessibility=\(ax ? "已允许" : "未允许") InputMonitoring=\(listen ? "已允许" : "未允许") PostEvent=\(post ? "已允许" : "未允许")")
    }

    private func openPrivacySettings(anchor: String) {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(anchor)") {
            NSWorkspace.shared.open(url)
        }
    }

    private func ensureStatusLogFile() {
        let url = statusLogURL()
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        if !FileManager.default.fileExists(atPath: url.path) {
            try? Data().write(to: url, options: [.atomic])
        }
    }

    private func tailStatusLog(maxLines: Int) -> String {
        ensureStatusLogFile()
        guard let text = try? String(contentsOf: statusLogURL(), encoding: .utf8),
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return "暂无日志"
        }
        return text
            .split(separator: "\n", omittingEmptySubsequences: false)
            .suffix(maxLines)
            .joined(separator: "\n")
    }

    private func permissionSummary() -> String {
        let ax = AXIsProcessTrusted()
        let listen = CGPreflightListenEventAccess()
        let post = CGPreflightPostEventAccess()
        return "Accessibility=\(ax ? "已允许" : "未允许") InputMonitoring=\(listen ? "已允许" : "未允许") PostEvent=\(post ? "已允许" : "未允许")"
    }

    private func displayTrigger(_ raw: String) -> String {
        guard let combo = TriggerParser.parse(raw) else {
            return raw
        }

        let order = ["hyper", "command", "control", "option", "shift"]
        let modifiers = order
            .filter { combo.modifiers.contains($0) }
            .map(displayModifier)
        let remaining = combo.modifiers
            .subtracting(order)
            .sorted()
            .map(displayModifier)
        return (modifiers + remaining + [displayKey(combo.key)]).joined(separator: "+")
    }

    private func displayModifier(_ modifier: String) -> String {
        switch modifier.normalizedKeyName {
        case "hyper": return "Hyper"
        case "command": return "Command"
        case "control": return "Control"
        case "option": return "Option"
        case "shift": return "Shift"
        default: return modifier
        }
    }

    private func displayKey(_ key: String) -> String {
        switch key.normalizedKeyName {
        case "left_arrow": return "Left"
        case "right_arrow": return "Right"
        case "up_arrow": return "Up"
        case "down_arrow": return "Down"
        case "return", "return_or_enter": return "Return"
        case "space", "spacebar": return "Space"
        case "delete", "delete_or_backspace": return "Delete"
        case "semicolon": return ";"
        case "comma": return ","
        default: return key.uppercased()
        }
    }

    private func actionSummary(_ action: PilotAction) -> String {
        switch action {
        case .key(let action):
            let modifiers = action.modifiers.map(displayModifier)
            return (modifiers + [displayKey(action.key)]).joined(separator: "+")
        case .mouseMove(let action):
            return "Mouse move x=\(action.x) y=\(action.y)"
        case .mouseClick(let action):
            return "\(displayKey(action.button)) click"
        case .openApp(let action):
            return action.bundleIdentifier ?? action.path ?? "Open app"
        }
    }

    @objc private func quit() {
        stop()
        NSApp.terminate(nil)
    }
}

@MainActor
final class ConfigEditorWindowController: NSWindowController, NSTableViewDataSource {
    private let store: ConfigStore
    private let onSave: () -> Void
    private var config = HyperPilotConfig()
    private let enabledButton = NSButton(checkboxWithTitle: "启用快捷键", target: nil, action: nil)
    private let hyperKeyField = NSTextField(string: "none")
    private let hyperModePopup = NSPopUpButton()
    private let statusLabel = NSTextField(labelWithString: "")
    private let pathLabel = NSTextField(labelWithString: "")
    private let tableView = NSTableView()

    init(store: ConfigStore, onSave: @escaping () -> Void) {
        self.store = store
        self.onSave = onSave
        super.init(window: nil)
        setupWindow()
        reloadFromDisk()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupWindow() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 920, height: 580),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "HyperPilot 配置面板"
        window.center()
        self.window = window

        hyperModePopup.addItems(withTitles: HyperMode.allCases.map(\.rawValue))
        hyperKeyField.placeholderString = "none"
        hyperKeyField.widthAnchor.constraint(equalToConstant: 120).isActive = true
        statusLabel.textColor = .secondaryLabelColor
        pathLabel.textColor = .secondaryLabelColor
        pathLabel.lineBreakMode = .byTruncatingMiddle
        pathLabel.stringValue = store.configURL.path

        let topRow = NSStackView(views: [
            enabledButton,
            label("Hyper 键"),
            hyperKeyField,
            label("模式"),
            hyperModePopup
        ])
        topRow.orientation = .horizontal
        topRow.spacing = 10
        topRow.alignment = .centerY

        configureTable()
        let scrollView = NSScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = true
        scrollView.documentView = tableView

        let addButton = NSButton(title: "新增", target: self, action: #selector(addBinding))
        let deleteButton = NSButton(title: "删除", target: self, action: #selector(deleteSelectedBindings))
        let reloadButton = NSButton(title: "重载", target: self, action: #selector(reloadFromDisk))
        let saveButton = NSButton(title: "保存并重载", target: self, action: #selector(saveToDisk))
        saveButton.keyEquivalent = "\r"

        let buttons = NSStackView(views: [addButton, deleteButton, reloadButton, saveButton, statusLabel])
        buttons.orientation = .horizontal
        buttons.spacing = 8
        buttons.alignment = .centerY

        let root = NSStackView(views: [topRow, pathLabel, scrollView, buttons])
        root.orientation = .vertical
        root.spacing = 12
        root.edgeInsets = NSEdgeInsets(top: 16, left: 16, bottom: 16, right: 16)
        root.translatesAutoresizingMaskIntoConstraints = false

        if let contentView = window.contentView {
            contentView.addSubview(root)
            NSLayoutConstraint.activate([
                root.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
                root.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
                root.topAnchor.constraint(equalTo: contentView.topAnchor),
                root.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
                scrollView.heightAnchor.constraint(greaterThanOrEqualToConstant: 360)
            ])
        }
    }

    private func configureTable() {
        tableView.usesAlternatingRowBackgroundColors = true
        tableView.allowsMultipleSelection = true
        tableView.dataSource = self
        tableView.headerView = NSTableHeaderView()
        addColumn("trigger", title: "触发组合", width: 150)
        addColumn("action", title: "动作", width: 300)
        addColumn("description", title: "说明", width: 360)
    }

    private func addColumn(_ id: String, title: String, width: CGFloat) {
        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier(id))
        column.title = title
        column.width = width
        let cell = NSTextFieldCell()
        cell.isEditable = true
        cell.lineBreakMode = .byTruncatingTail
        column.dataCell = cell
        tableView.addTableColumn(column)
    }

    private func label(_ value: String) -> NSTextField {
        NSTextField(labelWithString: value)
    }

    @objc private func reloadFromDisk() {
        do {
            config = try store.loadOrCreateDefault()
            enabledButton.state = config.enabled ? .on : .off
            hyperKeyField.stringValue = config.hyperKey
            hyperModePopup.selectItem(withTitle: config.hyperMode.rawValue)
            tableView.reloadData()
            status("已重载 \(config.bindings.count) 条")
        } catch {
            showError("读取配置失败", error)
        }
    }

    @objc private func addBinding() {
        config.bindings.append(
            BindingRule(
                trigger: "hyper+new",
                action: .key(KeyAction(key: "right_arrow")),
                description: "New binding"
            )
        )
        tableView.reloadData()
        tableView.selectRowIndexes(IndexSet(integer: config.bindings.count - 1), byExtendingSelection: false)
        status("已新增一条绑定")
    }

    @objc private func deleteSelectedBindings() {
        let selected = tableView.selectedRowIndexes
        guard !selected.isEmpty else {
            status("请选择要删除的绑定")
            return
        }
        for row in selected.sorted(by: >) where row < config.bindings.count {
            config.bindings.remove(at: row)
        }
        tableView.reloadData()
        status("已删除 \(selected.count) 条，尚未保存")
    }

    @objc private func saveToDisk() {
        window?.makeFirstResponder(nil)
        config.enabled = enabledButton.state == .on
        config.hyperKey = hyperKeyField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        config.hyperMode = HyperMode(rawValue: hyperModePopup.titleOfSelectedItem ?? "") ?? .disabled
        do {
            try store.save(config)
            status("已保存并重载")
            onSave()
        } catch {
            showError("保存配置失败", error)
        }
    }

    func numberOfRows(in tableView: NSTableView) -> Int {
        config.bindings.count
    }

    func tableView(_ tableView: NSTableView, objectValueFor tableColumn: NSTableColumn?, row: Int) -> Any? {
        guard row < config.bindings.count else {
            return nil
        }
        let binding = config.bindings[row]
        switch tableColumn?.identifier.rawValue {
        case "trigger":
            return binding.trigger
        case "action":
            return actionText(binding.action)
        case "description":
            return binding.description ?? ""
        default:
            return nil
        }
    }

    func tableView(_ tableView: NSTableView, setObjectValue object: Any?, for tableColumn: NSTableColumn?, row: Int) {
        guard row < config.bindings.count else {
            return
        }
        let value = String(describing: object ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        switch tableColumn?.identifier.rawValue {
        case "trigger":
            config.bindings[row].trigger = value
        case "action":
            do {
                config.bindings[row].action = try parseActionText(value)
            } catch {
                status("动作格式错误，已保留原值")
                NSSound.beep()
                tableView.reloadData()
            }
        case "description":
            config.bindings[row].description = value.isEmpty ? nil : value
        default:
            break
        }
    }

    private func actionText(_ action: PilotAction) -> String {
        switch action {
        case .key(let keyAction):
            return (keyAction.modifiers + [keyAction.key]).joined(separator: "+")
        case .mouseMove(let mouseAction):
            return "mouse_move(\(mouseAction.x),\(mouseAction.y))"
        case .mouseClick(let clickAction):
            return "click(\(clickAction.button))"
        case .openApp(let appAction):
            if let bundleIdentifier = appAction.bundleIdentifier {
                return "open_app(\(bundleIdentifier))"
            }
            return "open_app(\(appAction.path ?? ""))"
        }
    }

    private func parseActionText(_ raw: String) throws -> PilotAction {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.hasPrefix("{") {
            let data = Data(value.utf8)
            return try JSONDecoder.hyperPilot.decode(PilotAction.self, from: data)
        }
        if value.hasPrefix("mouse_move("), value.hasSuffix(")") {
            let inner = value.dropFirst("mouse_move(".count).dropLast()
            let parts = inner.split(separator: ",").map { Int($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
            guard parts.count == 2, let x = parts[0], let y = parts[1] else {
                throw CocoaError(.formatting)
            }
            return .mouseMove(MouseMoveAction(x: x, y: y))
        }
        if value.hasPrefix("click("), value.hasSuffix(")") {
            let button = String(value.dropFirst("click(".count).dropLast())
            return .mouseClick(MouseClickAction(button: button))
        }
        let parts = value
            .split(separator: "+")
            .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines).normalizedKeyName }
            .filter { !$0.isEmpty }
        guard let key = parts.last else {
            throw CocoaError(.formatting)
        }
        return .key(KeyAction(key: key, modifiers: Array(parts.dropLast())))
    }

    private func status(_ message: String) {
        statusLabel.stringValue = message
    }

    private func showError(_ title: String, _ error: Error) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = error.localizedDescription
        alert.alertStyle = .warning
        alert.runModal()
        status(title)
    }

    func smokeSummary() -> String {
        "title=\(window?.title ?? "") rows=\(config.bindings.count) config=\(store.configURL.path)"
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
    private let shouldPerformActions: Bool
    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var hyperActive = false
    private let hyperKeyCode: Int64?

    init(
        config: HyperPilotConfig,
        resolver: BindingResolver,
        shouldPerformActions: Bool = true,
        status: @escaping (String) -> Void
    ) {
        self.config = config
        self.resolver = resolver
        self.status = status
        self.shouldPerformActions = shouldPerformActions
        hyperKeyCode = config.handlesDirectHyperKey ? KeyMapping.keyCode(for: config.hyperKey) : nil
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

        if let hyperKeyCode, keyCode == hyperKeyCode {
            return handleHyperKey(type: type, event: event)
        }

        guard type == .keyDown else {
            return Unmanaged.passRetained(event)
        }

        guard let keyName = KeyMapping.keyName(for: keyCode) else {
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

        if shouldPerformActions {
            perform(action)
        }
        status("执行：\(comboLabel(combo))")
        return nil
    }

    private func handleHyperKey(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        switch config.hyperMode {
        case .disabled:
            return Unmanaged.passRetained(event)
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

private func postUnmarkedHyperKey(_ keyName: String) {
    let source = CGEventSource(stateID: .hidSystemState)
    let flags: CGEventFlags = [.maskCommand, .maskControl, .maskAlternate, .maskShift]
    guard let keyCode = KeyMapping.keyCode(for: keyName) else {
        return
    }
    let down = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(keyCode), keyDown: true)
    let up = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(keyCode), keyDown: false)
    down?.flags = flags
    up?.flags = flags
    down?.post(tap: .cghidEventTap)
    usleep(80_000)
    up?.post(tap: .cghidEventTap)
}

private func runEventSelfTestAndExit() -> Never {
    appendStatusLogLine("自测：开始 Karabiner Hyper chord")
    let ax = AXIsProcessTrusted()
    let listen = CGPreflightListenEventAccess()
    let post = CGPreflightPostEventAccess()
    appendStatusLogLine("自测权限：Accessibility=\(ax ? "已允许" : "未允许") InputMonitoring=\(listen ? "已允许" : "未允许") PostEvent=\(post ? "已允许" : "未允许")")

    guard ax, listen, post else {
        fputs("HyperPilot event self-test failed: missing Accessibility/Input Monitoring/Post Event permission\n", stderr)
        Foundation.exit(2)
    }

    do {
        let loaded = try ConfigStore().loadOrCreateDefault()
        guard loaded.enabled else {
            fputs("HyperPilot event self-test failed: config.enabled is false\n", stderr)
            appendStatusLogLine("自测失败：配置中已禁用")
            Foundation.exit(2)
        }

        let expectedLabels = Set(loaded.bindings.compactMap { binding -> String? in
            guard let trigger = TriggerParser.parse(binding.trigger),
                  trigger.modifiers == ["hyper"] else {
                return nil
            }
            return "执行：command+control+option+shift+\(trigger.key)"
        })
        guard !expectedLabels.isEmpty else {
            fputs("HyperPilot event self-test failed: no hyper bindings configured\n", stderr)
            appendStatusLogLine("自测失败：没有 hyper 绑定")
            Foundation.exit(2)
        }

        var remaining = expectedLabels
        let service = EventTapService(config: loaded, resolver: BindingResolver(config: loaded), shouldPerformActions: false) { message in
            appendStatusLogLine("自测状态：\(message)")
            remaining.remove(message)
            if remaining.isEmpty {
                print("PASS: HyperPilot event self-test received Karabiner Hyper chord for \(expectedLabels.count) binding(s)")
                appendStatusLogLine("自测通过：Karabiner Hyper chord 覆盖 \(expectedLabels.count) 条绑定")
                Foundation.exit(0)
            }
        }
        try service.start()
        appendStatusLogLine("自测状态：监听已启动")

        let hyperKeys = loaded.bindings.compactMap { binding -> String? in
            guard let trigger = TriggerParser.parse(binding.trigger),
                  trigger.modifiers == ["hyper"] else {
                return nil
            }
            return trigger.key
        }
        for (index, key) in hyperKeys.enumerated() {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5 + (Double(index) * 0.12)) {
                postUnmarkedHyperKey(key)
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 6) {
            let missing = remaining.sorted().joined(separator: ", ")
            fputs("HyperPilot event self-test failed: missing \(remaining.count) execution(s): \(missing)\n", stderr)
            appendStatusLogLine("自测失败：未观察到 \(remaining.count) 条 Hyper chord 执行")
            Foundation.exit(1)
        }
        RunLoop.main.run()
        fatalError("RunLoop.main.run() returned unexpectedly")
    } catch {
        fputs("HyperPilot event self-test failed: \(error)\n", stderr)
        appendStatusLogLine("自测失败：\(error.localizedDescription)")
        Foundation.exit(1)
    }
}

@MainActor
private func runConfigPanelSmokeTestAndExit() -> Never {
    _ = NSApplication.shared
    let controller = ConfigEditorWindowController(store: ConfigStore()) {}
    print("HyperPilot config panel smoke ok: \(controller.smokeSummary())")
    Foundation.exit(0)
}

if CommandLine.arguments.contains("--smoke-test") {
    runSmokeTestAndExit()
}

if CommandLine.arguments.contains("--event-self-test") {
    runEventSelfTestAndExit()
}

if CommandLine.arguments.contains("--config-panel-smoke-test") {
    runConfigPanelSmokeTestAndExit()
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
