import ApplicationServices
import Foundation
import HyperPilotCore

let logURL = FileManager.default.homeDirectoryForCurrentUser
    .appendingPathComponent(".config", isDirectory: true)
    .appendingPathComponent("hyperpilot", isDirectory: true)
    .appendingPathComponent("status.log")

func readLog() -> String {
    (try? String(contentsOf: logURL, encoding: .utf8)) ?? ""
}

func postHyperF() {
    let source = CGEventSource(stateID: .hidSystemState)
    let flags: CGEventFlags = [.maskCommand, .maskControl, .maskAlternate, .maskShift]
    let keyCode = CGKeyCode(KeyMapping.keyCode(for: "f")!)
    let down = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: true)
    let up = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: false)
    down?.flags = flags
    up?.flags = flags
    down?.post(tap: .cghidEventTap)
    usleep(80_000)
    up?.post(tap: .cghidEventTap)
}

func postCapsToggle() {
    let source = CGEventSource(stateID: .hidSystemState)
    let capsCode = CGKeyCode(KeyMapping.keyCode(for: "caps_lock")!)
    let event = CGEvent(keyboardEventSource: source, virtualKey: capsCode, keyDown: true)
    event?.flags = .maskAlphaShift
    event?.post(tap: .cghidEventTap)
}

func postPlainF() {
    let source = CGEventSource(stateID: .hidSystemState)
    let keyCode = CGKeyCode(KeyMapping.keyCode(for: "f")!)
    let down = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: true)
    let up = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: false)
    down?.post(tap: .cghidEventTap)
    usleep(80_000)
    up?.post(tap: .cghidEventTap)
}

@discardableResult
func waitForLog(since before: String, fragments: [String], timeout: TimeInterval = 4) -> String? {
    let deadline = Date().addingTimeInterval(timeout)
    while Date() < deadline {
        usleep(200_000)
        let after = readLog()
        let delta = String(after.dropFirst(min(before.count, after.count)))
        if delta.contains("监听失败") {
            print("FAIL: HyperPilot is running but keyboard listener is not active")
            print(delta.split(separator: "\n").suffix(8).joined(separator: "\n"))
            exit(2)
        }
        if let matched = fragments.first(where: { delta.contains($0) }) {
            return matched
        }
    }
    return nil
}

let chordBefore = readLog()
postHyperF()

let chordFragments = [
    "执行：command+control+option+shift+f",
    "执行：command+control+hyper+option+shift+f",
    "执行：control+command+option+shift+f",
    "执行：command+option+shift+control+f"
]

guard waitForLog(since: chordBefore, fragments: chordFragments) != nil else {
    print("FAIL: No Command+Control+Option+Shift+F execution was observed in \(logURL.path)")
    print("Recent log:")
    print(readLog().split(separator: "\n").suffix(12).joined(separator: "\n"))
    exit(1)
}

let toggleBefore = readLog()
postCapsToggle()

let toggleResult = waitForLog(since: toggleBefore, fragments: ["Hyper 开启", "Hyper 关闭"])
if toggleResult == "Hyper 关闭" {
    let retryBefore = readLog()
    postCapsToggle()
    guard waitForLog(since: retryBefore, fragments: ["Hyper 开启"]) != nil else {
        print("FAIL: Caps Lock toggled Hyper off, but did not toggle it back on")
        print(readLog().split(separator: "\n").suffix(12).joined(separator: "\n"))
        exit(1)
    }
} else if toggleResult == nil {
    print("FAIL: Caps Lock did not toggle Hyper state")
    print(readLog().split(separator: "\n").suffix(12).joined(separator: "\n"))
    exit(1)
}

usleep(150_000)

let capsBefore = readLog()
postPlainF()
guard waitForLog(since: capsBefore, fragments: ["执行：hyper+f"]) != nil else {
    print("FAIL: Caps Lock Hyper mode did not execute Hyper+F")
    print(readLog().split(separator: "\n").suffix(12).joined(separator: "\n"))
    exit(1)
}

let cleanupBefore = readLog()
postCapsToggle()
_ = waitForLog(since: cleanupBefore, fragments: ["Hyper 关闭"], timeout: 2)

print("PASS: HyperPilot received simulated Hyper chord and Caps Lock Hyper+F")
print(readLog().split(separator: "\n").suffix(8).joined(separator: "\n"))
