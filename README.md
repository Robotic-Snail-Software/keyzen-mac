# Configurator for the Azeron Keyzen

An unofficial, native macOS app for the Azeron Keyzen keypad, written in Swift and SwiftUI. Azeron's own software runs on
Windows and Linux; this project aims to bring the same features to the Mac.

> [!IMPORTANT]
> This project is not affiliated with, endorsed by or supported by Azeron. Azeron and Keyzen are trademarks of their owner.
> The repository contains no Azeron software, artwork or firmware. It writes settings to your keypad. Use it at your own risk.

## Status

Early development. There are no releases yet. Tested on one Keyzen with firmware 112; other firmware may use a profile
format the app does not support, in which case it reports that and stops.

| Feature | State |
|---|---|
| Read onboard profiles | Works |
| Device-shaped view of your bindings | Works |
| Edit keyboard bindings: single, long and double press, hold, turbo | Works; each save is read back and checked |
| Highlight pressed keys and show stick movement | Works |
| Import software profiles (JSON or ZIP) from the Windows and Linux app | Works, checked with a Windows 2.0.3 ZIP export |
| Export profiles as JSON for the Windows and Linux app | Implemented, not yet imported there |
| Edit onboard lighting | Works |
| Rename onboard profiles; edit the stick | Implemented; commands tested on hardware, screens being tested |
| Copy a software profile over an onboard one | Implemented; commands tested on hardware, screens being tested |
| Create, duplicate, rename and edit software profiles | Implemented, being tested |
| Use a software profile from the Mac: single, long and double press of keyboard, mouse and gamepad bindings | Implemented, being tested |
| Check for updates | Implemented; there are no releases yet |
| Sensor and sensitivity settings | View only |
| Firmware updates | Planned, last |

### Roadmap

- [ ] Software profiles: macros, layering and lighting while in use
- [ ] Profile icons and backgrounds in archives
- [ ] Switch software profiles automatically per app
- [ ] Edit sensor settings and the remaining stick options
- [ ] Edit mouse, media, macro, gamepad and profile-switch bindings
- [ ] Add, delete and copy onboard profiles
- [ ] Calibration
- [ ] Themes and backgrounds
- [ ] Restore from backups
- [ ] Signed and notarized releases on GitHub
- [ ] Firmware updates

Only the Keyzen is supported. Other Azeron devices are not.

## Requirements

- macOS 14 or later
- Xcode with Swift 6 to build from source

The app opens only the keypad's configuration interface, so it does not need Input Monitoring permission.

## Build and run

```sh
git clone https://github.com/Robotic-Snail-Software/keyzen-mac.git
cd keyzen-mac/KeyzenKit
swift test
./build-app.sh
open "build/Configurator for the Azeron Keyzen.app"
```

`build-app.sh` signs the app ad hoc, for use on the Mac that built it.

`release.sh` builds a universal app, signs it with a Developer ID certificate, has Apple notarize it and makes a ZIP. It needs
the certificate and a `notarytool` profile in your keychain. It publishes nothing. With `DRAFT=1` it also makes a draft
GitHub release for you to review. No release has been made with it yet.
Releases will be on GitHub only, not the Mac App Store. See [RELEASING.md](RELEASING.md).

## Using it

1. Quit other Azeron software, including inside virtual machines. Only one program can talk to the keypad at a time, and
   this app holds it while open.
2. Open the app. It reads the profiles stored on the keypad.
3. Pick a profile, click a key, choose a binding and save. The Stick and Lighting & Sensor tabs work the same way.
4. Control-click an onboard profile to rename it or save a copy as a software profile.
5. Use the + button for a new software profile. Software profiles are stored on this Mac; editing one does not touch the
   keypad unless it is in use.

Before each save the app checks that the keypad has not changed and writes a record of its key bindings to
`~/Library/Application Support/Keyzen/Backups`. Afterwards it reads everything back. If the result is not what it expected,
it tries to put the old settings back and tells you. It cannot restore from the backup files yet.

### Moving profiles between computers

- **Import** reads the JSON and ZIP files exported by the Windows and Linux app and keeps them as software profiles on this
  Mac. Fields this app does not understand are kept, so exporting again does not lose them. Images in ZIP archives are skipped.
- **Export** writes the selected profile as JSON. Onboard profiles with bindings that can't be converted are refused, not changed.
- **Copy to Keyzen**, in a software profile's context menu, replaces an onboard profile's bindings, stick and lighting. Bindings
  the app can't store yet, such as macros, are cleared, and it lists those buttons before you confirm.

- **Use This Profile**, in the same menu, runs a software profile while the app is open. Single, long and
  double presses run; macros and layering don't yet. The profile's stick settings are sent too. The keypad returns to its onboard profiles when you stop, quit or the Mac
  sleeps. If the app is killed, reopen it or replug the keypad to bring the onboard profiles back.

### Updates

Once a day the app asks GitHub whether there is a newer release. Nothing about you or your keypad is sent. Turn it off in
Settings. It opens the download page and installs nothing.

### Command line

Quit the app first, then from `KeyzenKit`:

```sh
swift run keyzenctl            # firmware version
swift run keyzenctl profiles   # print onboard profiles
```

> [!WARNING]
> `keyzenctl write-test`, `edit-test` and `copy-test` are hardware tests that write to the third onboard profile and then
> restore it. They do nothing unless that profile is named "Profile #3".

## Troubleshooting

| Problem | Try |
|---|---|
| No Keyzen found | Check the cable, and that a virtual machine has not captured the device |
| macOS would not open the Keyzen | Quit other software that uses it |
| Profile data was incomplete | Quit other Azeron software, then reload |

## Project layout

| Path | Contents |
|---|---|
| `KeyzenKit/Sources/KeyzenKit` | HID transport, packet and profile codec |
| `KeyzenKit/Sources/KeyzenApp` | SwiftUI app |
| `KeyzenKit/Sources/keyzenctl` | Command line tool |
| `KeyzenKit/Icon` | App icon and the script that draws it |
| `KeyzenKit/Tests` | Tests, using an anonymised capture |
| `docs/PROTOCOL.md` | Notes on the HID protocol |

## Contributing

Do not add Azeron's installers, firmware, artwork or code to this repository, and remove personal bindings from captures.

## License

[MIT](LICENSE). Copyright 2026 Robotic Snail Software LLC.

The license covers this project's code only. It grants no rights to Azeron's names, software or firmware.
