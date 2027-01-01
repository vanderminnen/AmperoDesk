# Ampero Desk

A native macOS app for the Hotone Ampero Control (Bluetooth) and the Ampero II Stomp (USB MIDI).

Ampero Desk is an independent companion app. It is not affiliated with Hotone Audio.

## Install

1. Download `AmperoDesk-1.1.0.dmg` from the [latest release](../../releases/latest).
2. Open the disk image.
3. Drag **Ampero Desk** onto **Applications**.

If macOS blocks the app, open System Settings > Privacy & Security and press **Open Anyway**. This is needed only when the app is signed on one Mac and copied to another.

You need macOS 13 or newer.

## What it does

- **Ampero Control:** read and write banks, edit the four footswitches of each bank, and upload a bank over Bluetooth.
- **Ampero II Stomp:** view and edit the current patch over USB MIDI, change slots and parameters, undo and redo edits, and save the patch to the pedal.
- **My Library:** keep NAM tones on this Mac and read them from a folder.
- **Backup:** save all Stomp patches, the Ampero Control banks and the app settings into one folder.
- **Restore:** put Stomp patches and Ampero Control banks back from a backup folder. The app asks first.
- **Tone3000:** open tone3000.com inside the app and download NAM tones into My Library.
- **MIDI Bridge:** send wireless MIDI from the Ampero Control to other apps.
- **Updates:** check for a newer release from the Advanced page.
- **User manual:** open the manual PDF or save a copy from the Advanced page. The source is `docs/UserManual.html` and the built PDF is `Resources/UserManual.pdf`.

## Build from source

You need Xcode or the Swift tool chain for macOS 13 or newer.

```sh
./Scripts/build-app.sh debug     # build dist/AmperoDesk.app
./Scripts/build-app.sh release   # build a release app
./Scripts/make-installer.sh      # build the release app and dist/AmperoDesk-<version>.dmg
```

## Notes

- The Ampero Control bank write is experimental. Check the pedal after a restore.
- Backup and restore cover Stomp patches, Ampero Control banks and app settings. They do not cover My Library tones, NAM slots on the Stomp or Global settings.
- Never unplug the pedals during a write or a restore.
