# Release Process

RJ Files follows [Semantic Versioning](https://semver.org/) (`MAJOR.MINOR.PATCH`).

## 1. Bump Version

Update both `versionCode` (strictly increasing integer) and `versionName` (`X.Y.Z`) in [`app/build.gradle`](app/build.gradle):

```groovy
defaultConfig {
    applicationId 'app.rjfiles'
    minSdk 23
    targetSdk 28
    versionCode 4
    versionName '1.3.0'
}
```

If UI changes affect the documented workflows, regenerate the animated GIFs before releasing:

```bash
mise run gifs
```

## 2. Pre-Release Verification

Run the full check suite locally before committing or tagging:

```bash
mise run check
```

This verifies:
- JVM unit tests for both `debug` and `release` variants (`testDebugUnitTest`, `testReleaseUnitTest`)
- Android Lint (`lintDebug`) with zero errors
- Debug and release APK assembly (`assembleDebug`, `assembleRelease`)
- Shell script syntax, `shellcheck -S warning`, and `shfmt -d -i 2 -ci`
- Secret scanning via `gitleaks git --no-banner --redact`

## 3. Signing Note

Both `debug` and `release` variants are intentionally signed with the fixed debug keystore committed at `app/debug.keystore` (`androiddebugkey`). This ensures every release APK can upgrade an existing sideloaded install on Mi Box 4 via `adb install -r rj-files.apk` without requiring uninstall/reinstall or invalidating persisted SAF URI permissions in Tiviate and other apps.

> Do **not** reuse `app/debug.keystore` for Google Play or any sensitive signing purpose.

## 4. Tag & Publish GitHub Release

Commit the version bump on `main`, then create and push an annotated SemVer tag `vX.Y.Z`:

```bash
git add app/build.gradle
git commit -m "chore(release): bump version to vX.Y.Z"
git tag -a vX.Y.Z -m "Release vX.Y.Z"
git push origin main vX.Y.Z
```

Pushing a `v*` tag triggers [`.github/workflows/ci.yml`](.github/workflows/ci.yml), which:
1. Runs `gitleaks`, unit tests, Android Lint, shell checks, and builds `app-release.apk`.
2. Publishes a GitHub Release for `vX.Y.Z` with auto-generated release notes and attaches:
   - `rj-files.apk`
   - `SHA256SUMS.txt`

## 5. Rollback

If a regression is discovered after release:

1. **On the device:** Download the previous known-good `rj-files.apk` from [GitHub Releases](https://github.com/rodvieirasilva/rj-files/releases) and downgrade in place (same signing key):
   ```bash
   adb install -r -d rj-files.apk
   ```
   Or remove completely:
   ```bash
   adb uninstall app.rjfiles
   ```
2. **On GitHub:** Mark the faulty release as a pre-release or add a warning in its release notes, then ship a patch release (`vX.Y.(Z+1)`) reverting or fixing the issue — never force-push or silently overwrite an already-published tag.
