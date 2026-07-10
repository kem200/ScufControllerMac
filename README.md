# ScufControllerMac

An experimental, open macOS 26 compatibility layer for the SCUF Envision Pro.
The current code reads and decodes the real controller at its native 1 kHz HID
rate, emits an SDL mapping for games that use SDL/Steam Input, provides safe
read-only feature-report inspection, and contains an entitlement-ready virtual
gamepad bridge with configurable deadzones and Y-axis inversion.

## What works now

- Detects the wired controller (`VID 2E95`, `PID 434D`).
- Decodes both sticks, both analog triggers, D-pad, and 19 buttons from report 6.
- Supplies an SDL2 controller mapping for SDL-based games.
- Creates a normalized virtual HID gamepad when the executable is signed with
  Apple's restricted virtual-HID entitlement.
- Reads candidate feature reports without writing undocumented commands.

Wireless receiver identity, RGB, hardware remapping, macros, and firmware
operations are not yet decoded. See [protocol notes](docs/protocol.md).

## Build and inspect

Requires Xcode 26 and macOS 15 or later (tested on macOS 26.3):

```sh
swift build
swift test
.build/debug/scufctl doctor
.build/debug/scufctl monitor 10 --raw
.build/debug/scufctl dump-features
```

The monitor is rate-limited for readability even though input is consumed at
the controller's full report rate.

## Use with an SDL game today

```sh
chmod +x scripts/run-with-scuf.sh
scripts/run-with-scuf.sh /path/to/an/SDL-game
```

Or copy the value printed by `scufctl sdl-mapping` into
`SDL_GAMECONTROLLERCONFIG`. Games using Apple's GameController framework rather
than SDL need the virtual bridge below.

## Virtual gamepad bridge

```sh
.build/debug/scufctl bridge --profile Config/default-profile.json
```

On an ordinary unsigned build macOS will reject creation and print a precise
error. This is an OS security boundary, not a missing USB driver: Apple states
that virtual HID creation requires `com.apple.developer.hid.virtual.device`.
The requested entitlement is included in `ScufEnvision.entitlements`, but it
must be authorized in the signing profile for the developer team. See Apple's
[virtual device documentation](https://developer.apple.com/documentation/corehid/creatingvirtualdevices)
and [DriverKit entitlement guidance](https://developer.apple.com/documentation/driverkit/requesting-entitlements-for-driverkit-development).

A DriverKit USB driver is deliberately not the first implementation: Apple is
already transporting every input report correctly. Replacing that working
layer would add installation, signing, and security complexity without fixing
the actual issue, which is framework classification and translation.

## Safety

`scufctl` does not send vendor configuration or firmware reports. Unknown
feature/output-report brute force can corrupt onboard profiles or firmware.
The safe route to iCUE-equivalent customization is differential capture of
known reversible iCUE actions, described in the protocol notes.
