<p align="center">
  <img src="Assets/AppIcon.png" width="128" height="128" alt="DebloatCore app icon">
</p>

<h1 align="center">DebloatCore — free Mac cleaner and macOS debloat tool</h1>

<p align="center">
  <strong>Free up disk space, uninstall apps, and take control of what runs in the background.</strong><br>
  Apple silicon (M1 or newer) · macOS 14 Sonoma or later · English and Brazilian Portuguese
</p>

<p align="center">
  <a href="https://github.com/Anglersondev/DebloatCore/releases/download/v1.1.1-build12/DebloatCore-1.1.1.dmg"><strong>Download DebloatCore 1.1.1</strong></a>
  · <a href="https://github.com/Anglersondev/DebloatCore/releases/tag/v1.1.1-build12">Release notes and checksums</a>
  · <a href="https://anglersondev.github.io/DebloatCore/">Website</a>
  · <a href="https://anglersondev.github.io/DebloatCore/pt/">Português</a>
  · <a href="https://pixgg.com/Anglerson">Support DebloatCore</a>
</p>

DebloatCore is a free macOS app for Apple silicon Macs. Use it to clean caches, find large and duplicate files, uninstall apps and their leftovers, review background services, and export Apple Intelligence restrictions. Preview system changes and use **History and restore** to undo changes recorded by the app.

Diagnostics and cleanup run on your Mac. DebloatCore is free and requires no account. It sends no telemetry.

[![DebloatCore 1.1 Dashboard with memory pressure, CPU, disk space, battery and shortcuts to Optimize and Storage](docs/screenshots/dashboard.png)](docs/screenshots/dashboard.png)

## What's new in 1.1.1

- **Safer cleanup.** Caches of open browsers and editors stay in place, and you can see the largest items in each group before cleaning.
- **Better duplicate search.** Cloud-only files are never downloaded, one copy always stays, and large selections no longer freeze the window.
- **Crash reports stay on.** Built-in profiles preserve the macOS services that record crashes and hangs. **System health** shows when they are off and how to turn them back on.
- **Clearer interface.** Storage is split into tabs, Dashboard readings open their module, and previews and History explain each change in plain language.

[Full DebloatCore 1.1.1 release notes](https://github.com/Anglersondev/DebloatCore/releases/tag/v1.1.1-build12)

## Screenshots

| Deep Debloat | Apple Intelligence |
| --- | --- |
| [![Deep Debloat with service descriptions, risk levels and availability filters](docs/screenshots/deep-debloat.png)](docs/screenshots/deep-debloat.png) | [![Apple Intelligence with tabs for profile restrictions and downloaded models](docs/screenshots/apple-intelligence.png)](docs/screenshots/apple-intelligence.png) |

DebloatCore 1.1 on macOS 27.3 with example readings.

## Guides

- [How to disable Apple Intelligence on a Mac](https://anglersondev.github.io/DebloatCore/disable-apple-intelligence-mac/)
- [How to debloat macOS without breaking it](https://anglersondev.github.io/DebloatCore/debloat-macos/)
- [How to free up disk space on a Mac](https://anglersondev.github.io/DebloatCore/free-up-disk-space-mac/)
- [How to completely uninstall an app on a Mac](https://anglersondev.github.io/DebloatCore/uninstall-apps-mac/)

Em português: [Apple Intelligence](https://anglersondev.github.io/DebloatCore/pt/desativar-apple-intelligence-mac/) · [debloat do macOS](https://anglersondev.github.io/DebloatCore/pt/debloat-macos/) · [liberar espaço](https://anglersondev.github.io/DebloatCore/pt/liberar-espaco-mac/) · [desinstalar apps](https://anglersondev.github.io/DebloatCore/pt/desinstalar-apps-mac/)

## Features

### Debloat macOS
- **Disable background services (launchd).** Browse 307 macOS services in 26 categories, with plain-language descriptions such as "Sends usage and crash data to Apple" or "Siri suggestions from the internet".
- **13 ready-made profiles:** Safe, Balanced, AI Free, Maximum Privacy, Battery Saver, Workstation and more. Preview exactly what changes before you apply.
- **Check after restart.** See which services macOS turned back on after a reboot or update, and turn them off again in one click.
- **Keep your profile after restarting** with an optional login item that runs as your user, never as root.
- **SIP-aware.** DebloatCore never disables System Integrity Protection. Services that need SIP off are clearly marked, with a guide that explains the risks first.

### Turn off Apple Intelligence
- **Generate a `.mobileconfig` profile** to disable selected Apple Intelligence features: Siri, ChatGPT extensions, Writing Tools, Genmoji, Image Playground, notification summaries and more. [How to disable Apple Intelligence on Mac](docs/APPLE_INTELLIGENCE.md)
- **Inspect downloaded AI models** and request removal where the macOS asset service permits it (experimental).

### Mac cleaner and storage
- **One-click cleanup** of app caches, old logs, Xcode DerivedData, simulator caches, npm, pip, pnpm, Bun, Gradle, Cargo and Go caches, old iOS updates and leftover macOS installers.
- **Shows what gets removed before cleaning**, and how much free space you gained.
- **Disk analyzer**, **large file finder** and **duplicate file finder**.
- **Optional Apple apps:** remove GarageBand and its sound library, iMovie, Keynote, Pages and Numbers. Restore them anytime with Put Back or from the App Store.

### App uninstaller
- **Uninstall Mac apps completely**, including caches, preferences and app data, with recoverable quarantine.
- Removes App Store apps and package installs through Finder, with Put Back support.
- Homebrew packages and `.pkg` receipts.

### Performance and monitoring
- Memory pressure, swap, CPU, energy and battery.
- **Open apps manager:** send an app to efficiency cores, freeze it temporarily, or quit forgotten apps automatically.
- **Developer tools:** AI agent sessions (Claude Code, Codex, Gemini CLI, Cursor), duplicated MCP servers and likely memory leaks.
- **Background items audit:** login items, launch agents, app extensions and privileged helpers.
- **Performance observations:** record a 60-second baseline and compare memory and swap under the same workload after a change.

### Safe by design
- Supported system changes are recorded with their previous state so you can **undo them from History**.
- Commands that need an administrator password are shown for you to copy, never run silently.
- SIP, FileVault and Gatekeeper stay on.
- **After a macOS update**, DebloatCore shows which services macOS turned back on and which settings it undid, and puts them back with one click.

## Source updates

Open **Updates** to check the current DebloatCore release and to see public releases and commits from all 15 reference projects. With automatic checks enabled, source checks refresh about every six hours while the window stays open. Use **Check sources** to check on demand and **Copy review summary** to copy a report with direct links to the changes.

[![Updates showing the installed build, coverage of the 15 source projects and the review summary controls](docs/screenshots/updates.png)](docs/screenshots/updates.png)

## Download and install

1. Download `DebloatCore-1.1.1.dmg` from the [DebloatCore 1.1.1 release](https://github.com/Anglersondev/DebloatCore/releases/tag/v1.1.1-build12).
2. Open the DMG and drag **DebloatCore** to **Applications**.
3. The app is ad hoc signed. If Gatekeeper flags it, see [Apple’s guidance for opening an app](https://support.apple.com/en-us/102445).
4. To verify the DMG, download `SHA256SUMS.txt` to the same folder and run `shasum -a 256 --ignore-missing -c SHA256SUMS.txt` from that folder.

**Requirements:** a Mac with Apple silicon (M1 or later) and macOS 14 Sonoma or later.

The app follows your system language (English or Brazilian Portuguese). You can change it in **Settings › App language**.

## FAQ

**Is it safe to debloat macOS?**
DebloatCore shows a preview of every change, blocks protected system services, never turns off SIP and keeps a history you can restore from. Start with the Safe or Balanced profile.

**How do I turn off Apple Intelligence on my Mac?**
Open **Apple Intelligence** in DebloatCore, select the features to restrict, and export the configuration profile. Install it from **System Settings › General › Device Management**. Removing the profile lifts the restrictions it applied. Available restrictions depend on the macOS version and how the Mac is managed. [Apple’s restrictions reference](https://developer.apple.com/documentation/devicemanagement/restrictions)

**How do I free up space on my Mac?**
Use **Storage › Cleanup** to remove caches and leftovers that apps recreate on their own, then check **Large files**, **Duplicates** and **Optional Apple apps**.

**How do I uninstall an app completely on Mac?**
Open **Uninstaller**, pick the app and review the related files DebloatCore found. The app and its files go to a recoverable quarantine or to the Trash.

**Does DebloatCore collect data?**
DebloatCore does not send telemetry or require an account. Its optional source-update check retrieves public project metadata from GitHub.

## Command line

The app bundle includes a `debloatcore` command-line tool:

```bash
debloatcore memory            # memory pressure and top apps
debloatcore plan balanced     # preview a profile (changes nothing)
debloatcore leaks             # AI agent sessions and likely leaks
debloatcore reapply           # services macOS turned back on
```

## Build from source

Requires macOS 14 or later on Apple silicon and Swift 5.10 or later (Command Line Tools are enough to build).

```bash
swift build
scripts/build_app.sh   # creates dist/DebloatCore.app (ad hoc signed)
scripts/make_dmg.sh    # creates dist/DebloatCore-1.1.1.dmg and SHA256SUMS.txt
```

More details: [architecture](docs/ARCHITECTURE.md), [status](docs/STATUS.md), [validation guide](docs/VALIDACAO.md), [changelog](CHANGELOG.md).

## License

DebloatCore is free software under the [GNU General Public License v3.0](LICENSE).
You can use, change and share it. If you distribute a modified version, you must share its source code under the same license.
Code adapted from MIT-licensed projects keeps its original notices in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

## Credits

DebloatCore stands on the work of these open projects. Thank you to every author.
Code was adapted only from MIT-licensed projects, with their notices kept in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
From the other projects, only ideas were used, rebuilt from scratch without copying code.

| Project | Author | License | How | Used for |
| --- | --- | --- | --- | --- |
| [mac-os-debloat](https://github.com/OleksandrKrupko/mac-os-debloat) | Oleksandr Krupko | MIT | Adapted code | Deep Debloat service catalog, presets and re-applying the profile at login |
| [RemoveMacAI](https://github.com/omlahore/RemoveMacAI) | omlahore | MIT | Adapted code | Apple Intelligence controls, privacy tweaks and AI model removal |
| [pared](https://github.com/4evy/pared) | 4evy | MIT | Adapted code | Map of Apple's AI models and blocking new downloads (via RemoveMacAI) |
| [PureMac](https://github.com/momenbasel/PureMac) | PureMac Contributors | MIT | Adapted code | Cleanup categories, developer caches, orphans, duplicates and large files |
| [Leftovers](https://github.com/arpwal/leftovers) | Arpit Agarwal | MIT | Adapted code | Likely memory leak detector and AI agent sessions |
| [machete](https://github.com/rayone/machete) | Machete Contributors | MIT | Adapted code | Turning off system extensions with restore |
| [Mole](https://github.com/tw93/Mole) | tw93 | GPL-3.0 | Idea only, rebuilt from scratch | Disk analyzer and password-free maintenance |
| [Pearcleaner](https://github.com/alienator88/Pearcleaner) | alienator88 | Apache-2.0 + Commons Clause | Idea only, rebuilt from scratch | Orphaned file search, Homebrew and installed .pkg packages |
| [KnockKnock](https://github.com/objective-see/KnockKnock) | Objective-See | GPL-3.0 | Idea only, rebuilt from scratch | Startup and background items in 11 categories |
| [privacy.sexy](https://github.com/undergroundwires/privacy.sexy) | undergroundwires | AGPL-3.0 | Consulted | Reference for checking privacy tweaks |
| [AppWrangler](https://github.com/IntarsO/AppWrangler) | IntarsO | GPL-2.0 | Idea only, rebuilt from scratch | Moving apps to efficiency cores and freezing idle apps |
| [GreenRAM](https://github.com/lwj1994/greenram) | lwj1994 | None declared | Idea only, rebuilt from scratch | Quitting forgotten apps automatically, with an exception list |
| [Desolarium](https://github.com/ut0mt8/Desolarium) | ut0mt8 | None declared | Consulted | Consulted about Liquid Glass. Its technique was left out because it needs code injection with SIP off |
| [ProfileManifests](https://github.com/ProfileManifests/ProfileManifests) | ProfileManifests | None declared | Consulted | Checking configuration profile (.mobileconfig) keys |
| [macos-debloater](https://github.com/blessed0x/macos-debloater) | blessed0x | None declared | Idea only, rebuilt from scratch | Sleep settings (pmset) shown as a command to copy |

The app lists the same credits under **Updates**, and shows when one of these projects publishes something new.
