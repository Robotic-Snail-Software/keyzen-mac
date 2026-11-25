# Keyzen for macOS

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
| Edit keyboard bindings: single, long and double press, hold, turbo | Implemented; each save is read back and checked |
| Highlight pressed keys and show stick movement | Works |
| Import software profiles (JSON or ZIP) from the Windows and Linux app | Works, checked with a Windows 2.0.3 ZIP export |
| Export profiles as JSON for the Windows and Linux app | Implemented, not yet imported there |
| Stick, lighting and sensor settings | View only |
| Firmware updates | Planned, last |

### Roadmap

- [ ] Use and edit software profiles (stored on the computer instead of the keypad), as in the Windows app
- [ ] Copy software profiles to the keypad
- [ ] Profile icons and backgrounds in archives
- [ ] Switch software profiles automatically per app
- [ ] Edit stick, lighting and sensor settings, and profile names
- [ ] Mouse, media, macro, gamepad and profile-switch bindings
- [ ] Add, delete and copy onboard profiles
- [ ] Calibration
- [ ] Themes and backgrounds
- [ ] Restore from backups
- [ ] Signed and notarized releases
- [ ] Firmware updates

Only the Keyzen is supported. Other Azeron devices are not.

## Requirements

- macOS 14 or later
- Xcode with Swift 6 to build from source

The app opens only the keypad's configuration interface, so it does not need Input Monitoring permission.

## Build and run

```sh
git clone https://github.com/jmcsmith/keyzen-mac.git
cd keyzen-mac/KeyzenKit
swift test
./build-app.sh
open build/Keyzen.app
```

`build-app.sh` signs the app ad hoc, for use on the Mac that built it. Signed and notarized releases are planned.

## Using it

1. Quit other Azeron software, including inside virtual machines. Only one program can talk to the keypad at a time, and this app holds it while open.
2. Open the app. It reads the profiles stored on the keypad.
3. Pick a profile, click a key, choose a binding and save.

Before each save the app checks that the keypad has not changed and writes a record of its key bindings to
`~/Library/Application Support/Keyzen/Backups`. It cannot restore from those files yet.

### Moving profiles between computers

Import reads the JSON and ZIP files exported by the Windows and Linux app and keeps them as software profiles on this Mac.
Fields this app does not understand are kept, so exporting again does not lose them. Images in ZIP archives are skipped.
Export writes the selected profile as JSON. Onboard profiles with bindings that can't be converted are refused, not changed.

### Command line

```sh
swift run keyzenctl            # firmware version
swift run keyzenctl profiles   # print onboard profiles
```

> [!WARNING]
> `keyzenctl write-test` is a hardware test that writes to the third onboard profile and then restores it.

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
| `KeyzenKit/Tests` | Tests, using an anonymised capture |
| `docs/PROTOCOL.md` | Notes on the HID protocol |

## Contributing

Do not add Azeron's installers, firmware, artwork or code to this repository, and remove personal bindings from captures.

## License

No license has been chosen yet, so all rights are reserved for now.
