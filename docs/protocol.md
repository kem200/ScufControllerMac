# SCUF Envision Pro protocol notes

These observations were captured from a wired retail controller on macOS 26.3.
They are intentionally separated into confirmed facts and hypotheses.

## Confirmed USB identity

- Manufacturer: `Scuf Gaming`
- Product: `SCUF Envision Pro Controller`
- Vendor ID: `0x2E95`
- Wired product ID: `0x434D`
- Poll interval: 1 ms
- Apple attaches `AppleUserUSBHostHIDDevice`; no custom kernel driver is needed to read it.

## Input report `0x06`

The gamepad application collection is nested under a vendor `0xFF58` top-level
collection. macOS therefore records the interface primary usage as `FF58/0001`
instead of Generic Desktop/Game Pad (`0001/0005`). This is a likely reason the
GameController framework does not claim the controller.

The callback report is 16 bytes including the report ID:

| Offset | Bits | Meaning | Range |
| --- | ---: | --- | --- |
| 0 | 8 | Report ID | `0x06` |
| 1 | 16 | Left X, little-endian signed | -32768…32767 |
| 3 | 16 | Left Y | -32768…32767 |
| 5 | 16 | Right X | -32768…32767 |
| 7 | 16 | Right Y | -32768…32767 |
| 9.0 | 10 | Left trigger | 0…1023 |
| 10.2 | 10 | Right trigger | 0…1023 |
| 11.4 | 4 | Hat; neutral is 8 | 0…8 |
| 12.0 | 19 | HID buttons 1…19 | bitmask |
| 14.3 | 13 | Vendor-reserved input | unknown |

The physical HID descriptor also declares output report `0x09` with 12 bytes.
Its purpose is not yet confirmed; do not send arbitrary data to it.

## Other HID interfaces

The second interface has consumer, telephony, LED, and vendor `0xFF42`
collections. It declares 63-byte vendor reports with IDs `0x01`, `0x02`,
`0x03`, and feature report `0x0C`. These are likely used by iCUE for RGB,
profiles, and device configuration, but their command format is not public.

## Safe reverse-engineering plan

1. On a Windows test machine, install iCUE plus USBPcap/Wireshark.
2. Capture baseline traffic after plugging the controller in.
3. Change exactly one iCUE setting at a time (one RGB channel, one deadzone,
   one remap) and save each capture separately.
4. Diff only host-to-device output/feature reports. Look for a command byte,
   payload length, sequence, and checksum.
5. Replay only already-captured, reversible commands against the same firmware.
6. Add each understood command here with firmware version and a fixture test.

Firmware-update traffic is explicitly out of scope until the ordinary command
protocol and recovery procedure are understood.

## Entitlement-free compatibility

The physical input path does not require DriverKit or Virtual HID privileges.
`scufctl calibrate` identifies the HID usage number for each standard button and
generates an SDL mapping. `scufctl keyboard` can translate selected button edges
into ordinary keyboard events after the user grants Accessibility permission.
Neither path writes to the controller.
