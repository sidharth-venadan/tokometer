# 0010: Release an ad-hoc signed disk image, not notarized

- **Status:** Accepted
- **Date:** 2026-12-17

## Context

Installing meant cloning the repo and building with Xcode or the Command Line Tools, which puts off most people who only want the app. A download is expected. Notarization needs a Developer ID certificate from the Apple Developer Program, at $99 a year.

## Decision

Publish a disk image on GitHub Releases, signed ad hoc as `make app` already does, without notarization.

- `make dmg` builds `build/Tokometer-<version>.dmg` holding the app and a link to `/Applications`.
- Pushing a `v<version>` tag runs `.github/workflows/release.yml`, which checks the tag matches `CFBundleShortVersionString`, runs the tests, builds the image and creates the release.
- The README tells people how to get past Gatekeeper the first time.

## Consequences

- Gatekeeper blocks the first launch of a download. On macOS 15 and later, people have to use **Open Anyway** in Privacy & Security; on macOS 14, Control-click and **Open**. Some will stop there.
- The main Homebrew cask repository won't take it; a tap of our own could.
- The ad-hoc signature changes with every build, so macOS may ask again for Automation and notification permission after an update.
- Apple silicon only, as before. A universal build needs full Xcode.
- If notarization is wanted later, add Developer ID signing and `xcrun notarytool` to the release workflow; the hardened runtime is already on.
