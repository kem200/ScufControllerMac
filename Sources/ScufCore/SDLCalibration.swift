import Foundation

public struct SDLControl: Codable, Equatable, Sendable {
  public let mappingName: String
  public let prompt: String

  public init(mappingName: String, prompt: String) {
    self.mappingName = mappingName
    self.prompt = prompt
  }

  public static let standard: [SDLControl] = [
    SDLControl(mappingName: "a", prompt: "A / Cross"),
    SDLControl(mappingName: "b", prompt: "B / Circle"),
    SDLControl(mappingName: "x", prompt: "X / Square"),
    SDLControl(mappingName: "y", prompt: "Y / Triangle"),
    SDLControl(mappingName: "leftshoulder", prompt: "left bumper"),
    SDLControl(mappingName: "rightshoulder", prompt: "right bumper"),
    SDLControl(mappingName: "back", prompt: "Back / View"),
    SDLControl(mappingName: "start", prompt: "Start / Menu"),
    SDLControl(mappingName: "leftstick", prompt: "left stick click (L3)"),
    SDLControl(mappingName: "rightstick", prompt: "right stick click (R3)"),
    SDLControl(mappingName: "guide", prompt: "Home / Guide"),
  ]
}

public struct SDLCalibration: Codable, Equatable, Sendable {
  public let buttonNumbers: [String: Int]

  public init(buttonNumbers: [String: Int]) {
    self.buttonNumbers = buttonNumbers
  }

  public func mappingString(
    guid: String = EnvisionConstants.sdl2GUID,
    name: String = "SCUF Envision Pro"
  ) -> String {
    let buttonOrder = SDLControl.standard.compactMap { control -> String? in
      guard let number = buttonNumbers[control.mappingName] else { return nil }
      return "\(control.mappingName):b\(number - 1)"
    }
    let fixed = [
      "dpup:h0.1", "dpright:h0.2", "dpdown:h0.4", "dpleft:h0.8",
      "leftx:a0", "lefty:a1", "rightx:a2", "righty:a3",
      "lefttrigger:a4", "righttrigger:a5", "platform:Mac OS X",
    ]
    return ([guid, name] + buttonOrder + fixed).joined(separator: ",") + ","
  }
}

public enum CalibrationEvent: Equatable, Sendable {
  case captured(control: SDLControl, buttonNumber: Int)
  case duplicate(control: SDLControl, buttonNumber: Int)
  case completed(SDLCalibration)
}

public final class ButtonCalibrationSession: @unchecked Sendable {
  public let controls: [SDLControl]
  private var index = 0
  private var waitingForRelease = true
  private var captured: [String: Int] = [:]

  public init(controls: [SDLControl] = SDLControl.standard) {
    self.controls = controls
  }

  public var currentControl: SDLControl? {
    guard controls.indices.contains(index) else { return nil }
    return controls[index]
  }

  public var isComplete: Bool { index >= controls.count }

  public var capturedButtonNumbers: [String: Int] { captured }

  @discardableResult
  public func undoLast() -> (control: SDLControl, buttonNumber: Int)? {
    guard index > 0 else { return nil }
    index -= 1
    let control = controls[index]
    guard let buttonNumber = captured.removeValue(forKey: control.mappingName) else { return nil }
    waitingForRelease = true
    return (control, buttonNumber)
  }

  public func reset() {
    index = 0
    captured.removeAll()
    waitingForRelease = true
  }

  public func process(_ report: EnvisionReport) -> CalibrationEvent? {
    guard let control = currentControl else { return nil }
    if report.buttons == 0 {
      waitingForRelease = false
      return nil
    }
    guard !waitingForRelease, report.buttons.nonzeroBitCount == 1 else { return nil }

    let buttonNumber = report.buttons.trailingZeroBitCount + 1
    waitingForRelease = true
    if captured.values.contains(buttonNumber) {
      return .duplicate(control: control, buttonNumber: buttonNumber)
    }

    captured[control.mappingName] = buttonNumber
    index += 1
    if isComplete {
      return .completed(SDLCalibration(buttonNumbers: captured))
    }
    return .captured(control: control, buttonNumber: buttonNumber)
  }
}
