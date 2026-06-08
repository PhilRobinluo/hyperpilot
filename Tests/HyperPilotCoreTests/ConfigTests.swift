import Foundation
import Testing
@testable import HyperPilotCore

@Test func defaultConfigRoundTrips() throws {
    let config = HyperPilotConfig()
    let data = try JSONEncoder.hyperPilot.encode(config)
    let decoded = try JSONDecoder.hyperPilot.decode(HyperPilotConfig.self, from: data)
    #expect(decoded == config)
    #expect(decoded.bindings.count >= 20)
}

@Test func triggerParserNormalizesAliases() {
    let combo = TriggerParser.parse("ctrl+Option+Shift+Cmd+F")
    #expect(combo == TriggerCombo(modifiers: ["control", "option", "shift", "command"], key: "f"))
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
    let resolver = BindingResolver(config: HyperPilotConfig())
    let action = resolver.action(for: TriggerCombo(modifiers: ["option"], key: "u"))
    #expect(action == .mouseClick(MouseClickAction(button: "left")))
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
