import Foundation
import IOKit.hid

public struct HIDDeviceInfo: Sendable, CustomStringConvertible {
  public let product: String
  public let manufacturer: String
  public let vendorID: Int
  public let productID: Int
  public let primaryUsagePage: Int
  public let primaryUsage: Int
  public let maxInputReportSize: Int
  public let registryID: UInt64

  public var description: String {
    String(
      format: "%@ — VID:%04X PID:%04X usage:%04X/%04X input:%d registry:0x%llX",
      product, vendorID, productID, primaryUsagePage, primaryUsage,
      maxInputReportSize, registryID
    )
  }
}

public final class HIDDeviceMonitor: @unchecked Sendable {
  public typealias ReportHandler = (_ reportID: UInt32, _ bytes: [UInt8], _ timestamp: UInt64) ->
    Void

  private let manager: IOHIDManager
  private var inputBuffers: [IOHIDDevice: UnsafeMutablePointer<UInt8>] = [:]
  private let reportHandler: ReportHandler?

  public init(
    productID: Int? = EnvisionConstants.wiredProductID,
    reportHandler: ReportHandler? = nil
  ) {
    self.reportHandler = reportHandler
    manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
    var matching: [String: Any] = [
      kIOHIDVendorIDKey as String: EnvisionConstants.vendorID
    ]
    if let productID {
      matching[kIOHIDProductIDKey as String] = productID
    }
    IOHIDManagerSetDeviceMatching(manager, matching as CFDictionary)
  }

  deinit {
    stop()
  }

  public func start() throws {
    let context = Unmanaged.passUnretained(self).toOpaque()
    IOHIDManagerRegisterDeviceMatchingCallback(manager, Self.deviceMatched, context)
    IOHIDManagerRegisterDeviceRemovalCallback(manager, Self.deviceRemoved, context)
    IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
    let result = IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone))
    guard result == kIOReturnSuccess else {
      throw HIDMonitorError.openFailed(result)
    }
  }

  public func stop() {
    IOHIDManagerUnscheduleFromRunLoop(
      manager, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
    IOHIDManagerClose(manager, IOOptionBits(kIOHIDOptionsTypeNone))
    for pointer in inputBuffers.values { pointer.deallocate() }
    inputBuffers.removeAll()
  }

  public func currentlyMatchedDevices() -> [HIDDeviceInfo] {
    guard let devices = IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice> else { return [] }
    return devices.map(Self.info(for:)).sorted { $0.primaryUsagePage < $1.primaryUsagePage }
  }

  public func featureReport(device: IOHIDDevice, reportID: CFIndex, length: Int = 64) throws
    -> [UInt8]
  {
    var bytes = [UInt8](repeating: 0, count: length)
    var actualLength = length
    let result = IOHIDDeviceGetReport(
      device, kIOHIDReportTypeFeature, reportID, &bytes, &actualLength)
    guard result == kIOReturnSuccess else { throw HIDMonitorError.reportFailed(result) }
    return Array(bytes.prefix(actualLength))
  }

  public func matchedDeviceReferences() -> [IOHIDDevice] {
    Array((IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice>) ?? [])
  }

  private func attach(_ device: IOHIDDevice) {
    let maxSize = max(Self.intProperty(device, kIOHIDMaxInputReportSizeKey as CFString), 64)
    let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: maxSize)
    buffer.initialize(repeating: 0, count: maxSize)
    inputBuffers[device] = buffer
    IOHIDDeviceRegisterInputReportCallback(
      device, buffer, maxSize, Self.inputReport,
      Unmanaged.passUnretained(self).toOpaque()
    )
  }

  private func detach(_ device: IOHIDDevice) {
    inputBuffers.removeValue(forKey: device)?.deallocate()
  }

  private static let deviceMatched: IOHIDDeviceCallback = { context, _, _, device in
    guard let context else { return }
    Unmanaged<HIDDeviceMonitor>.fromOpaque(context).takeUnretainedValue().attach(device)
  }

  private static let deviceRemoved: IOHIDDeviceCallback = { context, _, _, device in
    guard let context else { return }
    Unmanaged<HIDDeviceMonitor>.fromOpaque(context).takeUnretainedValue().detach(device)
  }

  private static let inputReport: IOHIDReportCallback = {
    context, result, _, _, reportID, report, reportLength in
    guard result == kIOReturnSuccess, let context else { return }
    let monitor = Unmanaged<HIDDeviceMonitor>.fromOpaque(context).takeUnretainedValue()
    monitor.reportHandler?(
      UInt32(reportID), Array(UnsafeBufferPointer(start: report, count: reportLength)),
      mach_continuous_time())
  }

  private static func stringProperty(_ device: IOHIDDevice, _ key: CFString) -> String {
    IOHIDDeviceGetProperty(device, key) as? String ?? "Unknown"
  }

  private static func intProperty(_ device: IOHIDDevice, _ key: CFString) -> Int {
    (IOHIDDeviceGetProperty(device, key) as? NSNumber)?.intValue ?? 0
  }

  private static func info(for device: IOHIDDevice) -> HIDDeviceInfo {
    var registryID: UInt64 = 0
    if let service = IOHIDDeviceGetService(device) as io_service_t? {
      IORegistryEntryGetRegistryEntryID(service, &registryID)
    }
    return HIDDeviceInfo(
      product: stringProperty(device, kIOHIDProductKey as CFString),
      manufacturer: stringProperty(device, kIOHIDManufacturerKey as CFString),
      vendorID: intProperty(device, kIOHIDVendorIDKey as CFString),
      productID: intProperty(device, kIOHIDProductIDKey as CFString),
      primaryUsagePage: intProperty(device, kIOHIDPrimaryUsagePageKey as CFString),
      primaryUsage: intProperty(device, kIOHIDPrimaryUsageKey as CFString),
      maxInputReportSize: intProperty(device, kIOHIDMaxInputReportSizeKey as CFString),
      registryID: registryID
    )
  }
}

public enum HIDMonitorError: Error, CustomStringConvertible {
  case openFailed(IOReturn)
  case reportFailed(IOReturn)

  public var description: String {
    switch self {
    case .openFailed(let code):
      "Unable to open HID manager (IOReturn 0x\(String(UInt32(bitPattern: code), radix: 16)))"
    case .reportFailed(let code):
      "HID report request failed (IOReturn 0x\(String(UInt32(bitPattern: code), radix: 16)))"
    }
  }
}
