# Keyzen for macOS

An unofficial, native macOS app for the Azeron Keyzen keypad. Early development.

**Not affiliated with, endorsed by or supported by Azeron.** Azeron and Keyzen are trademarks of their owner. This project
contains no Azeron code, artwork or firmware. Use it at your own risk and keep a backup of your profiles.

## Status

Tested on a Keyzen with firmware 112.

| Feature | State |
|---|---|
| Read onboard profiles | Works |
| Edit key bindings (single, long and double press, hold, turbo) | Works, verified by reading back |
| Lighting, sensor and stick settings | View only |
| Software mode, per-app profile switching, import/export | Not started |
| Firmware updates | Not started |

Only one program can talk to the keypad at a time. Close other Azeron software, including inside virtual machines.

## Build

Requires macOS 14 or later and Xcode.

```sh
cd KeyzenKit
swift test
./build-app.sh      # creates build/Keyzen.app, ad hoc signed
```

`keyzenctl` is a command line tool: `swift run keyzenctl profiles` prints the onboard profiles.
Do not run `keyzenctl write-test` on a keypad whose third profile matters to you.

The HID protocol notes are in [docs/PROTOCOL.md](docs/PROTOCOL.md).
