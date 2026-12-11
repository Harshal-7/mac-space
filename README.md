# Mac Space

A free Mac app that shows what's filling your disk and memory, and helps you clear the safe stuff. Everything you clear goes to the Trash first, so you can always put it back.

## Install

**1.** Go to [the download page](https://github.com/Harshal-7/mac-space/releases/latest). Under **Assets**, click the **.dmg** file.

<img src="docs/install/step1.png" width="600" alt="Step 1: click the .dmg file under Assets">

**2.** Open the downloaded file and drag **Mac Space** onto **Applications**.

<img src="docs/install/step2.png" width="600" alt="Step 2: drag Mac Space onto Applications">

**3.** Open **Mac Space** from your Applications folder. macOS stops it the first time. Click **Done**.

<img src="docs/install/step3.png" width="600" alt="Step 3: click Done">

**4.** Open **System Settings → Privacy & Security**, scroll down, and click **Open Anyway**. Enter your Mac password.

<img src="docs/install/step4.png" width="600" alt="Step 4: click Open Anyway in Privacy & Security">

**5.** Mac Space opens. Follow its 3 short steps to turn on **Full Disk Access**, so it can see your whole disk.

<img src="docs/install/step5.png" width="600" alt="Step 5: turn on Full Disk Access">

You only do steps 3 and 4 once. macOS asks because the app isn't sold through the App Store.

Needs macOS 14 (Sonoma) or newer.

**Update:** quit Mac Space, download the new .dmg and drag the new app into Applications, replacing the old one.

**Uninstall:** drag Mac Space from Applications to the Trash.

## Is it safe?

- Nothing is removed unless you tick it and confirm, and it goes to the Trash, not deleted.
- It never touches macOS system files, passwords, Mail, Photos or iCloud Drive.
- It reads only file sizes and dates, never what's inside your files.
- It works offline. No account, no tracking, nothing is uploaded.

## For developers

```bash
scripts/build-app.sh && open "build/Mac Space.app"   # build and run
scripts/test.sh                                      # tests
scripts/release.sh                                   # make the .dmg
```
