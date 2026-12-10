import AppKit
import Darwin
import Foundation
import MacVeyraCore

/// Apps e conteúdos que vêm com o Mac mas não fazem parte do macOS: dá para remover sem
/// afetar o sistema e baixar de novo pela App Store quando quiser. Vão para a Lixeira pelo
/// Finder, que pede a senha (são do sistema) e permite "Pôr de volta".
public enum OptionalAppleContent {
    public struct Item: Identifiable, Sendable, Hashable {
        public var id: String { path }
        public var path: String
        public var title: LocalizedText
        public var detail: LocalizedText
        /// Identificador do app (vazio para pastas de conteúdo).
        public var bundleID: String
        public var bytes: Int64
    }

    struct Candidate {
        var path: String
        var bundleID: String?
        var title: LocalizedText
        var detail: LocalizedText
    }

    private static let reinstall = LocalizedText(ptBR: "Dá para baixar de novo, de graça, pela App Store.",
                                                 en: "You can download it again for free from the App Store.")

    static let candidates: [Candidate] = [
        Candidate(path: "/Applications/GarageBand.app", bundleID: "com.apple.garageband10",
                  title: LocalizedText(ptBR: "GarageBand", en: "GarageBand"), detail: reinstall),
        Candidate(path: "/Library/Application Support/GarageBand", bundleID: nil,
                  title: LocalizedText(ptBR: "Instrumentos e sons do GarageBand", en: "GarageBand instruments and sounds"),
                  detail: LocalizedText(ptBR: "Só servem para o GarageBand e o Logic. Voltam ao abrir o GarageBand de novo.",
                                        en: "Only used by GarageBand and Logic. They come back when you open GarageBand again.")),
        Candidate(path: "/Library/Audio/Apple Loops/Apple", bundleID: nil,
                  title: LocalizedText(ptBR: "Loops de áudio da Apple", en: "Apple audio loops"),
                  detail: LocalizedText(ptBR: "Trechos de música usados pelo GarageBand e pelo Logic.",
                                        en: "Music snippets used by GarageBand and Logic.")),
        Candidate(path: "/Applications/iMovie.app", bundleID: "com.apple.iMovieApp",
                  title: LocalizedText(ptBR: "iMovie", en: "iMovie"), detail: reinstall),
        Candidate(path: "/Applications/Keynote.app", bundleID: "com.apple.iWork.Keynote",
                  title: LocalizedText(ptBR: "Keynote", en: "Keynote"), detail: reinstall),
        Candidate(path: "/Applications/Pages.app", bundleID: "com.apple.iWork.Pages",
                  title: LocalizedText(ptBR: "Pages", en: "Pages"), detail: reinstall),
        Candidate(path: "/Applications/Numbers.app", bundleID: "com.apple.iWork.Numbers",
                  title: LocalizedText(ptBR: "Numbers", en: "Numbers"), detail: reinstall),
    ]

    /// Identificadores dos apps opcionais da lista.
    public static var bundleIDs: Set<String> { Set(candidates.compactMap(\.bundleID)) }

    /// O que existe neste Mac, com o espaço ocupado. Lento em pastas grandes: chame fora da main.
    public static func scan() -> [Item] {
        candidates.compactMap { c in
            guard isExpected(c) else { return nil }
            let size = CacheCleaner.allocatedSize(c.path)
            guard size > 0 else { return nil }
            return Item(path: c.path, title: c.title, detail: c.detail, bundleID: c.bundleID ?? "", bytes: size)
        }
    }

    /// Confere que o item é exatamente o esperado: pasta de verdade (sem link) e, para apps,
    /// o identificador da Apple.
    static func isExpected(_ c: Candidate) -> Bool {
        var info = stat()
        guard lstat(c.path, &info) == 0, info.st_mode & S_IFMT == S_IFDIR else { return false }
        if let id = c.bundleID { return Bundle(path: c.path)?.bundleIdentifier == id }
        return true
    }

    /// `true` enquanto o app (ou o GarageBand, para os sons) estiver aberto.
    public static func isInUse(_ item: Item) -> Bool {
        let ids = item.bundleID.isEmpty ? ["com.apple.garageband10", "com.apple.logic10"] : [item.bundleID]
        return ids.contains { !NSRunningApplication.runningApplications(withBundleIdentifier: $0).isEmpty }
    }

    /// Manda os itens para a Lixeira pelo Finder, num pedido só. Só caminhos da lista fixa acima.
    public static func moveToTrash(_ items: [Item]) throws {
        let paths = try items.map { item -> String in
            guard let c = candidates.first(where: { $0.path == item.path }), isExpected(c) else {
                throw AppRemovalSupport.FinderTrashError.notAnApp
            }
            return c.path
        }
        try AppRemovalSupport.finderDelete(paths)
    }
}
