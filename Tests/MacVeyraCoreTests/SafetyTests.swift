import XCTest
@testable import MacVeyraCore

final class SafetyTests: XCTestCase {
    let home = "/Users/tester"
    lazy var policy = PathPolicy(home: home, resolveSymlinks: { $0 })

    func testAcceptsCacheItem() throws {
        XCTAssertEqual(try policy.validateForRemoval("~/Library/Caches/com.example.app"),
                       "/Users/tester/Library/Caches/com.example.app")
    }

    func testRejectsRootsAndProtectedAreas() {
        for p in ["/", "/System/Library", "~", "~/Library", "~/Library/Caches", "~/Documents/x",
                  "~/Library/Application Support/MobileSync/Backup", "~/Library/Keychains/login.keychain-db",
                  "~/Library/Application Support/MacVeyra/Journal", "/Applications"] {
            XCTAssertThrowsError(try policy.validateForRemoval(p), p)
        }
    }

    func testRejectsTraversalAndRelativePaths() {
        XCTAssertThrowsError(try policy.validateForRemoval("~/Library/Caches/../../Documents/secret"))
        XCTAssertThrowsError(try policy.validateForRemoval("~/Library/Caches/first/../second"))
        XCTAssertThrowsError(try policy.validateForRemoval("Library/Caches/x"))
        XCTAssertThrowsError(try policy.validateForRemoval("~root/Library/Caches/x"))
        XCTAssertThrowsError(try policy.validateForRemoval("~/Library/Caches/x\n/etc"))
    }

    func testRestoreUsesTheSameProtectedPathsEvenWithDifferentCase() {
        for path in ["~/Library/Application Support/com.apple.tcc/TCC.db", "~/Library/Application Support/MacVeyra/Journal"] {
            XCTAssertThrowsError(try policy.validateForRemoval(path))
            XCTAssertThrowsError(try policy.validateForRestore(path))
        }
    }

    func testValidationReturnsTheCanonicalPathForTheBackend() throws {
        let validated = try OperationValidator(pathPolicy: policy).validatedOperation(.quarantine(path: "~/Library//Caches/./item"))
        XCTAssertEqual(validated, .quarantine(path: "/Users/tester/Library/Caches/item"))
    }

    func testSymlinkedParentIsResolved() {
        // ~/Library/Caches/evil aponta para ~/Documents: o filho é recusado.
        let p = PathPolicy(home: home, resolveSymlinks: { path in
            path == "/Users/tester/Library/Caches/evil" ? "/Users/tester/Documents" : path
        })
        XCTAssertThrowsError(try p.validateForRemoval("~/Library/Caches/evil/file"))
    }

    func testOperationValidator() {
        let v = OperationValidator(pathPolicy: policy)
        XCTAssertNoThrow(try v.validate(.disableService(label: "com.apple.analyticsd", domain: .system)))
        XCTAssertThrowsError(try v.validate(.disableService(label: "com.apple.x; reboot", domain: .user)))
        XCTAssertThrowsError(try v.validate(.disableService(label: "-flag", domain: .user)))
        XCTAssertThrowsError(try v.validate(.disableService(label: "com.apple.powerd", domain: .system)))
        XCTAssertNoThrow(try v.validate(.enableService(label: "com.apple.powerd", domain: .system)))
        XCTAssertThrowsError(try v.validate(.setPreference(PreferenceTarget(domain: "../evil", key: "k"), .bool(true))))
        XCTAssertThrowsError(try v.validate(.setPreference(PreferenceTarget(domain: "com.apple.dock", key: "a\nb"), .bool(true))))
        XCTAssertThrowsError(try v.validate(.setPreference(PreferenceTarget(domain: "com.apple.dock", key: "k"), .double(.nan))))
        XCTAssertNoThrow(try v.validate(.setPreference(PreferenceTarget(domain: ".GlobalPreferences", key: "AppleShowAllExtensions"), .bool(true))))
    }

    func testPrivilegeClassification() {
        XCTAssertTrue(SystemOperation.disableService(label: "a", domain: .system).requiresPrivilege)
        XCTAssertFalse(SystemOperation.disableService(label: "a", domain: .user).requiresPrivilege)
        XCTAssertTrue(SystemOperation.setPreference(PreferenceTarget(domain: "a", key: "b", scope: .system), .bool(true)).requiresPrivilege)
    }

    func testApplicationRemovalIsLimitedToThirdPartyBundlesInApplications() throws {
        let validator = OperationValidator(pathPolicy: policy)
        let thirdParty = ApplicationIdentity(bundleIdentifier: "org.example.App", device: 1, inode: 3,
                                             changeTimeSeconds: 40, changeTimeNanoseconds: 0)
        XCTAssertNoThrow(try validator.validate(.quarantineApplication(path: "~/Applications/Example.app", identity: thirdParty)))
        for path in ["/System/Applications/Mail.app", "~/Documents/Example.app", "~/Applications/notes.txt",
                     "~/Applications/Example.app/Contents/Helper.app"] {
            XCTAssertThrowsError(try validator.validate(.quarantineApplication(path: path, identity: thirdParty)))
        }
        for bundleID in ["com.apple.mail", AppIdentity.bundleIdentifier] {
            let protected = ApplicationIdentity(bundleIdentifier: bundleID, device: 1, inode: 3,
                                                changeTimeSeconds: 40, changeTimeNanoseconds: 0)
            XCTAssertThrowsError(try validator.validate(.quarantineApplication(path: "/Applications/Example.app", identity: protected)))
        }
    }

    func testPreferenceValueCodableRoundTrip() throws {
        let values: [PreferenceValue] = [.absent, .bool(false), .int(2), .double(0.5), .string("SCcf")]
        let data = try JSONEncoder().encode(values)
        XCTAssertEqual(try JSONDecoder().decode([PreferenceValue].self, from: data), values)
    }

    func testPreferenceValueFromPlistDistinguishesBoolAndInt() {
        XCTAssertEqual(PreferenceValue(plistObject: true), .bool(true))
        XCTAssertEqual(PreferenceValue(plistObject: NSNumber(value: 1)), .int(1))
        XCTAssertEqual(PreferenceValue(plistObject: 0.25), .double(0.25))
        XCTAssertEqual(PreferenceValue(plistObject: nil), .absent)
        XCTAssertNil(PreferenceValue(plistObject: [1, 2]))
    }
}
