import Foundation

public struct HyperPilotConfig: Codable, Equatable, Sendable {
    public var enabled: Bool
    public var hyperKey: String
    public var hyperMode: HyperMode
    public var mouseStep: Int
    public var largeMouseStep: Int
    public var bindings: [BindingRule]

    public init(
        enabled: Bool = true,
        hyperKey: String = "none",
        hyperMode: HyperMode = .disabled,
        mouseStep: Int = 15,
        largeMouseStep: Int = 100,
        bindings: [BindingRule] = HyperPilotConfig.defaultBindings
    ) {
        self.enabled = enabled
        self.hyperKey = hyperKey
        self.hyperMode = hyperMode
        self.mouseStep = mouseStep
        self.largeMouseStep = largeMouseStep
        self.bindings = bindings
    }
}

public enum HyperMode: String, Codable, Equatable, CaseIterable, Sendable {
    case disabled
    case toggle
    case hold
}

public struct BindingRule: Codable, Equatable, Sendable {
    public var trigger: String
    public var action: PilotAction
    public var description: String?

    public init(trigger: String, action: PilotAction, description: String? = nil) {
        self.trigger = trigger
        self.action = action
        self.description = description
    }
}

public enum PilotAction: Codable, Equatable, Sendable {
    case key(KeyAction)
    case mouseMove(MouseMoveAction)
    case mouseClick(MouseClickAction)
    case openApp(OpenAppAction)

    enum CodingKeys: String, CodingKey {
        case type
        case key
        case modifiers
        case x
        case y
        case button
        case bundleIdentifier
        case path
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let type = try container.decode(String.self, forKey: .type)
        switch type {
        case "key":
            self = .key(
                KeyAction(
                    key: try container.decode(String.self, forKey: .key),
                    modifiers: try container.decodeIfPresent([String].self, forKey: .modifiers) ?? []
                )
            )
        case "mouse_move":
            self = .mouseMove(
                MouseMoveAction(
                    x: try container.decode(Int.self, forKey: .x),
                    y: try container.decode(Int.self, forKey: .y)
                )
            )
        case "mouse_click":
            self = .mouseClick(
                MouseClickAction(button: try container.decodeIfPresent(String.self, forKey: .button) ?? "left")
            )
        case "open_app":
            self = .openApp(
                OpenAppAction(
                    bundleIdentifier: try container.decodeIfPresent(String.self, forKey: .bundleIdentifier),
                    path: try container.decodeIfPresent(String.self, forKey: .path)
                )
            )
        default:
            throw DecodingError.dataCorruptedError(forKey: .type, in: container, debugDescription: "Unsupported action type: \(type)")
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .key(let action):
            try container.encode("key", forKey: .type)
            try container.encode(action.key, forKey: .key)
            if !action.modifiers.isEmpty {
                try container.encode(action.modifiers, forKey: .modifiers)
            }
        case .mouseMove(let action):
            try container.encode("mouse_move", forKey: .type)
            try container.encode(action.x, forKey: .x)
            try container.encode(action.y, forKey: .y)
        case .mouseClick(let action):
            try container.encode("mouse_click", forKey: .type)
            try container.encode(action.button, forKey: .button)
        case .openApp(let action):
            try container.encode("open_app", forKey: .type)
            try container.encodeIfPresent(action.bundleIdentifier, forKey: .bundleIdentifier)
            try container.encodeIfPresent(action.path, forKey: .path)
        }
    }
}

public struct KeyAction: Equatable, Sendable {
    public var key: String
    public var modifiers: [String]

    public init(key: String, modifiers: [String] = []) {
        self.key = key
        self.modifiers = modifiers
    }
}

public struct MouseMoveAction: Equatable, Sendable {
    public var x: Int
    public var y: Int

    public init(x: Int, y: Int) {
        self.x = x
        self.y = y
    }
}

public struct MouseClickAction: Equatable, Sendable {
    public var button: String

    public init(button: String = "left") {
        self.button = button
    }
}

public struct OpenAppAction: Equatable, Sendable {
    public var bundleIdentifier: String?
    public var path: String?

    public init(bundleIdentifier: String? = nil, path: String? = nil) {
        self.bundleIdentifier = bundleIdentifier
        self.path = path
    }
}

public extension HyperPilotConfig {
    var handlesDirectHyperKey: Bool {
        guard hyperMode != .disabled else {
            return false
        }
        return hyperKey.normalizedKeyName != "caps_lock"
    }

    static let defaultBindings: [BindingRule] = [
        BindingRule(trigger: "hyper+f", action: .key(KeyAction(key: "right_arrow")), description: "Move cursor right"),
        BindingRule(trigger: "hyper+s", action: .key(KeyAction(key: "left_arrow")), description: "Move cursor left"),
        BindingRule(trigger: "hyper+e", action: .key(KeyAction(key: "up_arrow")), description: "Move cursor up"),
        BindingRule(trigger: "hyper+d", action: .key(KeyAction(key: "down_arrow")), description: "Move cursor down"),
        BindingRule(trigger: "hyper+space", action: .key(KeyAction(key: "return")), description: "Return"),
        BindingRule(trigger: "hyper+r", action: .key(KeyAction(key: "delete")), description: "Delete"),
        BindingRule(trigger: "hyper+j", action: .key(KeyAction(key: "left_arrow", modifiers: ["shift"])), description: "Select left"),
        BindingRule(trigger: "hyper+l", action: .key(KeyAction(key: "right_arrow", modifiers: ["shift"])), description: "Select right"),
        BindingRule(trigger: "hyper+k", action: .key(KeyAction(key: "down_arrow", modifiers: ["shift"])), description: "Select down"),
        BindingRule(trigger: "hyper+i", action: .key(KeyAction(key: "up_arrow", modifiers: ["shift"])), description: "Select up"),
        BindingRule(trigger: "hyper+a", action: .key(KeyAction(key: "left_arrow", modifiers: ["command"])), description: "Line start"),
        BindingRule(trigger: "hyper+g", action: .key(KeyAction(key: "right_arrow", modifiers: ["command"])), description: "Line end"),
        BindingRule(trigger: "hyper+q", action: .key(KeyAction(key: "left_arrow", modifiers: ["control"])), description: "Move by word/block left"),
        BindingRule(trigger: "hyper+t", action: .key(KeyAction(key: "right_arrow", modifiers: ["control"])), description: "Move by word/block right")
    ]

    static let optionalMouseBindings: [BindingRule] = [
        BindingRule(trigger: "option+j", action: .mouseMove(MouseMoveAction(x: -100, y: 0)), description: "Mouse left large"),
        BindingRule(trigger: "option+l", action: .mouseMove(MouseMoveAction(x: 100, y: 0)), description: "Mouse right large"),
        BindingRule(trigger: "option+i", action: .mouseMove(MouseMoveAction(x: 0, y: -100)), description: "Mouse up large"),
        BindingRule(trigger: "option+k", action: .mouseMove(MouseMoveAction(x: 0, y: 100)), description: "Mouse down large"),
        BindingRule(trigger: "option+h", action: .mouseMove(MouseMoveAction(x: -15, y: 0)), description: "Mouse left small"),
        BindingRule(trigger: "option+semicolon", action: .mouseMove(MouseMoveAction(x: 15, y: 0)), description: "Mouse right small"),
        BindingRule(trigger: "option+8", action: .mouseMove(MouseMoveAction(x: 0, y: -15)), description: "Mouse up small"),
        BindingRule(trigger: "option+comma", action: .mouseMove(MouseMoveAction(x: 0, y: 15)), description: "Mouse down small"),
        BindingRule(trigger: "option+u", action: .mouseClick(MouseClickAction()), description: "Left click"),
        BindingRule(trigger: "option+y", action: .key(KeyAction(key: "page_up")), description: "Page up"),
        BindingRule(trigger: "option+n", action: .key(KeyAction(key: "page_down")), description: "Page down")
    ]
}
