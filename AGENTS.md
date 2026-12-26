# AGENTS.md — RJ Files Developer & AI Agent Guide

This repository contains **RJ Files** (`app.rjfiles`), a standalone, zero-dependency Android TV `DocumentsProvider` and D-pad file/folder picker targeting Xiaomi Mi Box 4 (Android TV 9 / API 28, `minSdk 23`, `compileSdk 34`).

## Architecture

The codebase is intentionally split into three cohesive Java classes under `app/src/main/java/app/rjfiles/`:

1. **`StoragePaths.java` (Pure Java — JVM-testable domain logic)**
   - Root discovery (`discoverRoots`), ordering (`primary` → sorted portable `/storage/<UUID>` → `local`), and canonical-path symlink deduplication.
   - SAF document ID encoding/decoding (`docIdFor`, `resolveFile`) using `<rootId>:<relativePath>` with strict canonical-path traversal guards (rejects `..`, `.`, NUL bytes, and symlinks escaping their root).
   - Display-name validation and sanitization (`isValidDisplayName`, `sanitizeDisplayName`) enforcing FAT32 illegal characters, trailing dots, control characters, and 255-byte UTF-8 limits.
   - Atomic/safe filesystem helpers: `snapshotAndSort()` (TimSort-safe metadata snapshot), `deleteRecursive()` (symlink-safe via injected `SymlinkCheck`), `createUniqueEntry()` (collision-safe disambiguation), and `safeRename()` (two-step `.rjtmp.<uuid>` hop for FAT32 case-only renames via injected `SameFileCheck`).
2. **`FileBroker.java` (`DocumentsProvider` bridge)**
   - Exposes authority `app.rjfiles` protected by `android.permission.MANAGE_DOCUMENTS`.
   - Manages the always-available internal fallback root (`filesDir/Storage` with root ID `local`, pre-seeded with `Tiviate/` and `Downloads/`).
   - Connects Android OS primitives (`Os.lstat`, `Environment.getExternalStorageState`, `MimeTypeMap`, `ContentResolver.notifyChange`, `ParcelFileDescriptor` write-close callbacks on a dedicated `HandlerThread`) to `StoragePaths`.
   - Serializes mutating SAF operations (`createDocument`, `deleteDocument`, `renameDocument`) under `MUTATION_LOCK`.
3. **`PickActivity.java` (D-pad TV UI)**
   - Handles `ACTION_OPEN_DOCUMENT`, `ACTION_GET_CONTENT`, `ACTION_CREATE_DOCUMENT`, and `ACTION_OPEN_DOCUMENT_TREE`.
   - Pure Android Views in code (no AndroidX/Jetpack bloat), dark RJ palette (`#080F21` bg, `#0E172E` cards, `#7AA2F7` / `#7DCFFF` focus rings), TV overscan safe insets, smart focus auto-landing on primary actions, USB hot-plug `BroadcastReceiver`, and `Bundle` state restoration.

## SAF Contract & Security Invariants

Never break these invariants:

- **No path traversal or root escape:** `resolveFile()` and `docIdFor()` must always validate canonical paths with `isSameOrDescendant()`. Never fabricate `primary:` for files outside known roots.
- **Pure-read discovery:** `StoragePaths.discoverRoots()` and `resolveFile()` must never create missing directories on disk.
- **No main-thread disk I/O:** Every filesystem check, directory listing, root scan, and file creation in `PickActivity` must run on `ioExecutor` and guard UI callbacks with `loadGeneration` + `isFinishing()` / `isDestroyed()`.
- **Symlink safety:** Recursive deletion must never follow symlinks (`Os.lstat` / `NOFOLLOW_LINKS`).
- **Keep `StoragePaths` pure Java:** Do not import `android.*` classes into `StoragePaths.java`. Every new storage rule or edge case must be covered by JVM unit tests in `app/src/test/java/app/rjfiles/StoragePathsTest.java`.
- **Keep `targetSdk 28`:** Direct legacy external/USB storage access on Android TV 9 (Mi Box 4) requires `targetSdk 28`; `ExpiredTargetSdkVersion` lint suppression in `app/build.gradle` is intentional.

## Tooling & Verification Commands

All checks are wired through `mise.toml`:

```bash
mise run check          # Full local/CI verification: test + lint + build + shfmt + secrets
mise run test           # ./gradlew testDebugUnitTest testReleaseUnitTest
mise run lint           # ./gradlew lintDebug + bash -n + shellcheck
mise run build          # ./gradlew assembleRelease
mise run gifs           # Regenerate docs/gifs/*.gif via headless Chromium + FFmpeg
mise run secrets        # gitleaks git --no-banner --redact
```

## Strict Guardrails for Agents

- **No secrets:** Never commit API tokens, personal credentials, or private release signing keys. (`app/debug.keystore` is an intentionally committed fixed debug keystore used only for consistent `adb install -r` sideloading.)
- **No physical device mutations without explicit approval:** Never send `adb` commands or touch the physical Mi Box 4 unless the user explicitly asks.
- **Deterministic media:** Regenerate documentation GIFs exclusively via `./scripts/generate-gifs.sh` (headless Chromium + FFmpeg) and keep `scripts/*.sh` passing `shellcheck -S warning` and `shfmt -d -i 2 -ci`.
- **Disk hygiene:** Never commit `.gradle/`, `app/build/`, `.build/`, `local.properties`, or `*.apk`.
