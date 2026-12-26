# RJ Files

[![CI](https://github.com/rodvieirasilva/rj-files/actions/workflows/ci.yml/badge.svg)](https://github.com/rodvieirasilva/rj-files/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/rodvieirasilva/rj-files?display_name=tag)](https://github.com/rodvieirasilva/rj-files/releases/latest)
[![License: MIT](https://img.shields.io/badge/License-MIT-7AA2F7.svg)](LICENSE)
[![Android API](https://img.shields.io/badge/Android%20API-23--28-7DCFFF.svg)](app/build.gradle)

A lightweight, resilient **Android TV `DocumentsProvider` & D-pad file/folder picker** built for the **Xiaomi Mi Box 4** (Android TV 9) and other Android TV boxes whose stock firmware ships only a non-functional `DocumentsStub`.

> Not affiliated with Xiaomi. Mi Box is a trademark of Xiaomi Inc.

## Why RJ Files?

Stock Android TV 9 on the Mi Box 4 replaces AOSP `DocumentsUI` with a stub that immediately rejects Storage Access Framework (SAF) intents (`ACTION_OPEN_DOCUMENT_TREE`, `ACTION_OPEN_DOCUMENT`, `ACTION_GET_CONTENT`, `ACTION_CREATE_DOCUMENT`). As a result, apps like **Tiviate** cannot pick a backup or recording folder, save exports, or load local playlists.

**RJ Files** solves this with a zero-dependency, pure-Java `DocumentsProvider` (`app.rjfiles`) and a dark, high-contrast TV picker UI designed from the ground up for D-pad remotes — including an always-available internal fallback root (`local:`) that keeps working even when an adopted USB/SD drive is unplugged.

---

## Demo

### 1. D-pad Folder Selection (`OPEN_DOCUMENT_TREE`)

Browse storage with UP/DOWN and OK. When you open a folder with no subfolders, focus automatically jumps to **`✓ SELECT THIS FOLDER`** so you can confirm with a single OK press.

![D-pad folder selection demo](docs/gifs/select-folder.gif)

### 2. Create Folder & Auto-Focus (`+ NEW FOLDER`)

Create folders directly from the TV remote using the dark RJ-themed dialog. After pressing **CREATE**, RJ Files opens the new directory and immediately focuses **`✓ SELECT THIS FOLDER`**.

![Create folder and select demo](docs/gifs/new-folder.gif)

### 3. Resilient Fallback Without USB/SD

If adopted external storage or a USB stick is unmounted or unplugged, RJ Files automatically exposes **`Mi Box Internal (No USB/SD)`** (`local:` backed by app internal storage, pre-seeded with `Downloads/` and `Tiviate/`) so SAF pickers and backups never hit a dead end.

![Resilient internal fallback without USB/SD demo](docs/gifs/no-usb-fallback.gif)

---

## Features & Resilience

| Capability | Details |
| :--- | :--- |
| **Always-available internal fallback** | Exposes a `local:` root (`Mi Box Internal (No USB/SD)`) backed by `filesDir/Storage` with pre-seeded `Downloads/` and `Tiviate/` folders whenever external/USB storage is unmounted or permissions are denied. |
| **Multi-root storage discovery** | Discovers primary external storage (`primary:`), portable USB drives under `/storage/<UUID>`, and the internal fallback (`local:`), deduplicating symlinked mount points by canonical path. |
| **Off-main-thread I/O & TimSort-safe snapshots** | All directory scans, root discovery, and file mutations run on a single background executor with generation guards; entries are snapshotted (`File`, `name`, `isDirectory`, `length`, `lastModified`) before sorting to prevent concurrent `TimSort` contract violations. |
| **Symlink-safe recursive delete** | `FileBroker.deleteDocument()` checks `Os.lstat()` (`S_ISLNK`) so deleting a directory containing symlinks unlinks the symlink itself without following it into external directories or looping forever. |
| **FAT32 case-only rename & collision-safe create** | `safeRename()` detects same-inode case-only renames on FAT32/exFAT and uses a two-step `.rjtmp.<uuid>` sibling hop; `createDocument()` disambiguates colliding names (`foo (1).json`, `bar (1)`) within the 255-byte UTF-8 filename limit. |
| **Live USB hot-plug tracking** | Registers a `BroadcastReceiver` for `MEDIA_MOUNTED`, `MEDIA_UNMOUNTED`, `MEDIA_EJECT`, `MEDIA_REMOVED`, and `MEDIA_BAD_REMOVAL` to refresh roots or fall back cleanly without crashing. |
| **Process-death state restoration** | Persists current root ID, directory path, selected item, filter toggle, and pending filename across configuration changes and process death via `onSaveInstanceState`. |
| **Overwrite confirmation & MIME filtering** | Prompts before overwriting an existing file in `ACTION_CREATE_DOCUMENT` mode, and supports `EXTRA_MIME_TYPES` / `Intent.getType()` with an in-bar **MATCHING ONLY / ALL FILES** toggle. |

---

## TV Remote Controls

| Remote Key | Action |
| :--- | :--- |
| **OK / Enter** | Open highlighted drive/folder, pick highlighted file, or activate focused action bar button |
| **UP / DOWN** | Move through files/folders; press **UP** from the top row to enter the top action bar |
| **RIGHT / MENU** | Jump directly from anywhere in the list to **`✓ SELECT THIS FOLDER`** / **`✓ SAVE HERE`** (or the first action bar button) |
| **LEFT / BACK** | Navigate up one folder (or back to the drive chooser); press **BACK** at the top level to cancel |

---

## Install (ADB)

Download `rj-files.apk` and `SHA256SUMS.txt` from the [latest release](https://github.com/rodvieirasilva/rj-files/releases/latest), verify the checksum, and install via ADB:

```bash
sha256sum -c SHA256SUMS.txt

adb connect <mibox-ip>:5555
adb install -r rj-files.apk

# Grant storage permissions upfront so apps can browse primary & USB storage immediately
adb shell pm grant app.rjfiles android.permission.READ_EXTERNAL_STORAGE
adb shell pm grant app.rjfiles android.permission.WRITE_EXTERNAL_STORAGE
```

> **Note on signing:** The APK is intentionally signed with a fixed debug keystore committed at `app/debug.keystore` so future releases and local builds can update in place with `adb install -r` without uninstalling or breaking persisted SAF URI grants. Do not reuse this keystore for Google Play or other projects.

### Verify SAF resolution

```bash
adb shell cmd package query-activities --brief -a android.intent.action.OPEN_DOCUMENT_TREE
```

### Undo / Uninstall

```bash
adb uninstall app.rjfiles
```

---

## Build, Test & `mise`

Requirements: **JDK 17**, **Android SDK** (compileSdk 34, build-tools 34), and optionally [`mise`](https://mise.jdx.dev/).

```bash
# Trust and install pinned tools (Java 17, gitleaks, shellcheck, shfmt)
mise trust
mise install

# Run full verification suite (unit tests, Android Lint, debug+release APKs, shellcheck, shfmt, gitleaks)
mise run check
```

Available `mise` tasks:

| Command | Description |
| :--- | :--- |
| `mise run dev` | Assemble debug APK (`app/build/outputs/apk/debug/app-debug.apk`) |
| `mise run build` | Assemble release APK (`app/build/outputs/apk/release/app-release.apk`) |
| `mise run test` | Run JVM unit tests (`testDebugUnitTest` + `testReleaseUnitTest`) |
| `mise run lint` | Run Android Lint (`lintDebug`), `bash -n`, and `shellcheck` |
| `mise run format` | Format shell scripts with `shfmt -w -i 2 -ci` |
| `mise run gifs` | Deterministically regenerate `docs/gifs/*.gif` via headless Chromium + FFmpeg |
| `mise run secrets` | Scan git history and workspace with `gitleaks` |
| `mise run check` | Run all CI checks locally in one command |

Without `mise`, run Gradle directly:

```bash
./gradlew testDebugUnitTest testReleaseUnitTest lintDebug assembleDebug assembleRelease
```

---

## Related

- Part of the Mi Box 4 homelab setup: [`rodvieirasilva/setup-mibox4`](https://github.com/rodvieirasilva/setup-mibox4)

## License

Released under the [MIT License](LICENSE).
