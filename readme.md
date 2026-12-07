<div align="center">
  <img src="Assets/ReadmeIcon.png" width="104" height="104" alt="CMD En-Ru Light app icon">
  <h1>CMD En-Ru Light</h1>
  <p><strong>Two languages. Two keys.</strong></p>
  <p>Left Command for English. Right Command for Russian.</p>
  <p><a href="https://github.com/arkatov/cmd-en-ru/releases">Download for macOS</a> · v1.0</p>
</div>

![Left Command switches to English. Right Command switches to Russian.](Assets/Keyboard.jpg)

Tap and release either Command key to switch input sources. Your usual Command shortcuts work as before. The menu bar icon opens a menu with the current switching status.

## Install

1. Download the universal DMG from Releases and drag the app into **Applications**.
2. Add English and Russian in **System Settings → Keyboard → Text Input → Edit**.
3. Open the app and allow **Input Monitoring** in **System Settings → Privacy & Security**, then restart the app.

Supports Intel Macs running macOS 10.15 or later and Apple Silicon Macs running macOS 11 or later. The app is ad hoc signed.

## Build from source

On a Mac with Xcode Command Line Tools, run `./build.sh` to build the app, verify its signature, and run the gesture self-test. Run `./build-dmg.sh` to generate the universal DMG and its SHA-256 checksum in `dist/`.

## Author

[Dima Arkatov](https://github.com/arkatov)
