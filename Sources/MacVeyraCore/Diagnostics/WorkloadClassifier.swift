import Foundation

/// Classifica a identidade observada do executável, sem consultar argumentos,
/// variáveis de ambiente, abas ou arquivos do usuário.
public enum WorkloadClassifier {
    public enum Browser: String, Hashable, Sendable {
        case safari = "Safari"
        case chrome = "Google Chrome"
        case chromium = "Chromium"
        case firefox = "Firefox"
        case edge = "Microsoft Edge"
        case brave = "Brave"
        case opera = "Opera"
        case vivaldi = "Vivaldi"
        case webKit = "WebKit"
    }

    public enum Tool: String, Hashable, Sendable {
        case codex = "Codex"
        case claude = "Claude"
        case claudeCode = "Claude Code"
        case xcode = "Xcode"
        case simulator = "Simulator"
        case swift = "Swift"
        case node = "Node.js"
        case packageManager = "npm / pnpm / Yarn"
        case python = "Python"
        case docker = "Docker"
        case git = "Git"
        case homebrew = "Homebrew"
    }

    private static func bundleName(_ path: String?) -> String? {
        path.map { (($0 as NSString).lastPathComponent as NSString).deletingPathExtension.lowercased() }
    }

    public static func browser(executable: String?, appBundle: String?) -> Browser? {
        switch bundleName(appBundle) {
        case "safari", "safari technology preview": return .safari
        case "google chrome", "google chrome beta", "google chrome canary", "google chrome dev": return .chrome
        case "chromium": return .chromium
        case "firefox", "firefox developer edition", "firefox nightly": return .firefox
        case "microsoft edge", "microsoft edge beta", "microsoft edge canary": return .edge
        case "brave browser", "brave browser beta", "brave browser nightly": return .brave
        case "opera", "opera gx": return .opera
        case "vivaldi": return .vivaldi
        default: break
        }
        if let path = executable, path.hasPrefix("/System/"), path.contains("/WebKit.framework/") {
            return .webKit
        }
        return nil
    }

    public static func developer(executable: String?, appBundle: String?) -> Tool? {
        let command = executable.map { ($0 as NSString).lastPathComponent.lowercased() }
        switch command {
        case "xcodebuild": return .xcode
        case "swift", "swiftc", "swift-frontend", "swift-build", "swift-test", "swift-package", "sourcekit-lsp": return .swift
        case "simctl", "coresimulatorservice": return .simulator
        case "git": return .git
        case "brew": return .homebrew
        default: break
        }
        switch bundleName(appBundle) {
        case "codex": return .codex
        case "claude": return .claude
        case "xcode", "xcode-beta": return .xcode
        case "simulator": return .simulator
        case "docker": return .docker
        default: break
        }
        switch command {
        case "codex": return .codex
        case "claude": return .claudeCode
        case "node": return .node
        case "npm", "npm-cli.js", "pnpm", "yarn": return .packageManager
        case "docker", "dockerd", "com.docker.backend": return .docker
        case let name? where name.range(of: #"^python([23](\.[0-9]+)*)?$"#, options: .regularExpression) != nil:
            return .python
        default: return nil
        }
    }
}
