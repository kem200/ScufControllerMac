import Testing

@testable import ScufCore

@Test func decodesPackedReport() throws {
  let leftX: Int16 = -32768
  let leftY: Int16 = 32767
  let rightX: Int16 = -1234
  let rightY: Int16 = 5678
  let lt: UInt64 = 1023
  let rt: UInt64 = 512
  let hat: UInt64 = 3
  let buttons: UInt64 = 0b1_0000_0000_0000_0101
  let packed = lt | (rt << 10) | (hat << 20) | (buttons << 24)
  var bytes: [UInt8] = []
  for axis in [leftX, leftY, rightX, rightY] {
    let raw = UInt16(bitPattern: axis)
    bytes += [UInt8(raw & 0xff), UInt8(raw >> 8)]
  }
  for shift in stride(from: 0, through: 32, by: 8) {
    bytes.append(UInt8((packed >> UInt64(shift)) & 0xff))
  }
  bytes += [UInt8((packed >> 40) & 0xff), 0]
  let report = try #require(EnvisionReport(bytes: bytes))
  #expect(report.leftX == leftX)
  #expect(report.leftY == leftY)
  #expect(report.rightX == rightX)
  #expect(report.rightY == rightY)
  #expect(report.leftTrigger == 1023)
  #expect(report.rightTrigger == 512)
  #expect(report.hat == 3)
  #expect(report.buttons == UInt32(buttons))
}

@Test func acceptsLeadingReportID() throws {
  let report = try #require(EnvisionReport(bytes: [6] + [UInt8](repeating: 0, count: 15)))
  #expect(report.leftX == 0)
  #expect(report.buttons == 0)
}

@Test func appliesDeadzoneAndInversion() throws {
  var bytes = [UInt8](repeating: 0, count: 15)
  bytes[2] = 0xff
  bytes[3] = 0x7f
  let state = try #require(EnvisionReport(bytes: bytes)).normalized(
    using: ControllerProfile(stickDeadzone: 0.1, invertLeftY: true)
  )
  #expect(state.leftX == 0)
  #expect(state.leftY == -1)
}
