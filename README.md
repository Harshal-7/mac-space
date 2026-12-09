# Mac Space

A small, native Mac app that shows what fills your disk and helps you clear it safely.

- **Overview**: how full the disk is, and a ring chart of your biggest folders. Click a slice to look inside.
- **Big files**: every file over a size you pick (default 500 MB), with Show in Finder and Move to Trash.
- **History**: everything you moved to the Trash, with **Put back**.

Coming next: Recommendations (caches, build folders, old `node_modules`, app leftovers, each labelled *Safe* or *Your call*) and a Memory screen (apps using the most RAM, Homebrew services, login items).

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

## Speed

On an 8 GB M2 MacBook Air: about 1.2 million files in 15 seconds, using about 55 MB of memory. The last scan is saved, so the app opens instantly.
