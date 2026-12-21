import XCTest
@testable import MacVeyraCore

final class UpstreamTests: XCTestCase {
    private let day: TimeInterval = 86_400

    func testBundledSourcesLoadWithCredits() throws {
        let catalog = try UpstreamCatalog.loadBundled()
        XCTAssertGreaterThanOrEqual(catalog.sources.count, 14)
        XCTAssertEqual(Set(catalog.sources.map(\.id)).count, catalog.sources.count)
        for source in catalog.sources {
            XCTAssertFalse(source.name.isEmpty, source.id)
            XCTAssertFalse(source.usedFor.ptBR.isEmpty, source.id)
            XCTAssertFalse(source.usedFor.en.isEmpty, source.id)
            XCTAssertNotNil(source.repository, source.id)
            XCTAssertEqual(source.track, .both, source.id)
        }
    }

    /// Só projetos MIT podem ter código adaptado; os demais entram só como ideia ou consulta.
    func testOnlyMITSourcesAreMarkedAsAdaptedCode() throws {
        for source in try UpstreamCatalog.loadBundled().sources where source.relation == .adapted {
            XCTAssertEqual(source.license, "MIT", source.id)
        }
    }

    func testRejectsRepositoryThatCouldPointElsewhere() {
        for bad in ["owner", "a/b/c", "../x", "a/..", "a/b?x=1", "a/b#c", "a /b", "dono/nome%2F", "a/"] {
            XCTAssertFalse(UpstreamSource.isValidRepository(bad), bad)
        }
        for good in ["tw93/Mole", "undergroundwires/privacy.sexy", "OleksandrKrupko/mac-os-debloat", "a_b/c-d.e"] {
            XCTAssertTrue(UpstreamSource.isValidRepository(good), good)
        }
        let json = #"{"schemaVersion":1,"testedMacOS":"27.3","sources":[{"id":"x","name":"X","author":"","repository":"a/b/c","license":"MIT","relation":"adapted","track":"both","reviewedAt":"2026-12-08T00:00:00Z","usedFor":{"pt-BR":"x","en":"x"}}]}"#
        XCTAssertThrowsError(try UpstreamCatalog.decode(Data(json.utf8)))
    }

    func testPendingNewsStartsAfterReviewAndAfterMarkedAsSeen() throws {
        let source = try sampleSource()
        let base = source.reviewedAt
        let url = URL(string: "https://github.com/a/b")!
        let status = UpstreamStatus(
            releases: [UpstreamRelease(tag: "v1", title: "v1", notes: "", url: url, date: base - day, isPrerelease: false),
                       UpstreamRelease(tag: "v2", title: "v2", notes: "", url: url, date: base + day, isPrerelease: false)],
            commits: [UpstreamCommit(sha: "aaa", message: "old", url: url, date: base - day),
                      UpstreamCommit(sha: "bbb", message: "new", url: url, date: base + 2 * day)])

        let fresh = UpstreamNews.pending(for: source, status: status, acknowledgedAt: nil)
        XCTAssertEqual(fresh.releases.map(\.tag), ["v2"])
        XCTAssertEqual(fresh.commits.map(\.sha), ["bbb"])
        XCTAssertEqual(fresh.newestDate, base + 2 * day)

        let seen = UpstreamNews.pending(for: source, status: status, acknowledgedAt: fresh.newestDate)
        XCTAssertTrue(seen.isEmpty)
    }

    func testFailedCheckKeepsNewsAlreadyFound() throws {
        let url = URL(string: "https://github.com/a/b")!
        let commit = UpstreamCommit(sha: "bbb", message: "new", url: url, date: Date())
        let old = UpstreamReport(checkedAt: Date(), statuses: ["x": UpstreamStatus(commits: [commit])])
        let failed = UpstreamReport(checkedAt: Date(), statuses: ["x": UpstreamStatus(problem: .rateLimited(until: nil))])
        let merged = old.merging(failed)
        XCTAssertEqual(merged.statuses["x"]?.commits, [commit])
        XCTAssertEqual(merged.statuses["x"]?.problem, .rateLimited(until: nil))

        let gone = old.merging(UpstreamReport(checkedAt: Date(), statuses: ["x": UpstreamStatus(problem: .notFound)]))
        XCTAssertEqual(gone.statuses["x"]?.commits, [])
    }

    func testPartialCheckCombinesFreshReleasesWithCachedCommits() {
        let url = URL(string: "https://github.com/a/b")!
        let date = Date()
        let previous = UpstreamCommit(sha: "aaa", message: "Cached", url: url, date: date - day)
        let release = UpstreamRelease(tag: "v2", title: "Update", notes: "", url: url, date: date, isPrerelease: false)
        let old = UpstreamReport(checkedAt: date - day, statuses: ["x": UpstreamStatus(commits: [previous])])
        let partial = UpstreamReport(checkedAt: date, statuses: ["x": UpstreamStatus(releases: [release], problem: .failed)])
        let merged = old.merging(partial).merging(partial)
        XCTAssertEqual(merged.statuses["x"]?.releases, [release])
        XCTAssertEqual(merged.statuses["x"]?.commits, [previous])
        XCTAssertEqual(merged.statuses["x"]?.problem, .failed)
    }

    func testSummaryListsReleasesAndCommitsWithLinks() throws {
        let source = try sampleSource()
        let url = URL(string: "https://github.com/a/b/releases/tag/v2")!
        let news = UpstreamNews(source: source,
                                releases: [UpstreamRelease(tag: "v2", title: "v2", notes: "", url: url,
                                                           date: source.reviewedAt + day, isPrerelease: false)],
                                commits: [UpstreamCommit(sha: "1234567890", message: "Fix cache", url: url,
                                                         date: source.reviewedAt + day)],
                                hasMoreCommits: true)
        let text = UpstreamSummary.markdown(news: [news], macOS: ("27.3 (26C5056a)", MacOSVersion(27, 3)), appVersion: "1.0")
        XCTAssertTrue(text.contains("## X (MIT)"))
        XCTAssertTrue(text.contains(url.absoluteString))
        XCTAssertTrue(text.contains("1234567: Fix cache"))
        XCTAssertTrue(text.contains("https://github.com/a/b/commits"))
        XCTAssertTrue(text.contains("27.3 (26C5056a)"))
        XCTAssertTrue(text.contains(source.reviewedAt.ISO8601Format()))
        XCTAssertTrue(text.contains((source.reviewedAt + day).ISO8601Format()))
    }

    func testBuildComparisonWithinTheSamePublicVersion() throws {
        let installed = try XCTUnwrap(AppReleaseVersion(tag: "v1.0-build9"))
        let previous = try XCTUnwrap(AppReleaseVersion(tag: "v1.0.0-build8"))
        let later = try XCTUnwrap(AppReleaseVersion(tag: "v1.0-build10"))
        XCTAssertEqual(installed.status(comparedTo: installed), .current)
        XCTAssertEqual(previous.status(comparedTo: installed), .installedIsNewer)
        XCTAssertEqual(later.status(comparedTo: installed), .updateAvailable)
    }

    func testTagsWithoutBuildStillComparePublicVersions() throws {
        let installed = try XCTUnwrap(AppReleaseVersion(tag: "v1.0-build9"))
        let same = try XCTUnwrap(AppReleaseVersion(tag: "v1.0"))
        let later = try XCTUnwrap(AppReleaseVersion(tag: "v1.1"))
        XCTAssertEqual(same.status(comparedTo: installed), .buildUnknown)
        XCTAssertEqual(later.status(comparedTo: installed), .updateAvailable)
        for invalid in ["v1.0-build", "v1.0-build0", "v1.0-build-1", "v1.0-build9-build10", "nightly"] {
            XCTAssertNil(AppReleaseVersion(tag: invalid))
        }
    }

    func testNewMinorReleaseAdvancesThePublicVersionAndUpdateSequence() throws {
        let installed = try XCTUnwrap(AppReleaseVersion(tag: "v1.0-build10"))
        let current = try XCTUnwrap(AppReleaseVersion(tag: AppIdentity.releaseTag))
        XCTAssertGreaterThan(current.version, installed.version)
        XCTAssertGreaterThan(AppIdentity.updateSequence, try XCTUnwrap(installed.build))
        XCTAssertEqual(current.status(comparedTo: installed), .updateAvailable)
    }

    private func sampleSource() throws -> UpstreamSource {
        let json = #"{"schemaVersion":1,"testedMacOS":"27.3","sources":[{"id":"x","name":"X","author":"","repository":"a/b","license":"MIT","relation":"adapted","track":"both","reviewedAt":"2026-12-08T00:00:00Z","usedFor":{"pt-BR":"x","en":"x"}}]}"#
        return try XCTUnwrap(UpstreamCatalog.decode(Data(json.utf8)).sources.first)
    }
}
