// swift-tools-version:5.10
// DebloatCore — macOS Debloat & Apple Intelligence Controls
import PackageDescription

let package = Package(
    name: "DebloatCore",
    defaultLocalization: "pt-BR",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "MacVeyraCore", targets: ["MacVeyraCore"]),
        .library(name: "MacVeyraSystem", targets: ["MacVeyraSystem"]),
        // App and CLI filenames must also differ on case-insensitive volumes.
        .executable(name: "debloatcore", targets: ["macveyra-cli"]),
        .executable(name: "DebloatCoreApp", targets: ["MacVeyraApp"]),
        // Keep the SwiftPM entry points used by existing installations and scripts.
        .executable(name: "macveyra", targets: ["macveyra-cli"]),
        .executable(name: "MacVeyraApp", targets: ["MacVeyraApp"]),
    ],
    targets: [
        // Núcleo sem dependência de UI: catálogo, operações tipadas, segurança,
        // compatibilidade, planejamento, diário de transações, restauração e mobileconfig.
        .target(
            name: "MacVeyraCore",
            resources: [.process("Resources")]
        ),
        // Interfaces PRIVADAS da Apple (Unified Asset Framework), isoladas aqui, resolvidas em
        // tempo de execução e usadas só por escolha explícita do usuário.
        .target(
            name: "MacVeyraExperimental",
            linkerSettings: [.linkedFramework("Foundation")]
        ),
        // Sondas reais do sistema (Mach, libproc, IOKit, launchd) e backend de execução.
        .target(
            name: "MacVeyraSystem",
            dependencies: ["MacVeyraCore", "MacVeyraExperimental"],
            linkerSettings: [.linkedFramework("IOKit"), .linkedFramework("CoreGraphics"),
                             .linkedFramework("SystemConfiguration"), .linkedFramework("Security"),
                             .linkedFramework("ServiceManagement")]
        ),
        .executableTarget(
            name: "macveyra-cli",
            dependencies: ["MacVeyraCore", "MacVeyraSystem"]
        ),
        .executableTarget(
            name: "MacVeyraApp",
            dependencies: ["MacVeyraCore", "MacVeyraSystem"]
        ),
        .testTarget(
            name: "MacVeyraCoreTests",
            dependencies: ["MacVeyraCore"]
        ),
    ]
)
