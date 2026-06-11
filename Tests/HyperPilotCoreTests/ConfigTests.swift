import Foundation
import Testing
@testable import HyperPilotCore

@Test func defaultConfigRoundTrips() throws {
    let config = HyperPilotConfig()
    let data = try JSONEncoder.hyperPilot.encode(config)
    let decoded = try JSONDecoder.hyperPilot.decode(HyperPilotConfig.self, from: data)
    #expect(decoded == config)
    #expect(decoded.bindings.count >= 14)
    #expect(!decoded.handlesDirectHyperKey)
}

@Test func triggerParserNormalizesAliases() {
    let combo = TriggerParser.parse("ctrl+Option+Shift+Cmd+F")
    #expect(combo == TriggerCombo(modifiers: ["control", "option", "shift", "command"], key: "f"))
}

@Test func triggerParserNormalizesKeyAliases() {
    #expect(TriggerParser.parse("hyper+spacebar") == TriggerCombo(modifiers: ["hyper"], key: "space"))
    #expect(TriggerParser.parse("hyper+return_or_enter") == TriggerCombo(modifiers: ["hyper"], key: "return"))
    #expect(TriggerParser.parse("hyper+delete_or_backspace") == TriggerCombo(modifiers: ["hyper"], key: "delete"))
}

@Test func resolverFindsSpacebarAliasForDefaultSpaceMapping() {
    let resolver = BindingResolver(config: HyperPilotConfig())
    let action = resolver.action(for: TriggerCombo(modifiers: ["command", "control", "option", "shift"], key: "spacebar"))
    #expect(action == .key(KeyAction(key: "return")))
}

@Test func resolverFindsDefaultHyperMapping() {
    let resolver = BindingResolver(config: HyperPilotConfig())
    let action = resolver.action(for: TriggerCombo(modifiers: ["hyper"], key: "f"))
    #expect(action == .key(KeyAction(key: "right_arrow")))
}

@Test func resolverTreatsKarabinerHyperChordAsHyper() {
    let resolver = BindingResolver(config: HyperPilotConfig())
    let action = resolver.action(
        for: TriggerCombo(modifiers: ["command", "control", "option", "shift"], key: "f")
    )
    #expect(action == .key(KeyAction(key: "right_arrow")))
}

@Test func resolverFindsDefaultMouseMapping() {
    let resolver = BindingResolver(config: HyperPilotConfig(bindings: HyperPilotConfig.optionalMouseBindings))
    let action = resolver.action(for: TriggerCombo(modifiers: ["option"], key: "u"))
    #expect(action == .mouseClick(MouseClickAction(button: "left")))
}

@Test func defaultConfigDoesNotIncludeOptionMouseBindings() {
    let triggers = Set(HyperPilotConfig.defaultBindings.map(\.trigger))
    #expect(!triggers.contains { $0.normalizedKeyName.hasPrefix("option+") })
}

@Test func oldCapsLockToggleConfigDoesNotHandleDirectCapsLock() {
    let config = HyperPilotConfig(hyperKey: "caps_lock", hyperMode: .toggle)
    #expect(!config.handlesDirectHyperKey)
}

@Test func nonCapsHoldConfigCanHandleDirectHyperKey() {
    let config = HyperPilotConfig(hyperKey: "f18", hyperMode: .hold)
    #expect(config.handlesDirectHyperKey)
}

@Test func configStoreCreatesDefaultFile() throws {
    let temp = FileManager.default.temporaryDirectory
        .appendingPathComponent("hyperpilot-tests-\(UUID().uuidString)", isDirectory: true)
        .appendingPathComponent("config.json")
    let store = ConfigStore(configURL: temp)
    let config = try store.loadOrCreateDefault()
    #expect(FileManager.default.fileExists(atPath: temp.path))
    #expect(config.enabled)
}

@Test func configStoreUpdatesEnabledWithoutDroppingOtherSettings() throws {
    let temp = FileManager.default.temporaryDirectory
        .appendingPathComponent("hyperpilot-tests-\(UUID().uuidString)", isDirectory: true)
        .appendingPathComponent("config.json")
    let store = ConfigStore(configURL: temp)
    let binding = BindingRule(
        trigger: "hyper+x",
        action: .key(KeyAction(key: "right_arrow", modifiers: ["shift"])),
        description: "Custom test binding"
    )
    let original = HyperPilotConfig(
        enabled: false,
        hyperKey: "f18",
        hyperMode: .hold,
        mouseStep: 7,
        largeMouseStep: 70,
        bindings: [binding]
    )

    try store.save(original)
    let enabled = try store.updateEnabled(true)
    let reloaded = try store.loadOrCreateDefault()

    #expect(enabled.enabled)
    #expect(reloaded.enabled)
    #expect(reloaded.hyperKey == "f18")
    #expect(reloaded.hyperMode == .hold)
    #expect(reloaded.mouseStep == 7)
    #expect(reloaded.largeMouseStep == 70)
    #expect(reloaded.bindings == [binding])
}
