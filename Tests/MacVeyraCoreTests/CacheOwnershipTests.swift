import XCTest
@testable import MacVeyraCore

final class CacheOwnershipTests: XCTestCase {
    private func inUse(_ folder: String, _ id: String, _ name: String? = nil) -> Bool {
        CacheOwnership.isInUse(folder: folder, by: [OpenApp(bundleID: id, name: name)])
    }

    func testOpenAppsKeepCachesStoredUnderOtherNames() {
        XCTAssertTrue(inUse("com.google.Chrome", "com.google.Chrome"))
        XCTAssertTrue(inUse("com.google.Chrome.helper", "com.google.Chrome"))
        XCTAssertTrue(inUse("Google", "com.google.Chrome", "Google Chrome"))
        XCTAssertTrue(inUse("Firefox", "org.mozilla.firefoxdeveloperedition", "Firefox Developer Edition"))
        XCTAssertTrue(inUse("Mozilla", "org.mozilla.firefox", "Firefox"))
        XCTAssertTrue(inUse("BraveSoftware", "com.brave.Browser", "Brave Browser"))
        XCTAssertTrue(inUse("Microsoft Edge", "com.microsoft.edgemac", "Microsoft Edge"))
        XCTAssertTrue(inUse("Arc", "company.thebrowser.Browser", "Arc"))
        XCTAssertTrue(inUse("JetBrains", "com.jetbrains.intellij", "IntelliJ IDEA"))
    }

    func testOpenAppsKeepTheirUpdaterCaches() {
        XCTAssertTrue(inUse("com.microsoft.VSCode.ShipIt", "com.microsoft.VSCode", "Code"))
        XCTAssertTrue(inUse("notion-updater", "notion.id", "Notion"))
        XCTAssertTrue(inUse("signal-desktop-updater", "org.whispersystems.signal-desktop", "Signal"))
    }

    func testClosedAppsAndGenericNamesAreNotInUse() {
        XCTAssertFalse(inUse("Firefox", "com.google.Chrome", "Google Chrome"))
        XCTAssertFalse(inUse("com.google.ChromeCanary", "com.google.Chrome", "Google Chrome"))
        XCTAssertFalse(inUse("desktop", "com.example.desktop", "Example"))
        XCTAssertFalse(inUse("Goo", "com.google.Chrome", "Google Chrome"))
        XCTAssertFalse(CacheOwnership.isInUse(folder: "Google", by: []))
    }
}
