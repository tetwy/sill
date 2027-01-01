<p align="center"><img src="docs/icon.png" width="128" alt="Sill icon"></p>
<h1 align="center">Sill</h1>
<p align="center">Makes windows on a Mac behave the way they do on Windows.</p>

I moved from Windows to a Mac and kept tripping over the same few things, so I wrote Sill. It's a small menu bar app that changes how closing, minimizing and switching work.

<p align="center"><img src="docs/settings.png" width="480" alt="Sill settings window"></p>

## Features

| Feature | What happens |
| --- | --- |
| **Red button quits** | Closing an app's last window quits the app, as if you pressed ⌘Q. If it asks you to save, Sill waits. |
| **Command-Tab brings windows back** | Switching to an app whose windows are all minimized restores one. If it has no window, a new one opens. |
| **Dock click minimizes** | Click the front app's Dock icon to minimize its windows. Click again to bring them back. |
| **Cut files in Finder** | ⌘X then ⌘V moves files. |
| **⌥E** | Opens a Finder window. Off by default. |
| **⌥D** | Shows the desktop. Off by default. |
| **F5 mutes the microphone** | The Dictation key mutes every microphone, and a crossed-out icon shows in the menu bar until you press it again. Off by default. |
| **Daily backup** | Copies the folders you pick to an external disk or your own cloud folder, encrypted. Off until you set it up. |

You can turn each one off, and list apps that should never quit. ⌥E and ⌥D start off because they type characters such as ´ and ∂ on many keyboard layouts. The mute key starts off because it replaces Dictation.

## Install

Requires macOS 14 or later, on Apple silicon or Intel.

1. Download the `.dmg` from [Releases](../../releases) and drag Sill to Applications.
2. Open Sill. The app isn't notarized by Apple yet, so macOS blocks it the first time. Go to **System Settings > Privacy & Security**, scroll down and click **Open Anyway**.
3. Turn Sill on in **System Settings > Privacy & Security > Accessibility**.

After an update, if Sill stops responding, remove it from the Accessibility list and add it again. macOS treats each new build as a different app until Sill is signed with a developer certificate.

## Backup

Open **Settings > Backup**, add the folders to back up, then choose where to keep them. That can be an external disk, or the folder Google Drive, iCloud Drive or a similar app keeps on your Mac. You sign in to your cloud in its own app, and Sill never sees that account.

- You choose the password. It's stored in your Mac's Keychain. Write it down somewhere else too: if you lose it, nobody can open the backup.
- It runs once a day while Sill is open, and catches up if the Mac was asleep. It waits while you're on a phone hotspot or in Low Data Mode.
- It keeps the last 7 days, 4 weeks and 6 months, and deletes older ones. If you delete a file from your Mac, it eventually leaves the backup too.
- **Restore Last Backup** puts everything in an empty folder you choose. Backups are standard [restic](https://restic.net) repositories, so you can also open them without Sill.

## Privacy

Sill makes no network connections and keeps no logs or history. It needs Accessibility access to see which button you clicked and to notice its shortcuts. Every other key passes straight through and is never stored. Only your settings are saved on your Mac, and the backup password in its Keychain. Backups are written to the folder you choose; if that's a cloud folder, its own app uploads them. Muting uses the microphone's own mute switch, so Sill never listens to it.

## Known limits

- Finder never quits.
- To tell whether an app has a window on another desktop, Sill uses private macOS functions, because there's no public way to ask. That rules out the Mac App Store, and a macOS update could break it. If the functions go missing, Sill leaves apps open.

## Build from source

You need the Xcode Command Line Tools (`xcode-select --install`) with Swift 6 or later.

```bash
scripts/test.sh      # run the tests
scripts/build.sh     # make dist/Sill.app, .dmg and .zip
scripts/install.sh   # build and install to /Applications
```

`Sources/SillCore` holds the logic that can be tested without a screen. `Sources/Sill` is the app.

To release, update the version in `Resources/Info.plist` and `CHANGELOG.md`, then push a matching tag such as `v1.1.0`. GitHub Actions builds the files and opens a draft release.

## Uninstall

Turn off "Open at login" in Sill's settings, quit Sill and move it to the Trash.

## License

[MIT](LICENSE). The app includes [restic](https://github.com/restic/restic), under the [BSD 2-Clause license](Resources/restic-LICENSE.txt).
