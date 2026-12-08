# DebloatCore — macOS Debloat & Apple Intelligence Controls

**Take control of your Mac.**

**[Download DebloatCore 1.0.0 (build 5)](https://github.com/Anglersondev/DebloatCore/releases/latest)** · macOS 14+ on Apple silicon

DebloatCore is a free, native macOS debloat tool for Apple silicon. Review macOS background services and create configuration profiles to disable selected Apple Intelligence features on your Mac.

## Download

Get the DMG from the [latest GitHub release](https://github.com/Anglersondev/DebloatCore/releases/latest). Open the disk image and drag DebloatCore into Applications. The app requires macOS 14 or later on Apple silicon.

The current DMG contains an ad hoc signed build for evaluation. macOS may show a Gatekeeper warning. The release includes a SHA-256 checksum so you can verify the download.

## What you can do

- **Diagnose resource use.** Inspect memory pressure, swap, file cache, CPU, storage and power. See what developers' tools, browsers and other processes use. Recommendations cite local measurements.
- **Preview changes.** Browse 307 launchd labels in 26 categories, check individual services, then select **Review and apply** to check eligibility. A lock indicates a SIP requirement. Services without a lock still need an observable state and a safe way to restore it. The catalog includes entries that still need validation for specific macOS builds.
- **Build a configuration profile.** Select Apple Intelligence features and privacy restrictions, then generate, inspect, validate and export a local `.mobileconfig`. The effect depends on the macOS version, device and deployment channel. Some restrictions require MDM or supervision. [How to Disable Apple Intelligence Features on Mac](docs/APPLE_INTELLIGENCE.md)
- **Manage optimization profiles.** Use or duplicate any of 13 built-in profiles, including Safe, Balanced, AI Free and a heavy multitasking profile for Codex, Claude, Canva and browsers. Import and export typed JSON profiles, save local backups and restore earlier versions.
- **Uninstall with recovery.** Move eligible third-party apps to private quarantine and restore them from History. Associated settings and files stay in place.
- **Return to previous settings.** The **System defaults** option opens History and restore to undo changes recorded by DebloatCore.
- **Review and restore changes.** The transaction journal records prior state before any change and verifies the result. The Recovery Center detects interrupted transactions and exposes recovery options.

DebloatCore runs locally with no telemetry. It preserves SIP, FileVault and Gatekeeper. System-level changes require an administrative helper, which is still in development. See the [42-section status matrix](docs/STATUS.md), [compatibility record](COMPATIBILITY.json) and [validation guide](docs/VALIDACAO.md).

## Language

DebloatCore opens in English by default. To use Brazilian Portuguese, open **Settings** in the sidebar and set **App language** to **Português (Brasil)**.

## Build on Apple silicon

Requires macOS 14 or later on Apple silicon and Xcode 15.3 or later, or a compatible Swift 5.10+ toolchain for builds. Run the XCTest suite with full Xcode.

```bash
swift build
swift test
swift run DebloatCoreApp
swift run debloatcore memory
swift run debloatcore plan balanced
scripts/build_app.sh
scripts/make_dmg.sh
```

The scripts create an ad hoc signed `DebloatCore.app`, a `DebloatCore-<version>.dmg` disk image and `SHA256SUMS.txt` in `dist/`. Developer ID and notarization are required for a signed, notarized public distribution.

Existing scripts can keep using `swift run macveyra` and `swift run MacVeyraApp`. The existing bundle identifier, local data directory and profile identifiers stay in use.

## Português

O DebloatCore mede o uso de recursos do Mac, explica as recomendações e mostra a prévia de ajustes. O MobileConfig Studio gera perfis localmente para restringir recursos selecionados da Apple Intelligence. O efeito depende da versão do macOS, do dispositivo e do canal de implantação. O app abre em inglês. Para mudar, escolha Português (Brasil) em Settings → App language. [Validação e instalação](docs/VALIDACAO.md)
