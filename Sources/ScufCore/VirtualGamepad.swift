import Foundation
import IOKit
import IOKit.hid

public final class VirtualGamepad: @unchecked Sendable {
  private var device: IOHIDUserDevice?

  // A standards-compliant, compact gamepad descriptor. The bridge uses a
  // separate virtual VID/PID so it never recursively opens its own output.
  public static let reportDescriptor: [UInt8] = [
    0x05, 0x01,  // Usage Page (Generic Desktop)
    0x09, 0x05,  // Usage (Game Pad)
    0xA1, 0x01,  // Collection (Application)
    0x85, 0x01,  //   Report ID (1)
    0x05, 0x09,  //   Usage Page (Button)
    0x19, 0x01,  //   Usage Minimum (1)
    0x29, 0x10,  //   Usage Maximum (16)
    0x15, 0x00, 0x25, 0x01,
    0x75, 0x01, 0x95, 0x10, 0x81, 0x02,
    0x05, 0x01,
    0x09, 0x39,  //   Hat switch
    0x15, 0x00, 0x25, 0x07,
    0x35, 0x00, 0x46, 0x3B, 0x01,
    0x65, 0x14, 0x75, 0x04, 0x95, 0x01, 0x81, 0x42,
    0x65, 0x00, 0x75, 0x04, 0x95, 0x01, 0x81, 0x03,
    0x09, 0x30, 0x09, 0x31, 0x09, 0x33, 0x09, 0x34,  // X Y Rx Ry
    0x16, 0x00, 0x80, 0x26, 0xFF, 0x7F,
    0x75, 0x10, 0x95, 0x04, 0x81, 0x02,
    0x09, 0x32, 0x09, 0x35,  // Z Rz (triggers)
    0x15, 0x00, 0x26, 0xFF, 0x03,
    0x75, 0x10, 0x95, 0x02, 0x81, 0x02,
    0xC0,
  ]

  public init() throws {
    let properties: [String: Any] = [
      kIOHIDReportDescriptorKey as String: Data(Self.reportDescriptor),
      kIOHIDVendorIDKey as String: 0x1209,
      kIOHIDProductIDKey as String: 0xE001,
      kIOHIDManufacturerKey as String: "ScufControllerMac",
      kIOHIDProductKey as String: "SCUF Envision Pro (Mac Bridge)",
      kIOHIDTransportKey as String: "Virtual",
    ]
    guard
      let created = IOHIDUserDeviceCreateWithProperties(
        kCFAllocatorDefault, properties as CFDictionary,
        IOOptionBits(0)
      )
    else {
      throw VirtualGamepadError.creationDenied
    }
    device = created
  }

  public func send(_ report: EnvisionReport) throws {
    guard let device else { throw VirtualGamepadError.notRunning }
    let hat = report.hat <= 7 ? report.hat : 8
    let virtualButtons = UInt16(truncatingIfNeeded: report.buttons)
    var bytes: [UInt8] = [
      0x01,
      UInt8(virtualButtons & 0xFF), UInt8(virtualButtons >> 8),
      hat,
    ]
    for axis in [report.leftX, report.leftY, report.rightX, report.rightY] {
      let raw = UInt16(bitPattern: axis)
      bytes.append(UInt8(raw & 0xFF))
      bytes.append(UInt8(raw >> 8))
    }
    for trigger in [report.leftTrigger, report.rightTrigger] {
      bytes.append(UInt8(trigger & 0xFF))
      bytes.append(UInt8(trigger >> 8))
    }
    let result = bytes.withUnsafeBytes {
      IOHIDUserDeviceHandleReportWithTimeStamp(
        device, mach_continuous_time(),
        $0.bindMemory(to: UInt8.self).baseAddress!, bytes.count
      )
    }
    guard result == kIOReturnSuccess else { throw VirtualGamepadError.sendFailed(result) }
  }
}

public enum VirtualGamepadError: Error, CustomStringConvertible {
  case creationDenied
  case notRunning
  case sendFailed(IOReturn)

  public var description: String {
    switch self {
    case .creationDenied:
      "macOS denied virtual HID creation. Sign an app bundle with the com.apple.developer.hid.virtual.device entitlement."
    case .notRunning:
      "The virtual gamepad is not running."
    case .sendFailed(let code):
      "Virtual report failed (IOReturn 0x\(String(UInt32(bitPattern: code), radix: 16)))."
    }
  }
}
