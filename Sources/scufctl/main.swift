import CoreFoundation
import Foundation
import ScufCore

private func usage() {
  print(
    """
    scufctl — SCUF Envision Pro diagnostics and macOS bridge

    Usage:
      scufctl doctor
      scufctl list
      scufctl monitor [seconds] [--raw]
      scufctl dump-features
      scufctl sdl-mapping
      scufctl bridge [seconds] [--profile path/to/profile.json]

    No command writes vendor configuration or firmware reports.
    """)
}

private func hex(_ bytes: [UInt8]) -> String {
  bytes.map { String(format: "%02x", $0) }.joined(separator: " ")
}

private func runLoop(seconds: Double?) {
  let until = seconds.map { Date().addingTimeInterval($0) }
  repeat {
    RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.05))
  } while until.map { Date() < $0 } ?? true
}

let arguments = Array(CommandLine.arguments.dropFirst())
let command = arguments.first ?? "doctor"

switch command {
case "help", "--help", "-h":
  usage()

case "doctor", "list":
  let monitor = HIDDeviceMonitor()
  do {
    try monitor.start()
    RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.15))
    let devices = monitor.currentlyMatchedDevices()
    if devices.isEmpty {
      print("No wired SCUF Envision Pro found (expected VID:2E95 PID:434D).")
      exit(2)
    }
    print("Found \(devices.count) HID interface(s):")
    for device in devices {
      print("  \(device)")
    }
    if command == "doctor" {
      // The physical descriptor nests the Game Pad collection under the
      // FF58 vendor top-level collection, so PrimaryUsage alone is not 1/5.
      let hasGamepad = devices.contains { $0.primaryUsagePage == 0xFF58 }
      print(
        hasGamepad
          ? "PASS: generic gamepad interface is present." : "FAIL: gamepad interface is missing.")
      print("SDL mapping: \(EnvisionConstants.sdlMapping)")
    }
  } catch {
    fputs("error: \(error)\n", stderr)
    exit(1)
  }

case "monitor":
  let raw = arguments.contains("--raw")
  let seconds =
    arguments.dropFirst().first(where: { !$0.hasPrefix("--") }).flatMap(Double.init) ?? 10
  var lastPrinted = Date.distantPast
  let monitor = HIDDeviceMonitor { reportID, bytes, _ in
    guard reportID == EnvisionConstants.gamepadReportID else {
      if raw { print(String(format: "id:%02x [%d] %@", reportID, bytes.count, hex(bytes))) }
      return
    }
    if let report = EnvisionReport(bytes: bytes, reportID: reportID) {
      guard Date().timeIntervalSince(lastPrinted) >= 0.05 else { return }
      lastPrinted = Date()
      print(raw ? "\(report) raw:\(hex(bytes))" : report.description)
    } else {
      print(String(format: "id:%02x undecoded [%d] %@", reportID, bytes.count, hex(bytes)))
    }
  }
  do {
    try monitor.start()
    print("Monitoring for \(seconds)s; move controls and press each button…")
    runLoop(seconds: seconds)
  } catch {
    fputs("error: \(error)\n", stderr)
    exit(1)
  }

case "dump-features":
  let monitor = HIDDeviceMonitor()
  do {
    try monitor.start()
    RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.15))
    for (index, device) in monitor.matchedDeviceReferences().enumerated() {
      print("interface \(index):")
      for reportID in [0x0C, 0x01, 0x02, 0x03, 0x58] {
        do {
          let bytes = try monitor.featureReport(device: device, reportID: reportID)
          print(String(format: "  feature %02x [%d]: %@", reportID, bytes.count, hex(bytes)))
        } catch {
          print(String(format: "  feature %02x: unavailable", reportID))
        }
      }
    }
  } catch {
    fputs("error: \(error)\n", stderr)
    exit(1)
  }

case "sdl-mapping":
  print(EnvisionConstants.sdlMapping)

case "bridge":
  let seconds = arguments.dropFirst().first(where: { !$0.hasPrefix("--") }).flatMap(Double.init)
  let profile: ControllerProfile
  if let flag = arguments.firstIndex(of: "--profile"), arguments.indices.contains(flag + 1) {
    do {
      profile = try JSONDecoder().decode(
        ControllerProfile.self,
        from: Data(contentsOf: URL(fileURLWithPath: arguments[flag + 1]))
      )
    } catch {
      fputs("error: unable to load profile: \(error)\n", stderr)
      exit(66)
    }
  } else {
    profile = .default
  }
  do {
    let virtual = try VirtualGamepad()
    let monitor = HIDDeviceMonitor { reportID, bytes, _ in
      guard let report = EnvisionReport(bytes: bytes, reportID: reportID) else { return }
      do { try virtual.send(report.applying(profile)) } catch {
        fputs("bridge: \(error)\n", stderr)
      }
    }
    try monitor.start()
    print("Bridge active. Press Control-C to stop.")
    runLoop(seconds: seconds)
    withExtendedLifetime(virtual) {}
  } catch {
    fputs("error: \(error)\n", stderr)
    exit(1)
  }

default:
  usage()
  exit(64)
}
