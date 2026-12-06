import XCTest
@testable import MacVeyraCore

final class RecommendationTests: XCTestCase {
    let gb: UInt64 = 1_073_741_824

    func testQuietSystemProducesNoRecommendations() {
        var d = DiagnosticInput(physicalMemory: 24 * gb)
        d.memoryPressure = "normal"
        d.swapUsed = 0
        d.sipEnabled = true
        d.fileVaultEnabled = true
        XCTAssertTrue(RecommendationEngine.evaluate(d).isEmpty)
    }

    func testPressureAndHeavyAppsAreReportedWithMeasuredEvidence() {
        var d = DiagnosticInput(physicalMemory: 24 * gb, topApps: [
            .init(name: "Navegador", footprintBytes: 6 * gb, processCount: 40),
            .init(name: "Editor", footprintBytes: 1 * gb, processCount: 3),
        ])
        d.memoryPressure = "warning"
        d.swapUsed = 8 * gb
        let r = RecommendationEngine.evaluate(d)
        XCTAssertEqual(r.first?.id, "memory.pressure")
        XCTAssertTrue(r.contains { $0.id == "memory.swap-large" })
        XCTAssertTrue(r.contains { $0.id == "memory.heavy-app.Navegador" })
        XCTAssertFalse(r.contains { $0.id == "memory.heavy-app.Editor" })
        XCTAssertTrue(r.allSatisfy { $0.evidence == .measured })
    }
}
