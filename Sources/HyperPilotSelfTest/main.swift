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

func recentLog() -> String {
    readLog().split(separator: "\n").suffix(24).joined(separator: "\n")
}

func waitForListenerReady(timeout: TimeInterval = 6) {
    let deadline = Date().addingTimeInterval(timeout)
    while Date() < deadline {
        let recent = recentLog()
        if recent.contains("监听失败") {
            print("FAIL: HyperPilot listener failed")
            print(recent)
            exit(2)
        }
        if recent.contains("监听已启动") {
            usleep(500_000)
            return
        }
        usleep(200_000)
    }
    print("FAIL: HyperPilot listener did not report ready")
    print(recentLog())
    exit(2)
}

func postHyperF() {
    guard CGPreflightPostEventAccess() else {
        print("FAIL: HyperPilotSelfTest does not have Post Event permission, so it cannot synthesize keyboard input")
        print("Run script/self_test.sh after installing HyperPilot.app, or grant the invoking terminal/process Accessibility permission.")
        exit(2)
    }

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

waitForListenerReady()

let chordBefore = readLog()
postHyperF()

let chordFragments = [
    "执行：command+control+option+shift+f",
    "执行：command+control+hyper+option+shift+f",
    "执行：control+command+option+shift+f",
    "执行：command+option+shift+control+f",
    "执行：control+option+shift+command+f"
]

guard waitForLog(since: chordBefore, fragments: chordFragments) != nil else {
    print("FAIL: No Command+Control+Option+Shift+F execution was observed in \(logURL.path)")
    print("Recent log:")
    print(readLog().split(separator: "\n").suffix(12).joined(separator: "\n"))
    exit(1)
}

print("PASS: HyperPilot received simulated Karabiner Hyper chord")
print(readLog().split(separator: "\n").suffix(8).joined(separator: "\n"))
