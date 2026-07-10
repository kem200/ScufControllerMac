import Foundation

public enum EnvisionConstants {
  public static let vendorID = 0x2E95
  public static let wiredProductID = 0x434D
  public static let gamepadReportID: UInt32 = 0x06
  // 120 payload bits: axes 64 + triggers 20 + hat 4 + buttons 19 + vendor 13.
  public static let gamepadReportLength = 15

  public static let sdl2GUID = "03000000952e00004d43000000010000"
  public static let sdlMapping =
    "\(sdl2GUID),SCUF Envision Pro,a:b1,b:b2,x:b3,y:b0,back:b6,guide:b10,start:b7,leftstick:b8,rightstick:b9,leftshoulder:b4,rightshoulder:b5,dpup:h0.1,dpright:h0.2,dpdown:h0.4,dpleft:h0.8,leftx:a0,lefty:a1,rightx:a2,righty:a3,lefttrigger:a4,righttrigger:a5,platform:Mac OS X,"
}

public struct ControllerProfile: Codable, Sendable, Equatable {
  public var stickDeadzone: Double
  public var triggerDeadzone: Double
  public var invertLeftY: Bool
  public var invertRightY: Bool

  public init(
    stickDeadzone: Double = 0.06,
    triggerDeadzone: Double = 0.02,
    invertLeftY: Bool = false,
    invertRightY: Bool = false
  ) {
    self.stickDeadzone = min(max(stickDeadzone, 0), 0.95)
    self.triggerDeadzone = min(max(triggerDeadzone, 0), 0.95)
    self.invertLeftY = invertLeftY
    self.invertRightY = invertRightY
  }

  public static let `default` = ControllerProfile()
}
