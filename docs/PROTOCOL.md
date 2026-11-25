# Keyzen vendor HID protocol

Status: **[live]** confirmed on a Keyzen with firmware 112; **[static]** inferred from the vendor software, not yet exercised.

## Transport [live]
VID 0x16D0, PID 0x13EA, usage page 0xFF01, usage 0x101. 64-byte input and output reports, no report ID, zero padded.
Opening only this collection does not need Input Monitoring; the keyboard/mouse/joystick collections are not touched.

| byte | meaning |
|---|---|
| 0-1 | total payload size: big-endian from host [static], little-endian from device [live] |
| 2 | message type |
| 3 | echo counter, (n+1) % 255 |
| 4 | total pages |
| 5 | page, 1-based |
| 6 | payload bytes in this page (max 57) |
| 7.. | payload |

Multi-byte payload values: host to device big-endian, device to host little-endian [static].
Message IDs 1-60: see `KeyzenKit/Sources/KeyzenKit/MessageType.swift`. 12 (reset) and 13 (DFU) disrupt the device.

## Replies
- FIRMWARE_VERSION (5): `[version, deviceType]`, Keyzen = 9 [live: 112, 9]
- DEVICE_DIAGNOSTICS (53): 11 bytes, received after a FIRMWARE_VERSION query [live]; it carried our echo value while the
  version reply carried 1, so echo is not a reliable request/reply key. Field layout not decoded yet

## Rules learned on hardware [live]
- Only one program may read at a time. Two readers acknowledging one stream corrupt it, so KeyzenKit opens the collection exclusively.
- If an ack is late the device resends the piece with the same echo. A stream may start over at page 0.
- BUTTON_BIND (10), verified for single, long and double press with hold, turbo and delays: `[profile, button, press 0/1/2, type, pin1, pin2, 4 x u16 key,
  3 x u16 meta, hold, u16 hold time, turbo, turbo interval]`, big-endian; long and double press add a u16 delay.
  Reply: type 10, empty. The change is stored at once. Type 6 (disabled) with zero keys restores an empty button.

- Verified by write and read back on profile index 2, big-endian:
  - 16 name: profile, length, characters (stored with a terminator, 20 bytes at most)
  - 47 lighting: profile, effect, 3 x stored RGB, 3 x on, brightness
  - 45 stick keys: profile, type, u16 upper, lower, angle, sensitivity, then 4 x 12 u16 keys (two pages)
  - 50 stick options: profile, vertical cone, horizontal cone, eight-way, mouse sensitivity, throttle, smoothing, trigger,
    combined, combined magnitude, hold, hold magnitude, hold type, 3 x u16 hold keys, rotate button, angle lock, lock angle,
    lock size, right stick, invert x, invert y
  - 10 also stores mouse button, XInput button, DirectInput and DPad types with raw values
- Stored RGB is the screen color with exponents 2.1, 3.6 and 3.0 per channel.

## Software mode
- Switching to software (6, `[0]`) sends RELEASED_ALL_BUTTONS (52) and replies `[0]`. `[1]` goes back and replies `[1]`.
  Profiles read back unchanged afterwards [live].
- The mode is held in RAM and the keypad starts in onboard mode [static, firmware 112]. Handling FIRMWARE_VERSION (5) also
  returns it to onboard mode and selects text events; handling KEYPAD_DETAILS (2) selects binary events [static].
- The keypad does the typing. The host answers each press with SOFTWARE_BUTTON (32), big-endian. One keyboard key is [live],
  other types and fields are [static]:
  - press: `[1, type, 0, button, has other actions, hold, u16 hold time, turbo, u16 turbo interval, trigger, 7 x u16 codes]`
  - release: `[0, type, 0, button, 0, 0]`
- 42 releases all software buttons. 38 sets the stick until the mode changes: type, release flag, the four limits
  from 45, the options from 50, then the keys from 45. Acknowledged once per page; profiles unchanged [live]. Its effect on
  movement has not been observed.

## Live input
Not framed as packets: ASCII text ending in CR LF, then an empty report. `BP_<id>` pressed and `BR_<id>` released [live].
`JOY_<id>_<x>_<y>` stick, 0 to 1024 with y increasing downward [live]. Input 23 is the stick click [live].
BUTTON_POSITION (57, id and 1/0) and JOYSTICK_POSITION (55, two i16) are the binary
forms [static]. PING (18) is answered with `[1]` [live]; the vendor app sends it every 3 seconds.

## Host commands [static] (payload)
| id | payload |
|---|---|
| 2, 5, 14, 18, 19, 27, 31, 33, 41*, 42, 43, 46, 51, 59 | empty (*41 carries a random 1-60000 device id, u16) |
| 6 mode | 1 onboard, 0 software; echoed in the reply [live] |
| 16 profile name | profile index, length, characters |
| 20 | enabled |
| 21, 22 | enabled, u16 |
| 26, 28, 29, 30 | profile index |
| 34, 48 | value |
| 49 | enabled, u16 angle |
| 44 LED effect | effect, 3 x RGB (gamma corrected), 3 x on, brightness |

## Device details (2)
Several layout versions exist; which one the Keyzen uses is not confirmed. Not read live yet.

## Profile read [live, firmware 112, payload version 12]
Send 46, then ack every valid piece with 43. Decoder: `ProfileDecoder.swift`. Values are little-endian.
In this stream the page field counts records across all profiles from 0 to total inclusive (108 records, total 107).
Each piece starts `[record, kind, isLast, xor of the first three]`; a record continues until isLast. A repeated echo is a duplicate.

| kind | length | contents |
|---|---|---|
| 0 header | varies | 0, version, profile index, name length, name, padding |
| 1 settings | 32 | 1, u16 sensitivity index, 5 x u16 sensitivity, sensor on, i16 angle, 3 x RGB, 3 x LED on, effect, brightness, 2 pad |
| 2 button | 68 | 2, id, pin1, pin2, 3 types, 3 x (4 u16 keys + 3 u16 metas), u16 feature delay, u16 double delay, hold bits, 3 x (u16 hold time, turbo, turbo interval), 2 pad |
| 2 stick (id 24) | 134 | 2, id, pins, 3 types, u16 upper, u16 lower, i16 angle, u16 sensitivity, 2 cones, eight-way, 4 x 12 u16 keys, then 18 bytes of options and 2 pad |

Field positions match values in the capture. Hold, turbo, delays and long/double press are confirmed by write and read back. Fields that were zero or default
there (inversion, angle lock, "sensitivity" at stick offset 13) are [static] only. Mouse-wheel layouts are [static] and unseen.
Grid positions of inputs: `KeyzenApp/DeviceLayout.swift`.
Codes: 0xF000 | HID usage, 0xE000 | modifier bit.
