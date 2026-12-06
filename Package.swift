// swift-tools-version:5.10
// MacVeyra — macOS Optimizer & Debloat
import PackageDescription

let package = Package(
    name: "MacVeyra",
    defaultLocalization: "pt-BR",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "MacVeyraCore", targets: ["MacVeyraCore"]),
        .library(name: "MacVeyraSystem", targets: ["MacVeyraSystem"]),
        .executable(name: "macveyra", targets: ["macveyra-cli"]),
        .executable(name: "MacVeyra", targets: ["MacVeyraApp"]),
    ],
    targets: [
        // Núcleo sem dependência de UI: catálogo, operações tipadas, segurança,
        // compatibilidade, planejamento, diário de transações, restauração e mobileconfig.
        .target(
            name: "MacVeyraCore",
            resources: [.process("Resources")]
        ),
        // Sondas reais do sistema (Mach, libproc, IOKit, launchd) e backend de execução.
        .target(
            name: "MacVeyraSystem",
            dependencies: ["MacVeyraCore"],
            linkerSettings: [.linkedFramework("IOKit")]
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
