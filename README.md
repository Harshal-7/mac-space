# Mac Space

A small, native Mac app that shows what fills your disk and helps you clear it safely.

- **Overview**: how full the disk is, and a ring chart of your biggest folders. Click a slice to look inside.
- **Recommendations**: things you can clear, found automatically: app caches, `.next` build folders, `node_modules` in projects you haven't touched for 60 days, the pnpm store, Chrome's on-device AI model, Claude's Cowork VM, Telegram/WhatsApp media, Docker data, old Downloads, big videos and leftovers from removed apps. Each one says what it is in plain words and is labelled **Safe** (comes back by itself) or **Your call** (never ticked for you, and needs an extra confirm).
- **Big files**: every file over a size you pick (default 500 MB), with Show in Finder and Move to Trash.
- **Memory**: how full your RAM is, which apps use the most (with Quit), Homebrew services like MySQL with Stop/Start, and what starts at login.
- **History**: everything you moved to the Trash, with **Put back**.

## Install

1. Download `MacSpace-<version>.dmg` from [Releases](https://github.com/Harshal-7/mac-space/releases) and drag **Mac Space** into Applications.
2. Open it. When macOS says it can't check the app, click **Done** (not Move to Trash).
3. Open System Settings → Privacy & Security, scroll down to "Mac Space was blocked", click **Open Anyway** and enter your password.

Mac Space is free and not sold through Apple, which is why macOS asks once. Updates keep Full Disk Access because every version is signed with the same certificate.

## Safe by design

- Everything goes to Finder's Trash. Mac Space never empties the Trash and never deletes anything for good.
- It only touches your home folder and `/Applications`. System files, Keychains, Mail, Photos, iCloud Drive, Apple's own app data, running apps and Mac Space itself are always blocked. This is checked again right before every move.
- It reads only file sizes and dates, never what's inside your files. No network calls, no tracking.

## Full Disk Access

macOS hides some folders unless you allow it. The app walks you through it on first launch:
System Settings → Privacy & Security → Full Disk Access → turn on **Mac Space**.

## Build from source

Needs macOS 14 or newer and either Xcode or just the Command Line Tools (`xcode-select --install`).

```bash
scripts/build-app.sh          # makes build/Mac Space.app
open "build/Mac Space.app"
scripts/test.sh               # unit tests
swift format lint -r Sources Tests
```

With only the Command Line Tools, the scripts build against the newest macOS 26 SDK, because the macOS 27 SDK's SwiftUI needs a plugin that ships only with Xcode.

## Making a release

```bash
scripts/make-cert.sh     # once: free signing certificate in your login keychain (asks for your password)
scripts/release.sh       # dist/MacSpace-<version>.dmg, then run the gh command it prints
```

The certificate lives only in the release-maker's login keychain ("Mac Space Signing"), never in this repo.

## Speed

On an 8 GB M2 MacBook Air: about 1.2 million files in 15 seconds, using about 55 MB of memory. The last scan is saved, so the app opens instantly.
