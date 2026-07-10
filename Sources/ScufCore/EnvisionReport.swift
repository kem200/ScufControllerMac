import Foundation

public struct EnvisionReport: Equatable, Sendable, CustomStringConvertible {
  public let leftX: Int16
  public let leftY: Int16
  public let rightX: Int16
  public let rightY: Int16
  public let leftTrigger: UInt16
  public let rightTrigger: UInt16
  public let hat: UInt8
  public let buttons: UInt32

  public init(
    leftX: Int16, leftY: Int16, rightX: Int16, rightY: Int16,
    leftTrigger: UInt16, rightTrigger: UInt16, hat: UInt8, buttons: UInt32
  ) {
    self.leftX = leftX
    self.leftY = leftY
    self.rightX = rightX
    self.rightY = rightY
    self.leftTrigger = leftTrigger
    self.rightTrigger = rightTrigger
    self.hat = hat
    self.buttons = buttons
  }

  public init?(bytes originalBytes: [UInt8], reportID: UInt32 = EnvisionConstants.gamepadReportID) {
    guard reportID == EnvisionConstants.gamepadReportID else { return nil }

    // IOHID callbacks normally omit the report ID, while saved captures and
    // some HID libraries include it. Accept both forms.
    let bytes: ArraySlice<UInt8>
    if originalBytes.count >= EnvisionConstants.gamepadReportLength + 1,
      originalBytes.first == UInt8(EnvisionConstants.gamepadReportID)
    {
      bytes = originalBytes.dropFirst()
    } else {
      bytes = originalBytes[...]
    }
    guard bytes.count >= EnvisionConstants.gamepadReportLength else { return nil }
    let b = Array(bytes.prefix(EnvisionConstants.gamepadReportLength))

    func signed16(_ offset: Int) -> Int16 {
      Int16(bitPattern: UInt16(b[offset]) | (UInt16(b[offset + 1]) << 8))
    }

    leftX = signed16(0)
    leftY = signed16(2)
    rightX = signed16(4)
    rightY = signed16(6)

    // The HID descriptor packs two 10-bit triggers, then a 4-bit hat and
    // nineteen buttons. Extract from the little-endian bit stream.
    let packed =
      UInt64(b[8])
      | (UInt64(b[9]) << 8)
      | (UInt64(b[10]) << 16)
      | (UInt64(b[11]) << 24)
      | (UInt64(b[12]) << 32)
      | (UInt64(b[13]) << 40)
    leftTrigger = UInt16(packed & 0x3FF)
    rightTrigger = UInt16((packed >> 10) & 0x3FF)
    hat = UInt8((packed >> 20) & 0x0F)
    buttons = UInt32((packed >> 24) & 0x7FFFF)
  }

  public func normalized(using profile: ControllerProfile = .default) -> NormalizedGamepadState {
    func axis(_ value: Int16, invert: Bool) -> Double {
      let divisor = value < 0 ? 32768.0 : 32767.0
      var result = Double(value) / divisor
      if abs(result) <= profile.stickDeadzone {
        result = 0
      } else {
        let sign = result < 0 ? -1.0 : 1.0
        result = sign * (abs(result) - profile.stickDeadzone) / (1 - profile.stickDeadzone)
      }
      return invert ? -result : result
    }
    func trigger(_ value: UInt16) -> Double {
      let raw = Double(value) / 1023.0
      guard raw > profile.triggerDeadzone else { return 0 }
      return (raw - profile.triggerDeadzone) / (1 - profile.triggerDeadzone)
    }
    return NormalizedGamepadState(
      leftX: axis(leftX, invert: false),
      leftY: axis(leftY, invert: profile.invertLeftY),
      rightX: axis(rightX, invert: false),
      rightY: axis(rightY, invert: profile.invertRightY),
      leftTrigger: trigger(leftTrigger),
      rightTrigger: trigger(rightTrigger),
      hat: hat,
      buttons: buttons
    )
  }

  public func applying(_ profile: ControllerProfile) -> EnvisionReport {
    let state = normalized(using: profile)
    func axis(_ value: Double) -> Int16 {
      if value <= -1 { return .min }
      return Int16((value * 32767).rounded())
    }
    return EnvisionReport(
      leftX: axis(state.leftX), leftY: axis(state.leftY),
      rightX: axis(state.rightX), rightY: axis(state.rightY),
      leftTrigger: UInt16((state.leftTrigger * 1023).rounded()),
      rightTrigger: UInt16((state.rightTrigger * 1023).rounded()),
      hat: hat, buttons: buttons
    )
  }

  public var pressedButtonNumbers: [Int] {
    (0..<19).compactMap { buttons & (1 << $0) == 0 ? nil : $0 + 1 }
  }

  public var description: String {
    String(
      format: "LX:%6d LY:%6d RX:%6d RY:%6d LT:%4d RT:%4d hat:%2d buttons:%@",
      leftX, leftY, rightX, rightY, leftTrigger, rightTrigger, hat,
      pressedButtonNumbers.map(String.init).joined(separator: ",")
    )
  }
}

public struct NormalizedGamepadState: Equatable, Sendable {
  public let leftX: Double
  public let leftY: Double
  public let rightX: Double
  public let rightY: Double
  public let leftTrigger: Double
  public let rightTrigger: Double
  public let hat: UInt8
  public let buttons: UInt32
}
