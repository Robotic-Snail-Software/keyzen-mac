# Changelog

## 0.1.0

First test release. **Not affiliated with Azeron.** This app writes settings to your keypad. Keep a backup of your profiles.

Requires macOS 14 or later and an Azeron Keyzen with firmware 112. Other firmware may not be supported.

### Works
- Reads the onboard profiles and shows them laid out like the keypad.
- Highlights pressed keys and shows stick movement.
- Edits keyboard bindings for single, long and double press, with hold and turbo. Every save is read back and checked.
- Edits onboard lighting.
- Imports JSON and ZIP profile exports from the Windows and Linux app.

### New, still being tested
- Renaming onboard profiles and editing the stick.
- Creating, duplicating, renaming and editing software profiles, which are stored on the Mac.
- Using a software profile from the Mac (software mode). Macros and layering don't run yet. The keypad returns to its
  onboard profiles when you stop, quit or the Mac sleeps. If the app is force-quit, reopen it or replug the keypad.
- Copying a software profile over an onboard one.
- Exporting profiles for the Windows and Linux app.
- Checking GitHub for new versions once a day. This can be turned off in Settings.

### Known limits
- Only one program can use the keypad at a time. Quit Azeron's software, including inside virtual machines.
- Macros, layering, mouse wheel and profile-switch bindings can't be edited yet.
- Adding and deleting onboard profiles, calibration and firmware updates are not available yet.
