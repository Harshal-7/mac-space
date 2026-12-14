# Mac Space

Mac Space shows what uses your disk and memory. It helps you find large files, review cleanup suggestions, and see which apps and services use memory.

[Download Mac Space](https://github.com/Harshal-7/mac-space/releases/latest)

![Mac Space overview](docs/screenshots/light-overview.png)

## What you can do

- See disk use by folder and browse your files.
- Review cleanup suggestions. Nothing is selected until you choose it. Mac Space moves selected files to the Trash after you confirm. Some cleanup suggestions run a command when you press **Run**.
- Find and sort large files, with a size filter up to 50 GB.
- See memory use by apps, services, and login items. Quit an app only after you confirm.
- Review items moved to the Trash and put them back from History.

Mac Space needs macOS 14 or newer. Turn on Full Disk Access to include folders macOS otherwise hides. Mac Space reads file sizes and dates, not file contents. It does not scan macOS system files or upload your data.

## Screenshots

These screenshots use made-up data. The gallery includes light and dark captures, compact window sizes, first-run screens, and confirmation sheets.

| Overview | Clean Up |
| --- | --- |
| <picture><source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/dark-overview.png"><img src="docs/screenshots/light-overview.png" alt="Mac Space Overview showing disk use and folders"></picture> | <picture><source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/dark-recommendations.png"><img src="docs/screenshots/light-recommendations.png" alt="Mac Space Clean Up with selected items"></picture> |
| [Big Files](docs/screenshots/light-bigFiles.png) · [Memory](docs/screenshots/light-memory.png) · [History](docs/screenshots/light-history.png) · [Settings](docs/screenshots/light-settings.png) | [Browse every screenshot](docs/screenshots/README.md) |

## Install

1. Open the [latest release](https://github.com/Harshal-7/mac-space/releases/latest). Under **Assets**, download the `.dmg` file.

   <img src="docs/install/step1.png" width="600" alt="Download the DMG from the latest release">

2. Open the downloaded DMG. Drag **Mac Space** into **Applications**.

   <img src="docs/install/step2.png" width="600" alt="Drag Mac Space into Applications">

3. Open **Mac Space** from Applications. If macOS says it cannot check the app, click **Done**.

   <img src="docs/install/step3.png" width="600" alt="macOS blocked the app; click Done">

4. Open **System Settings**, then **Privacy & Security**. Scroll to the message about Mac Space and click **Open Anyway**. Confirm with your Mac password if asked.

   <img src="docs/install/step4.png" width="600" alt="Allow Mac Space in Privacy and Security">

5. Open Mac Space again. Follow its steps to turn on **Full Disk Access**. macOS applies this permission after the app restarts.

   <img src="docs/install/step5.png" width="600" alt="Turn on Full Disk Access for Mac Space">

You only need to approve the app once. macOS asks because this release is distributed outside the App Store.

### Update or remove Mac Space

To update, quit Mac Space, download the new DMG, and replace the app in Applications. To remove it, quit Mac Space and move it from Applications to the Trash.

## Safety

Mac Space asks you to review and confirm before it moves selected files to the Trash. You can put those files back from History or Finder. Emptying the Trash is up to you. Cleanup actions marked **Run** execute the command shown by the app.

Mac Space scans your home folder and Applications. It reads file sizes and dates, not file contents. It does not scan macOS system files, make network requests, or upload data. Full Disk Access lets it count folders that macOS otherwise hides.

## Build from source

You need a Mac with Xcode Command Line Tools and Swift 6.

```sh
git clone https://github.com/Harshal-7/mac-space.git
 cd mac-space
 scripts/build-app.sh debug
 open "build/Mac Space.app"
```

Run the tests with `scripts/test.sh`. To make a release DMG, first create the local signing certificate with `scripts/make-cert.sh`, then run `scripts/release.sh`.
