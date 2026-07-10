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
      scufctl discover
      scufctl monitor [seconds] [--raw]
      scufctl buttons [seconds]
      scufctl calibrate [output.json]
      scufctl keyboard <profile.json> [seconds]
      scufctl dump-features
      scufctl sdl-mapping [calibration.json]
      scufctl keyboard-keys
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

private final class CalibrationCoordinator: @unchecked Sendable {
  let session = ButtonCalibrationSession()
  private(set) var completedCalibration: SDLCalibration?
  private(set) var shouldSave = false
  private(set) var cancelled = false

  func process(_ report: EnvisionReport) {
    guard let event = session.process(report) else { return }
    switch event {
    case .captured:
      render()
    case .duplicate(let control, let buttonNumber):
      print("\n⚠️  HID button \(buttonNumber) is already assigned. Retry \(control.prompt).")
      render()
    case .completed(let calibration):
      completedCalibration = calibration
      render()
    }
  }

  func command(_ rawCommand: String) {
    let command = rawCommand.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    switch command {
    case "u", "undo":
      if let removed = session.undoLast() {
        completedCalibration = nil
        shouldSave = false
        print("\n↩︎ Removed \(removed.control.prompt) → HID button \(removed.buttonNumber).")
      } else {
        print("\nNothing to undo.")
      }
      render()
    case "r", "restart":
      session.reset()
      completedCalibration = nil
      shouldSave = false
      print("\n↺ Calibration restarted.")
      render()
    case "s", "save":
      guard completedCalibration != nil else {
        print("\nFinish all requested controls before saving.")
        return
      }
      shouldSave = true
    case "q", "quit":
      cancelled = true
    case "":
      break
    default:
      print("\nUnknown command. Use u, r, s, or q followed by Enter.")
    }
  }

  func render() {
    print("\n────────────────────────────────────────")
    print("SCUF button calibration")
    print("Progress: \(session.capturedButtonNumbers.count)/\(session.controls.count)")
    for control in session.controls {
      if let number = session.capturedButtonNumbers[control.mappingName] {
        print("  ✓ \(control.prompt): HID button \(number)")
      } else if control == session.currentControl {
        print("  → PRESS NOW: \(control.prompt)")
      } else {
        print("  · \(control.prompt)")
      }
    }
    if completedCalibration != nil {
      print(
        "\nReview the table. Type s + Enter to save, u + Enter to undo, or r + Enter to restart.")
    } else {
      print("\nPress and release the highlighted control.")
      print("Type u + Enter to undo, r + Enter to restart, or q + Enter to quit.")
    }
  }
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

case "discover":
  let monitor = HIDDeviceMonitor(productID: nil)
  do {
    try monitor.start()
    RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.2))
    let devices = monitor.currentlyMatchedDevices()
    if devices.isEmpty {
      print("No HID devices from SCUF vendor 0x2E95 are connected.")
      exit(2)
    }
    print("SCUF HID interfaces:")
    for device in devices { print("  \(device)") }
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

case "buttons":
  let seconds = arguments.dropFirst().first.flatMap(Double.init) ?? 30
  var previousButtons: UInt32 = 0
  var previousHat: UInt8 = 8
  let monitor = HIDDeviceMonitor { reportID, bytes, _ in
    guard let report = EnvisionReport(bytes: bytes, reportID: reportID) else { return }
    guard report.buttons != previousButtons || report.hat != previousHat else { return }
    let pressed = report.buttons & ~previousButtons
    let released = previousButtons & ~report.buttons
    if pressed != 0 {
      let numbers = (0..<19).filter { pressed & (1 << $0) != 0 }.map { String($0 + 1) }
      print("pressed button \(numbers.joined(separator: ", "))")
    }
    if released != 0 {
      let numbers = (0..<19).filter { released & (1 << $0) != 0 }.map { String($0 + 1) }
      print("released button \(numbers.joined(separator: ", "))")
    }
    if report.hat != previousHat { print("hat \(report.hat)") }
    previousButtons = report.buttons
    previousHat = report.hat
  }
  do {
    try monitor.start()
    print("Reporting button and D-pad changes for \(seconds)s…")
    runLoop(seconds: seconds)
  } catch {
    fputs("error: \(error)\n", stderr)
    exit(1)
  }

case "calibrate":
  let outputPath = arguments.dropFirst().first ?? "Config/sdl-calibration.json"
  let coordinator = CalibrationCoordinator()
  let monitor = HIDDeviceMonitor { reportID, bytes, _ in
    guard let report = EnvisionReport(bytes: bytes, reportID: reportID) else { return }
    coordinator.process(report)
  }
  do {
    try monitor.start()
    FileHandle.standardInput.readabilityHandler = { handle in
      let data = handle.availableData
      guard !data.isEmpty, let input = String(data: data, encoding: .utf8) else { return }
      for line in input.split(whereSeparator: \.isNewline) {
        DispatchQueue.main.async { coordinator.command(String(line)) }
      }
    }
    defer { FileHandle.standardInput.readabilityHandler = nil }
    print("Release all controller inputs before starting.")
    coordinator.render()
    let deadline = Date().addingTimeInterval(300)
    while !coordinator.shouldSave, !coordinator.cancelled, Date() < deadline {
      RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.02))
    }
    guard !coordinator.cancelled else {
      print("Calibration cancelled; no file was changed.")
      exit(0)
    }
    guard coordinator.shouldSave, let calibration = coordinator.completedCalibration else {
      fputs("error: calibration timed out\n", stderr)
      exit(75)
    }
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
    let destination = URL(fileURLWithPath: outputPath)
    try FileManager.default.createDirectory(
      at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
    try encoder.encode(calibration).write(to: destination, options: .atomic)
    print("Calibration saved to \(destination.path)")
    print("SDL mapping:\n\(calibration.mappingString())")
  } catch {
    fputs("error: \(error)\n", stderr)
    exit(1)
  }

case "keyboard":
  guard arguments.count >= 2 else {
    fputs("usage: scufctl keyboard <profile.json> [seconds]\n", stderr)
    exit(64)
  }
  let profileURL = URL(fileURLWithPath: arguments[1])
  let seconds = arguments.count >= 3 ? Double(arguments[2]) : nil
  do {
    let profile = try JSONDecoder().decode(
      KeyboardProfile.self, from: Data(contentsOf: profileURL))
    let mapper = try KeyboardMapper(profile: profile)
    guard KeyboardMapper.isAccessibilityAuthorized else {
      KeyboardMapper.requestAccessibilityAuthorization()
      print(
        "Allow scufctl in System Settings → Privacy & Security → Accessibility, then run this command again."
      )
      exit(77)
    }
    let monitor = HIDDeviceMonitor { reportID, bytes, _ in
      guard let report = EnvisionReport(bytes: bytes, reportID: reportID) else { return }
      do { try mapper.process(report) } catch { fputs("keyboard: \(error)\n", stderr) }
    }
    try monitor.start()
    let assignments = profile.buttonKeys.sorted { $0.key < $1.key }
      .map { "button \($0.key)→\($0.value)" }.joined(separator: ", ")
    print("Keyboard mapping active: \(assignments)")
    print("Press Control-C to stop.")
    runLoop(seconds: seconds)
    mapper.releaseAll()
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
  if arguments.count >= 2 {
    do {
      let calibration = try JSONDecoder().decode(
        SDLCalibration.self,
        from: Data(contentsOf: URL(fileURLWithPath: arguments[1])))
      print(calibration.mappingString())
    } catch {
      fputs("error: unable to load calibration: \(error)\n", stderr)
      exit(66)
    }
  } else {
    print(EnvisionConstants.sdlMapping)
  }

case "keyboard-keys":
  print(KeyboardMapper.supportedKeyNames.joined(separator: ", "))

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
