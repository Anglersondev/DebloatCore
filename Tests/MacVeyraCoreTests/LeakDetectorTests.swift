import XCTest
@testable import MacVeyraCore

final class LeakDetectorTests: XCTestCase {
    func fact(_ pid: Int32, ppid: Int32 = 1, name: String, path: String, app: Bool = false, mb: UInt64 = 100,
              residentMB: UInt64 = 50, hours: Double = 13, cpu: Double = 0, cwd: String? = nil, args: [String] = []) -> ProcessFacts {
        ProcessFacts(pid: pid, ppid: ppid, uid: 501, name: name, path: path, isAppBundle: app, footprint: mb << 20,
                     resident: residentMB << 20, age: hours * 3600, cpuPercent: cpu, workingDirectory: cwd, arguments: args)
    }

    func testFindsLeaksButNeverSuggestsMacOSProcesses() {
        let deleted = fact(10, name: "node", path: "/opt/homebrew/bin/node", cwd: "/gone")
        let detached = fact(11, name: "node", path: "/opt/homebrew/bin/node", cwd: "/tmp")
        let dock = fact(12, name: "Dock", path: "/System/Library/CoreServices/Dock.app/Contents/MacOS/Dock", app: true, mb: 9 << 10, residentMB: 1 << 10)
        let bigIdle = fact(13, name: "Foo", path: "/Applications/Foo.app/Contents/MacOS/Foo", app: true, mb: 9 << 10, residentMB: 8 << 10, hours: 2)
        let busy = fact(14, name: "node", path: "/opt/homebrew/bin/node", cpu: 30, cwd: "/tmp")
        let other = ProcessFacts(pid: 15, ppid: 1, uid: 0, name: "node", path: "/opt/homebrew/bin/node", isAppBundle: false,
                                 footprint: 1, resident: 1, age: 99_999, cpuPercent: 0, workingDirectory: "/gone")
        let found = LeakDetector.findings([deleted, detached, dock, bigIdle, busy, other], uid: 501, selfPID: 1,
                                          directoryExists: { $0 != "/gone" })
        XCTAssertEqual(Set(found.map(\.process.pid)), [10, 11, 13])
        XCTAssertEqual(found.first { $0.process.pid == 10 }?.reason, .workingDirectoryDeleted(path: "/gone"))
        XCTAssertEqual(found.first { $0.process.pid == 11 }?.reason, .detachedDevProcess(age: 13 * 3600))
    }

    func testGroupsAgentSessionsAndDuplicatedMCPServers() {
        let claude = fact(20, ppid: 5, name: "claude", path: "/x/claude/versions/2/claude")
        let m1 = fact(21, ppid: 20, name: "node", path: "/n", args: ["node", "/x/npx", "@playwright/mcp@latest"])
        let codex = fact(30, ppid: 5, name: "codex", path: "/Applications/X.app/Contents/MacOS/codex", app: true)
        let m2 = fact(31, ppid: 30, name: "node", path: "/n", args: ["node", "/y/@playwright/mcp/cli.js", "@playwright/mcp"])
        let sessions = LeakDetector.sessions([claude, m1, codex, m2])
        XCTAssertEqual(Set(sessions.map(\.kind)), [.claudeCode, .codex])
        XCTAssertEqual(sessions.first { $0.kind == .claudeCode }?.toolServers.map(\.name), ["playwright/mcp"])
        XCTAssertEqual(LeakDetector.toolServerName(["npm", "exec", "@google-cloud/observability-mcp"]), "observability-mcp")
    }
}
