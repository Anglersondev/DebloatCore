# Changelog

## 1.1.2 (build 4)

- New **RAM savings** screen. Measure the Mac without and with the debloat, even across a restart, and see whether it really uses less memory. The result separates the memory freed by services you turned off from the change in the whole Mac, and says so when the difference is too small to prove anything.
- The screen warns when the two measurements aren't comparable, for example with different apps open, and lists services that are turned off but still running.
- While RAM savings is open, the app's regular sampling stops. It takes one light reading every 10 seconds and shows DebloatCore's own CPU and memory use. An estimate shows how much each profile could free before you apply it.
- New **Go back to macOS defaults** option in Optimize now and in History. It works without a backup and without History: services return to the state Apple ships and the settings DebloatCore changes return to their defaults. Settings you customized yourself stay as they are. You see every change first, and the restore can be undone from History.
- System services turned off outside your account need an administrator password. DebloatCore shows the command to copy. It also warns when the mac-os-debloat startup item is installed, since it would turn services off again.
- After going back to defaults, the login check no longer turns those services off again.
- Applying or restoring many services is faster.
- Downloaded AI models: sizes come from the macOS inventory, so installed sets no longer show as empty and unknown sizes say so. Removing the foundation models warns that other apps using Apple's on-device model are affected.
- The disk analyzer can measure a folder again and show what grew, shrank or appeared.
- Leftovers never lists password manager data, and shows Terminal commands that point to removed apps.
- Profile instructions explain that Lockdown Mode blocks manual installation.
- Command line: new `savings` and `factory-defaults` commands. `reapply` returns an error code when a service fails.
- Reviewed the latest changes in mac-os-debloat, RemoveMacAI, pared, PureMac and Mole.

## 1.1.1 (build 3)

- Cleanup keeps the caches of open apps even when they use another folder name, such as Google, Firefox, Brave, Edge, Arc and JetBrains, along with their updater caches. The mise tool state is preserved, and the Poetry cache is counted once.
- Cleanup lists the largest items in each group before you clean.
- Large and duplicate file search skips files stored only in iCloud or another cloud drive, so a search no longer downloads them. At least one copy of every duplicate group always stays, checked again on disk before moving files to the Trash.
- Selecting many duplicates and moving them to the Trash no longer freezes the window. Emptying the Trash also runs in the background.
- Built-in profiles, bulk selection and automatic reapplication preserve the macOS services that record crashes, hangs and system statistics. System health and the Dashboard recommendations show when crash reporting is off and how to turn it back on.
- Older custom profiles and backups that include a newly preserved service still open. The service is left out of the profile.
- Automatic quit for forgotten apps keeps working while the DebloatCore window is in the background or minimized.
- The notice that macOS undid your changes is now shown in Deep Debloat and Updates.
- Leftovers from an app removed during the current session show up in the next search. The disk analyzer marks folders it could not measure in full.
- Storage has separate tabs for cleanup, files, apps and leftovers, and disk. Dashboard readings open their module, and warn about low disk space and low battery.
- Previews and History describe each change in plain language next to the technical command. History uses clear status labels and reports records it could not read.
- Disk and file sizes use the same units as Finder. Temperature uses plain words.
- Restoring a profile from History clears it as the last applied profile.
- Reviewed the latest changes in RemoveMacAI, PureMac and Mole.

## 1.1.0 (build 2)

- Redesigned the Dashboard around CPU, memory, startup disk and energy readings, with shortcuts to Optimize and Storage and a banner for pending updates.
- Added an optional menu bar monitor with CPU, memory pressure and startup disk readings. Live sampling runs while its panel is open.
- Updates checks releases and commits from all 15 sources, refreshes periodically while the window is open, keeps cached results after partial failures, and retries the affected sources after GitHub limits reset. The review summary includes direct commit links.
- Deep Debloat leaves FSKit and `translationd` out of built-in profiles, bulk selection and automatic reapplication. These services support exFAT and FAT volumes and Quick Look previews on macOS 27.
- Split Apple Intelligence into profile and downloaded-model views. Select model sets unused by the profile draft while keeping shared sets. Experimental removal uses the per-user service on macOS 27.3 and makes independent requests for nonempty sets.
- Search for large files and duplicates in a single directory pass. Cancel from the search card, compare candidates by contents, copy paths and review more duplicate groups. Duplicate detection skips additional links to the same file. It also checks for replaced links before moving files to the Trash.
- Preserve the Siri entity cache and cancel cache scans when their view closes.
- Moved process inspection off the UI thread and reduced unnecessary full process scans during performance observations. Benchmarks keeps a session baseline for before-and-after memory and swap measurements.
- Added minute-based idle times, optional critical-memory-pressure gating and backoff for automatic app quit requests.
- Added optional Developer ID signing with Hardened Runtime to the app build script.

## 1.0.0 (build 1, update 10)

- Apple Intelligence profiles that opt into model download blocking use the revised URL from RemoveMacAI 1.3.4. An older installed profile needs to be exported again and replaced to pick up the change.
- Cache cleanup preserves folders containing sockets and other special files. It checks again before deleting, skips caches for apps that have since opened, and counts hard links once within each item.
- The source update notice uses an amber accent. Reviewed all 15 source projects and recorded the latest reviewed activity from the eight that changed.

## 1.0.0 (build 9)

- Updates shows the installed build and checks GitHub for a newer installer, even if the public version number is still 1.0.
- Source news compares each project with the review recorded in the installed build. Marking an item as seen clears its unread badge. The source update notice stays visible until the project’s review is updated in a new build.
- The review summary includes the reviewed and latest timestamps for each project, along with links for the maintainer.

## 1.0.0 (build 8)

- Credits uses a book icon, and About links to optional donations through PixGG.

## 1.0.0 (build 7)

- Experimental AI model removal respects the macOS asset service’s authorization result. You can still configure Apple Intelligence restrictions through a removable profile.

## 1.0.0 (build 6)

- Updates: new **News from the source projects** card. Once a day (or with **Check now**) DebloatCore reads the public GitHub releases and commits of the projects it learned from and lists what is new, with **Copy summary** and **Mark as seen**. It never downloads or runs their code. Can be turned off in Settings.
- Updates: new **macOS** card. It shows when macOS was updated or is newer than the last version reviewed in DebloatCore.
- Updates and About: **Credits** to the 15 reference projects, with author, license, link and what DebloatCore uses from each one.
- Check after restart or update: also lists DebloatCore settings that macOS undid (for example after an update) and applies them again. The login agent still handles services only.
- The optional login agent uses the DebloatCore name in macOS Login Items. Use **Update background item** to refresh an existing registration.
- Apple Intelligence: the downloaded model removal card is back (EXPERIMENTAL).
- Uninstaller: apps installed by the App Store or a package go to the Trash through Finder, which asks for your password; **Put Back** restores them. If macOS blocks a removal, a shortcut opens **App Management**.
- Storage: new **Optional Apple apps** card (GarageBand and its sounds, iMovie, Keynote, Pages, Numbers). Cleanup shows free disk space before and after.
- Cleanup: old logs are judged by each file's date, not the folder's; caches of Apple services are skipped.
- Deep Debloat: plain-language description for 139 services; **Check after restart** shows which services macOS turned back on and turns them off again.
- Open apps: a frozen app resumes on its own after 30 minutes; **Set all back to normal** button and menu item.
- The app opens in the system language. "Simulate" buttons are now **Preview changes**.
- Lower CPU with the window open: each screen redraws only when its own data changes.

## 1.0.0 (build 5)

- Uninstaller: quits the app first, asks macOS for authorization when the app belongs to the system (App Store or package installs), and removes the app's files found by its exact identifier. Folders matching only the app's name are listed unchecked.
- Cleanup: replaced the cache preview with one-click cleanup of app caches, old logs, Xcode, simulator, npm and pip caches. Caches of open apps are skipped. Apps removed by DebloatCore can be sent to the Trash from the same screen.
- Dock, Finder and screenshot settings now take effect right away: the affected process restarts after applying or restoring.
- Safari and other apps now include their WebKit and XPC helper processes in memory totals.
- Lower idle cost: the full process list is read every 15 s instead of every 5 s, except on screens that show processes live.
- Added a SIP guide in Deep Debloat. After the user accepts the risks, it shows the Recovery steps to turn SIP off or back on. DebloatCore never runs `csrutil` itself; services that require SIP off unlock only when `csrutil status` reports SIP disabled.
- Added `macveyra sip-guide [disable|enable]` to the CLI.
- Keep profile after restart: optional login agent (`~/Library/LaunchAgents`, runs as you) that re-disables user services macOS turned back on. Every reapply goes to History. CLI: `reapply`, `keep-profile on|off`.
- Developer: open AI agent sessions (Claude Code, Codex, Gemini CLI, Cursor Agent, Aider, OpenCode), their MCP servers and MCP servers duplicated across sessions. Likely leaks (deleted project folder, orphaned dev runtimes, idle memory hogs, steady growth) with a confirmed quit. Adapted from Leftovers (MIT). CLI: `leaks`.
- Open apps: send an app to efficiency cores, freeze/resume it, quit it, or quit forgotten apps automatically after 1–8 h (off by default, with an exception list). Everything is undone when DebloatCore quits, and recovered if it crashes.
- Apple Intelligence: shows downloaded model sizes and removes them through Apple's asset service (EXPERIMENTAL, private interface, isolated target; adapted from RemoveMacAI/pared, MIT). Fixed the asset-set name of the foundation models. CLI: `ai-models`.
- Background items: third-party launch agents and updaters can be turned off and back on through the plan and History; app extensions (Finder, Safari, Share, widgets) can be turned off per user with a new typed, restorable operation (`pluginkit -e`). Read-only list of other startup locations (app login items, system/kernel extensions, Spotlight and Quick Look plug-ins, privileged helpers, periodic scripts, shell files, Chromium extensions).
- Storage: new cleanup categories (pnpm, Bun, uv, Poetry, Gradle, Cargo, Go, Xcode device support, .ipsw, macOS installers), Empty Trash via Finder, leftovers of removed apps (to quarantine), large and duplicate files (SHA-256, to the Trash), and a disk analyzer that skips cloud folders.
- System health: maintenance without a password (Quick Look, "Open With", Dock/Finder restart, user font cache); DNS flush shows the command only.
- Uninstaller: Homebrew packages (sizes, `brew cleanup`, uninstall) and .pkg receipts whose app is gone.
- Energy: Power Nap, TCP keepalive, wake for network and proximity wake, with the `pmset` command to paste (needs a password). Interface: Liquid Glass card explaining Apple's system-wide options.
- Profiles: three new configuration-profile restrictions (Universal Control, Handoff, AirPlay receiver).
- Added THIRD_PARTY_NOTICES.md.


## 1.0.0

- Promoted the DebloatCore app and Apple silicon installer to version 1.0.0.
- Added a prominent download link on the repository home page.

## 0.1.1

- Published the first GitHub release with an Apple silicon DMG and SHA-256 checksum.
- Updated in-app release checks and download links to use the DebloatCore repository.

## 0.1.0 — local builds

### Local build 2

- Replaced the cleanup folder dialog with an in-app cache picker and a cancellable, bounded scan.
- Added reversible quarantine for eligible third-party apps. Associated data stays in place.
- Made service availability and blocking reasons visible in Deep Debloat before selection.

- Added local profile backups, version restoration and a System defaults shortcut to transaction recovery.
- Separated Smart diagnosis from Optimize now and kept profile generation within Apple Intelligence.
- Added Lab, release checks, an application-removal preview, more app preferences and a custom macOS icon.
- Clarified SIP and unconfirmed service states and updated the Storage, System Health and Benchmarks views.

- Added per-service checkboxes to Deep Debloat and a clear review for batches with no eligible changes.
- Made English the default app language. Set Brazilian Portuguese in the sidebar's Settings.
- Fixed native SwiftUI compilation with Command Line Tools and cache previews for macOS paths under `/var`.

- Rebranded the app, public documentation and local distribution artifacts to DebloatCore.
- Added the SwiftPM products `DebloatCoreApp` and `debloatcore`. Existing `MacVeyraApp` and `macveyra` commands remain available.
- Retained the bundle ID, Application Support directory, profile identifiers, JSON formats and GitHub Releases endpoint.

- A revisão acrescenta diagnósticos de indexação, WindowServer, monitores, rede, saúde, persistência e processos de desenvolvimento e navegadores.
- O armazenamento inclui prévia de arquivos em cache. A seção Benchmarks coleta amostras temporizadas de memória, swap, pressão e consumo do DebloatCore.
- A recuperação foi reforçada para prévias desatualizadas, alterações externas, bloqueio entre instâncias e operações interrompidas. A CLI inclui `recover` para transações pendentes.

- Núcleo `MacVeyraCore`: catálogo de 307 serviços em 26 categorias, 37 ajustes e 14 recursos de Apple Intelligence; operações tipadas; validação de caminhos e parâmetros; planejador idempotente; executor com verificação; diário de transações e restauração; quarentena.
- Gerador e validador de `.mobileconfig`.
- 13 perfis embutidos, editor, importação e exportação validadas, comparação e detecção de conflitos.
- Sondas reais de memória, pressão, processos, CPU, energia, armazenamento, segurança e launchd.
- App SwiftUI com Dashboard, Otimizar agora, Memória, CPU, Deep Debloat, Apple Intelligence/MobileConfig Studio, Armazenamento, Energia, Privacidade, Perfis, Histórico e Sobre.
