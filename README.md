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
- Includes an interactive calibration wizard to generate the exact button mapping.
- Can map controller buttons to keyboard keys using ordinary Accessibility permission.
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
.build/debug/scufctl buttons 30
.build/debug/scufctl calibrate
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

The bundled wired mapping was verified against a physical Envision Pro. You can
still generate a controller-specific mapping for another hardware or firmware
revision by following the prompts from:

```sh
.build/debug/scufctl calibrate
```

This saves `Config/sdl-calibration.json` and prints the completed SDL mapping.
`scripts/run-with-scuf.sh` automatically uses that file on subsequent launches.
The wizard shows every captured assignment as it progresses. Type `u` and Enter
to undo the last capture, `r` and Enter to restart, or `q` and Enter to cancel
without changing a file. Nothing is saved until you review the completed table
and type `s` and Enter.

## Map extra buttons to keyboard keys

This path does not require the Virtual HID entitlement. First use
`scufctl buttons 30` to learn which HID button number each paddle or SAX button
produces. Copy `Config/example-keyboard-profile.json`, edit the button numbers
and key names, then run:

```sh
.build/debug/scufctl keyboard Config/example-keyboard-profile.json
```

On first run, macOS asks you to allow the executable under System Settings →
Privacy & Security → Accessibility. The mapping remains active only while the
command is running. Run `scufctl keyboard-keys` to list accepted key names.

To look for a connected wireless receiver or a future hardware revision, use
`scufctl discover`; it lists every HID interface using SCUF vendor ID `0x2E95`
without assuming the wired product ID.

## GeForce NOW status

The native GeForce NOW app bundles SDL2, but its SDL runtime currently reports
zero joysticks for the physical Envision Pro because the controller's top-level
HID usage is vendor-defined. An SDL mapping can correct controls only after SDL
discovers a joystick, so the entitlement-free mapping does not make GeForce NOW
recognize this device as a gamepad. Recheck the installed app at any time with:

```sh
scripts/probe-geforce-now.sh
```

The Virtual HID bridge is expected to resolve this by publishing a normal
Generic Desktop/Game Pad top-level device.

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
