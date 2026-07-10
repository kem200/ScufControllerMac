import Testing

@testable import ScufCore

private func buttonReport(_ buttons: UInt32) -> EnvisionReport {
  EnvisionReport(
    leftX: 0, leftY: 0, rightX: 0, rightY: 0,
    leftTrigger: 0, rightTrigger: 0, hat: 8, buttons: buttons)
}

@Test func calibrationCapturesReleasedButtonsInOrder() throws {
  let controls = [
    SDLControl(mappingName: "a", prompt: "A"),
    SDLControl(mappingName: "b", prompt: "B"),
  ]
  let session = ButtonCalibrationSession(controls: controls)

  #expect(session.process(buttonReport(0)) == nil)
  #expect(session.process(buttonReport(1 << 4)) == .captured(control: controls[0], buttonNumber: 5))
  #expect(session.process(buttonReport(1 << 4)) == nil)
  #expect(session.process(buttonReport(0)) == nil)

  let final = session.process(buttonReport(1 << 1))
  #expect(final == .completed(SDLCalibration(buttonNumbers: ["a": 5, "b": 2])))
}

@Test func calibrationRejectsDuplicateButton() throws {
  let controls = [
    SDLControl(mappingName: "a", prompt: "A"),
    SDLControl(mappingName: "b", prompt: "B"),
  ]
  let session = ButtonCalibrationSession(controls: controls)
  _ = session.process(buttonReport(0))
  _ = session.process(buttonReport(1))
  _ = session.process(buttonReport(0))
  #expect(session.process(buttonReport(1)) == .duplicate(control: controls[1], buttonNumber: 1))
}

@Test func calibrationUndoAndResetRecoverFromWrongInput() throws {
  let controls = [
    SDLControl(mappingName: "a", prompt: "A"),
    SDLControl(mappingName: "b", prompt: "B"),
  ]
  let session = ButtonCalibrationSession(controls: controls)
  _ = session.process(buttonReport(0))
  _ = session.process(buttonReport(1 << 8))

  let removed = try #require(session.undoLast())
  #expect(removed.control == controls[0])
  #expect(removed.buttonNumber == 9)
  #expect(session.currentControl == controls[0])
  #expect(session.capturedButtonNumbers.isEmpty)

  _ = session.process(buttonReport(0))
  _ = session.process(buttonReport(1 << 2))
  session.reset()
  #expect(session.currentControl == controls[0])
  #expect(session.capturedButtonNumbers.isEmpty)
  #expect(!session.isComplete)
}

@Test func calibrationProducesSDLMapping() throws {
  let calibration = SDLCalibration(buttonNumbers: ["a": 4, "b": 2])
  let mapping = calibration.mappingString(guid: "guid", name: "Controller")
  #expect(mapping.hasPrefix("guid,Controller,a:b3,b:b1,"))
  #expect(mapping.contains("lefttrigger:a4"))
  #expect(mapping.hasSuffix("platform:Mac OS X,"))
}

@Test func keyboardProfileValidatesWithoutPostingEvents() throws {
  _ = try KeyboardMapper(profile: KeyboardProfile(buttonKeys: [12: "space", 13: "r"]))
}
