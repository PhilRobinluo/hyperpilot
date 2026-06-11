import Foundation

public enum KeyMapping {
    public static let keyCodesByName: [String: Int64] = [
        "a": 0, "s": 1, "d": 2, "f": 3, "h": 4, "g": 5,
        "z": 6, "x": 7, "c": 8, "v": 9, "b": 11, "q": 12,
        "w": 13, "e": 14, "r": 15, "y": 16, "t": 17,
        "1": 18, "2": 19, "3": 20, "4": 21, "6": 22, "5": 23,
        "=": 24, "9": 25, "7": 26, "-": 27, "8": 28, "0": 29,
        "]": 30, "o": 31, "u": 32, "[": 33, "i": 34, "p": 35,
        "l": 37, "j": 38, "'": 39, "k": 40, "semicolon": 41,
        "\\": 42, "comma": 43, "/": 44, "n": 45, "m": 46,
        ".": 47, "tab": 48, "space": 49, "spacebar": 49,
        "delete": 51, "delete_or_backspace": 51, "escape": 53,
        "caps_lock": 57, "f18": 79, "page_up": 116, "page_down": 121,
        "left_arrow": 123, "right_arrow": 124, "down_arrow": 125,
        "up_arrow": 126, "return": 36, "return_or_enter": 36
    ]

    public static let modifierFlagsByName: [String: UInt64] = [
        "shift": 1 << 17,
        "control": 1 << 18,
        "option": 1 << 19,
        "command": 1 << 20
    ]

    public static func keyCode(for name: String) -> Int64? {
        keyCodesByName[name.normalizedKeyName]
    }

    public static let canonicalNamesByKeyCode: [Int64: String] = {
        var names: [Int64: String] = [:]
        for (name, keyCode) in keyCodesByName {
            names[keyCode] = name.normalizedKeyName
        }
        for preferred in ["space", "return", "delete"] {
            if let keyCode = keyCodesByName[preferred] {
                names[keyCode] = preferred
            }
        }
        return names
    }()

    public static func keyName(for keyCode: Int64) -> String? {
        canonicalNamesByKeyCode[keyCode]
    }

    public static func normalizedModifiers(_ names: [String]) -> [String] {
        names.map(\.normalizedKeyName).filter { modifierFlagsByName[$0] != nil }.sorted()
    }
}

public extension String {
    var normalizedKeyName: String {
        let normalized = lowercased()
            .replacingOccurrences(of: " ", with: "_")
            .replacingOccurrences(of: "-", with: "_")
            .replacingOccurrences(of: "cmd", with: "command")
            .replacingOccurrences(of: "ctrl", with: "control")
            .replacingOccurrences(of: ";", with: "semicolon")
            .replacingOccurrences(of: ",", with: "comma")
        switch normalized {
        case "spacebar":
            return "space"
        case "return_or_enter":
            return "return"
        case "delete_or_backspace":
            return "delete"
        default:
            return normalized
        }
    }
}

public struct TriggerCombo: Hashable, Sendable {
    public var modifiers: Set<String>
    public var key: String

    public init(modifiers: Set<String>, key: String) {
        self.modifiers = modifiers
        self.key = key.normalizedKeyName
    }
}

public enum TriggerParser {
    public static func parse(_ raw: String) -> TriggerCombo? {
        let parts = raw
            .split(separator: "+")
            .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines).normalizedKeyName }
            .filter { !$0.isEmpty }
        guard let key = parts.last else {
            return nil
        }
        return TriggerCombo(modifiers: Set(parts.dropLast()), key: key)
    }
}

public struct BindingResolver: Sendable {
    private let actionsByTrigger: [TriggerCombo: PilotAction]
    private static let hyperChord: Set<String> = ["command", "control", "option", "shift"]

    public init(config: HyperPilotConfig) {
        var map: [TriggerCombo: PilotAction] = [:]
        for binding in config.bindings {
            guard let trigger = TriggerParser.parse(binding.trigger) else {
                continue
            }
            map[trigger] = binding.action
        }
        actionsByTrigger = map
    }

    public func action(for combo: TriggerCombo) -> PilotAction? {
        if let direct = actionsByTrigger[combo] {
            return direct
        }
        guard Self.hyperChord.isSubset(of: combo.modifiers) else {
            return nil
        }
        var normalized = combo.modifiers.subtracting(Self.hyperChord)
        normalized.insert("hyper")
        return actionsByTrigger[TriggerCombo(modifiers: normalized, key: combo.key)]
    }
}
