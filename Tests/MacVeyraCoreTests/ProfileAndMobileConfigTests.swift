import XCTest
@testable import MacVeyraCore

final class ProfileAndMobileConfigTests: XCTestCase {
    var catalog: Catalog!

    override func setUpWithError() throws { catalog = try Catalog.loadBundled() }

    func testBuiltInProfilesAreValid() throws {
        let profiles = BuiltInProfiles.all(catalog)
        XCTAssertEqual(Set(profiles.map(\.id)).count, profiles.count)
        for id in ["safe", "balanced", "extreme", "extreme-developer", "ai-free", "maximum-privacy", "battery-saver",
                   "workstation", "low-latency", "minimal-desktop", "multitasking", "custom"] {
            XCTAssertTrue(profiles.contains { $0.id == id }, id)
        }
        let v = ProfileValidator(catalog: catalog)
        for p in profiles { XCTAssertNoThrow(try v.validate(p), p.id) }
    }

    func testExtremeNeverIncludesCriticalCategories() throws {
        let extreme = BuiltInProfiles.all(catalog).first { $0.id == "extreme" }!
        for label in extreme.disabledServices {
            let s = catalog.service(label: label)!
            XCTAssertNotEqual(s.risk, .critical)
            XCTAssertFalse(["spotlight", "backup", "power-logging"].contains(s.category), label)
        }
    }

    func testSafeIsSubsetOfBalanced() {
        let all = BuiltInProfiles.all(catalog)
        let safe = Set(all.first { $0.id == "safe" }!.disabledServices)
        let balanced = Set(all.first { $0.id == "balanced" }!.disabledServices)
        XCTAssertTrue(safe.isSubset(of: balanced))
    }

    func testImportRejectsCommandsAndUnknownItems() {
        let v = ProfileValidator(catalog: catalog)
        let withScript = #"{"schemaVersion":1,"id":"x","name":{"pt-BR":"x","en":"x"},"summary":{"pt-BR":"","en":""},"builtIn":false,"revision":1,"disabledServices":[],"tweaks":[],"disabledAIFeatures":[],"protectedFeatures":[],"maximumRisk":"low","script":"rm -rf ~"}"#
        XCTAssertThrowsError(try v.importProfile(Data(withScript.utf8)))
        let unknown = #"{"schemaVersion":1,"id":"x","name":{"pt-BR":"x","en":"x"},"summary":{"pt-BR":"","en":""},"builtIn":true,"revision":1,"disabledServices":["com.evil.thing"],"tweaks":[],"disabledAIFeatures":[],"protectedFeatures":[],"maximumRisk":"low"}"#
        XCTAssertThrowsError(try v.importProfile(Data(unknown.utf8)))
    }

    func testExportImportRoundTrip() throws {
        let v = ProfileValidator(catalog: catalog)
        let p = BuiltInProfiles.all(catalog).first { $0.id == "balanced" }!.duplicate(newID: "meu-perfil",
            name: LocalizedText(ptBR: "Meu", en: "Mine"))
        let back = try v.importProfile(try v.export(p))
        XCTAssertEqual(back.disabledServices, p.disabledServices)
        XCTAssertEqual(back.basedOn, "balanced")
        XCTAssertFalse(back.builtIn)
    }

    func testProfileBackupsPreserveEarlierRevisions() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = ProfileBackupStore(directory: directory, catalog: catalog)
        XCTAssertTrue(try store.list().backups.isEmpty)

        var profile = OptimizationProfile(id: "backup-test", name: LocalizedText(ptBR: "Antes", en: "Before"),
                                          summary: LocalizedText(ptBR: "", en: ""), tweaks: ["dock.recents"])
        try store.save(profile)
        profile.name = LocalizedText(ptBR: "Depois", en: "After")
        profile.revision = 2
        profile.tweaks = []
        try store.save(profile)

        let reopened = ProfileBackupStore(directory: directory, catalog: catalog)
        let listing = try reopened.list()
        let previous = try XCTUnwrap(listing.backups.first { $0.profile.revision == 1 })
        XCTAssertEqual(listing.backups.count, 2)
        XCTAssertEqual(listing.unreadableCount, 0)
        XCTAssertEqual(previous.profile.id, "backup-test")
        XCTAssertEqual(previous.profile.name.en, "Before")
        XCTAssertEqual(previous.profile.tweaks, ["dock.recents"])
    }

    func testProfileBackupsExcludeCorruptFilesAndSymbolicLinks() throws {
        let manager = FileManager.default
        let base = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? manager.removeItem(at: base) }
        let directory = base.appendingPathComponent("backups")
        let store = ProfileBackupStore(directory: directory, catalog: catalog)
        let profile = OptimizationProfile(id: "backup-test", name: LocalizedText(ptBR: "Teste", en: "Test"),
                                          summary: LocalizedText(ptBR: "", en: ""))
        try store.save(profile)
        let unrelated = base.appendingPathComponent("unrelated.json")
        try ProfileValidator(catalog: catalog).export(profile).write(to: unrelated)
        try manager.createSymbolicLink(at: directory.appendingPathComponent("\(UUID()).json"), withDestinationURL: unrelated)
        try Data("invalid".utf8).write(to: directory.appendingPathComponent("\(UUID()).json"))

        let listing = try store.list()
        XCTAssertEqual(listing.unreadableCount, 2)
        XCTAssertEqual(listing.backups.count, 1)
        XCTAssertTrue(manager.fileExists(atPath: unrelated.path))
    }

    func testConflictsDetected() {
        var p = OptimizationProfile(id: "x", name: LocalizedText(ptBR: "x", en: "x"), summary: LocalizedText(ptBR: "", en: ""),
                                    maximumRisk: .high)
        let aiService = catalog.services.first { $0.category == "apple-intelligence" && $0.autoProfilesAllowed }!
        p.disabledServices = [aiService.label, aiService.label]
        p.protectedFeatures = ["writing-tools"]
        let c = ConflictDetector(catalog: catalog).conflicts(in: p)
        XCTAssertTrue(c.contains { $0.kind == .duplicate })
        XCTAssertTrue(c.contains { $0.kind == .dependency && $0.subject == "writing-tools" })
    }

    func testMobileConfigIsValidAndDeterministic() throws {
        let b = MobileConfigBuilder(catalog: catalog, macOS: MacOSVersion(26, 0))
        let req = MobileConfigRequest(displayName: "Teste", slug: "teste",
                                      disabledAIFeatures: ["writing-tools", "genmoji", "notification-summaries"],
                                      tweaks: ["privacy.analytics", "dock.recents"], blockModelDownloads: true)
        let out = try b.build(req)
        XCTAssertEqual(MobileConfigValidator.validate(out.data).filter { $0.severity == .error }, [])
        XCTAssertEqual(out.restrictions["allowWritingTools"], false)
        XCTAssertEqual(out.restrictions["allowDiagnosticSubmission"], false)
        XCTAssertEqual(out.forcedPreferences["group.com.apple.usernoted"]?["summarize_previews"], .bool(false))
        // dock.recents é preferência direta: não entra no perfil.
        XCTAssertNil(out.forcedPreferences["com.apple.dock"])
        XCTAssertEqual(try b.build(req).data, out.data)
        XCTAssertTrue(out.xml.contains("com.apple.applicationaccess"))
    }

    func testRebrandKeepsInstalledProfileIdentifiers() throws {
        let builder = MobileConfigBuilder(catalog: catalog, macOS: MacOSVersion(26, 0))
        let output = try builder.build(MobileConfigRequest(slug: "ai-off", disabledAIFeatures: ["writing-tools"]))
        let profile = try XCTUnwrap(PropertyListSerialization.propertyList(from: output.data, format: nil) as? [String: Any])
        let payloads = try XCTUnwrap(profile["PayloadContent"] as? [[String: Any]])
        let restrictions = try XCTUnwrap(payloads.first)

        XCTAssertEqual(profile["PayloadDisplayName"] as? String, "DebloatCore")
        XCTAssertEqual(profile["PayloadOrganization"] as? String, "DebloatCore")
        XCTAssertEqual(output.identifier, "com.anglersondev.macveyra.profile.ai-off")
        XCTAssertEqual(profile["PayloadUUID"] as? String, "74B9A1A0-6199-5DCD-BD32-B849CD72C0CB")
        XCTAssertEqual(restrictions["PayloadIdentifier"] as? String, "com.anglersondev.macveyra.profile.ai-off.restrictions")
        XCTAssertEqual(restrictions["PayloadUUID"] as? String, "0C3C3800-67E2-5A46-9E33-BBC4A96E5D35")
    }

    func testExperimentalDownloadBlockUsesAppleEndpointAndStableProfileIdentity() throws {
        let builder = MobileConfigBuilder(catalog: catalog, macOS: MacOSVersion(27, 3))
        let selected = Set(catalog.aiFeatures.map(\.id))
        let standard = try builder.build(MobileConfigRequest(slug: "ai-off", disabledAIFeatures: selected))
        let blocking = try builder.build(MobileConfigRequest(slug: "ai-off", disabledAIFeatures: selected,
                                                             blockModelDownloads: true))
        XCTAssertEqual(blocking.identifier, standard.identifier)
        let block = catalog.aiDownloadBlock
        let values = try XCTUnwrap(blocking.forcedPreferences[block.domain])
        let overrides = values.filter { $0.key.hasPrefix(block.keyPrefix) }
        XCTAssertFalse(overrides.isEmpty)
        XCTAssertTrue(overrides.values.allSatisfy { $0 == .string("https://updates.cdn-apple.com/removemacai-blocked/") })
        XCTAssertFalse(standard.xml.contains(block.keyPrefix))
        XCTAssertTrue(blocking.warnings.contains(MobileConfigBuilder.downloadBlockMigration.localized))
        XCTAssertTrue(MobileConfigValidator.validate(blocking.data).allSatisfy { $0.severity != .error })
    }

    func testRebrandKeepsLocalDataAndUsesCanonicalRepository() {
        XCTAssertEqual(AppIdentity.supportDirectory().lastPathComponent, "MacVeyra")
        XCTAssertEqual(AppIdentity.bundleIdentifier, "com.anglersondev.macveyra")
        XCTAssertEqual(AppIdentity.helperBundleIdentifier, "com.anglersondev.macveyra.helper")
        XCTAssertEqual(AppIdentity.repositoryURL.absoluteString, "https://github.com/Anglersondev/DebloatCore")
        XCTAssertEqual(AppIdentity.releasesURL.absoluteString, "https://github.com/Anglersondev/DebloatCore/releases")
    }

    func testMobileConfigRejectsBadInput() {
        let b = MobileConfigBuilder(catalog: catalog)
        XCTAssertThrowsError(try b.build(MobileConfigRequest(slug: "a b")))
        XCTAssertThrowsError(try b.build(MobileConfigRequest(displayName: " ")))
        XCTAssertThrowsError(try b.build(MobileConfigRequest(disabledAIFeatures: ["nope"])))
        XCTAssertThrowsError(try b.build(MobileConfigRequest()))
    }

    func testRestrictionsFollowTheirOwnCompatibilityAndWarnOnDeprecation() throws {
        let request = MobileConfigRequest(disabledAIFeatures: ["mail"])
        let old = try MobileConfigBuilder(catalog: catalog, macOS: MacOSVersion(15, 1)).build(request)
        XCTAssertEqual(old.restrictions["allowMailSummary"], false)
        XCTAssertNil(old.restrictions["allowMailSmartReplies"])
        XCTAssertTrue(old.warnings.contains { $0.contains("allowMailSmartReplies") })
        let current = try MobileConfigBuilder(catalog: catalog, macOS: MacOSVersion(26, 4)).build(request)
        XCTAssertEqual(current.restrictions["allowMailSmartReplies"], false)
        XCTAssertTrue(current.warnings.contains { $0.contains("26.4") })
    }

    func testImportRejectsNestedUnknownFieldsAndOversizedFiles() throws {
        let validator = ProfileValidator(catalog: catalog)
        let profile = BuiltInProfiles.all(catalog).first { $0.id == "balanced" }!
        var data = try JSONSerialization.jsonObject(with: validator.export(profile)) as! [String: Any]
        data["name"] = ["pt-BR": "Nome", "en": "Name", "unknown": "extra"]
        XCTAssertThrowsError(try validator.importProfile(JSONSerialization.data(withJSONObject: data))) {
            XCTAssertEqual($0 as? ProfileError, .unexpectedField("name.unknown"))
        }
        XCTAssertThrowsError(try validator.importProfile(Data(count: ProfileValidator.maximumImportBytes + 1))) {
            XCTAssertEqual($0 as? ProfileError, .tooLarge)
        }
    }

    func testValidatorFlagsBrokenProfile() {
        let broken = try! PropertyListSerialization.data(fromPropertyList: [
            "PayloadType": "Configuration", "PayloadVersion": 1, "PayloadIdentifier": "a",
            "PayloadUUID": "nope", "PayloadContent": [["PayloadType": "com.apple.applicationaccess",
                                                       "PayloadVersion": 1, "PayloadIdentifier": "a.r",
                                                       "PayloadUUID": UUID().uuidString, "allowGenmoji": 1] as [String: Any]],
        ] as [String: Any], format: .xml, options: 0)
        let errors = MobileConfigValidator.validate(broken).filter { $0.severity == .error }
        XCTAssertGreaterThanOrEqual(errors.count, 2)
        XCTAssertFalse(MobileConfigValidator.validate(Data("not a plist".utf8)).isEmpty)
    }

    func testUUIDv5Stable() {
        XCTAssertEqual(MobileConfigBuilder.uuid("a"), MobileConfigBuilder.uuid("a"))
        XCTAssertNotEqual(MobileConfigBuilder.uuid("a"), MobileConfigBuilder.uuid("b"))
        XCTAssertNotNil(UUID(uuidString: MobileConfigBuilder.uuid("a")))
    }

    func testProfileCompilerRoutesChanges() {
        let backend = InMemoryBackend(existingServices: ["system/com.apple.analyticsd"])
        var p = OptimizationProfile(id: "x", name: LocalizedText(ptBR: "x", en: "x"), summary: LocalizedText(ptBR: "", en: ""))
        p.disabledServices = ["com.apple.analyticsd"]
        p.tweaks = ["dock.recents", "privacy.analytics"]
        p.disabledAIFeatures = ["genmoji"]
        let compiler = ProfileCompiler(catalog: catalog)
        let ops = compiler.operations(for: p, backend: backend).map(\.operation)
        XCTAssertTrue(ops.contains(.disableService(label: "com.apple.analyticsd", domain: .system)))
        XCTAssertTrue(ops.contains(.setPreference(PreferenceTarget(domain: "com.apple.dock", key: "show-recents"), .bool(false))))
        let mc = compiler.mobileConfigRequest(for: p)
        XCTAssertEqual(mc?.tweaks, ["privacy.analytics"])
        XCTAssertEqual(mc?.disabledAIFeatures, ["genmoji"])
    }
}
