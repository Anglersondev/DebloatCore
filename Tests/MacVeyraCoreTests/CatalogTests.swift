import XCTest
@testable import MacVeyraCore

final class CatalogTests: XCTestCase {
    func testCatalogTextSupportsEnglishAndBrazilianPortuguese() throws {
        let catalog = try Catalog.loadBundled()
        let writingTools = try XCTUnwrap(catalog.aiFeature(id: "writing-tools"))
        XCTAssertEqual(writingTools.title.resolved(preferredLanguages: [InterfaceLanguage.english.rawValue]), "Writing Tools")
        XCTAssertEqual(writingTools.title.resolved(preferredLanguages: [InterfaceLanguage.brazilianPortuguese.rawValue]), "Ferramentas de Escrita")
        XCTAssertEqual(writingTools.title.resolved(preferredLanguages: ["fr-FR"]), "Writing Tools")
    }

    func testBundledCatalogLoadsAndValidates() throws {
        let c = try Catalog.loadBundled()
        XCTAssertGreaterThan(c.services.count, 250)
        XCTAssertFalse(c.tweaks.isEmpty)
        XCTAssertFalse(c.aiFeatures.isEmpty)
        XCTAssertEqual(Set(c.services.map(\.id)).count, c.services.count)
    }

    func testNoProtectedServiceInCatalog() throws {
        let c = try Catalog.loadBundled()
        for s in c.services { XCTAssertFalse(ProtectedServices.labels.contains(s.label), s.label) }
    }

    func testCriticalServicesNeverInAutoProfiles() throws {
        let c = try Catalog.loadBundled()
        for s in c.services where s.risk == .critical { XCTAssertFalse(s.autoProfilesAllowed, s.label) }
    }

    func testRejectsUnknownSchemaVersion() throws {
        let bad = #"{"schemaVersion":99,"catalogVersion":"x","services":[]}"#.data(using: .utf8)!
        let cats = #"{"schemaVersion":1,"categories":[]}"#.data(using: .utf8)!
        let tw = #"{"schemaVersion":1,"categories":[],"tweaks":[]}"#.data(using: .utf8)!
        let ai = #"{"schemaVersion":1,"downloadBlock":{"domain":"d","keyPrefix":"k","blockedURL":"u","experimental":true},"modelSets":[],"features":[]}"#.data(using: .utf8)!
        XCTAssertThrowsError(try Catalog.decode(services: bad, categories: cats, tweaks: tw, ai: ai))
    }

    func testRejectsMaliciousLabel() throws {
        let svc = #"{"schemaVersion":1,"catalogVersion":"x","services":[{"id":"a","label":"com.x; rm -rf /","category":"c","risk":"low","requiresSIPDisabled":false,"autoProfilesAllowed":true}]}"#.data(using: .utf8)!
        let cats = #"{"schemaVersion":1,"categories":[{"id":"c","symbol":"x","title":{"pt-BR":"a","en":"a"},"summary":{"pt-BR":"a","en":"a"}}]}"#.data(using: .utf8)!
        let tw = #"{"schemaVersion":1,"categories":[],"tweaks":[]}"#.data(using: .utf8)!
        let ai = #"{"schemaVersion":1,"downloadBlock":{"domain":"d","keyPrefix":"k","blockedURL":"u","experimental":true},"modelSets":[],"features":[]}"#.data(using: .utf8)!
        XCTAssertThrowsError(try Catalog.decode(services: svc, categories: cats, tweaks: tw, ai: ai))
    }

    func testModelSetsKeptWhenFeatureKept() throws {
        let c = try Catalog.loadBundled()
        let v = MacOSVersion(26, 0)
        // Mantendo Writing Tools, os modelos base não podem ser removidos.
        let removable = c.modelSetsRemovable(keeping: ["writing-tools"], on: v).map(\.id)
        XCTAssertFalse(removable.contains("foundation"))
        // Desligando tudo, todos os conjuntos usados ficam removíveis.
        let all = c.modelSetsRemovable(keeping: [], on: v).map(\.id)
        XCTAssertTrue(all.contains("foundation"))
    }

    func testVersionParsingAndOrdering() {
        XCTAssertEqual(MacOSVersion(string: "15.1"), MacOSVersion(15, 1))
        XCTAssertNil(MacOSVersion(string: "15.x"))
        XCTAssertNil(MacOSVersion(string: "15..1"))
        XCTAssertNil(MacOSVersion(string: "15."))
        XCTAssertNil(MacOSVersion(string: ""))
        XCTAssertLessThan(MacOSVersion(15, 4), MacOSVersion(26, 0))
    }
}
