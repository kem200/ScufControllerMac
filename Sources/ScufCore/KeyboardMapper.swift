import ApplicationServices
import Foundation

public struct KeyboardProfile: Codable, Equatable, Sendable {
  public var buttonKeys: [Int: String]

  public init(buttonKeys: [Int: String]) {
    self.buttonKeys = buttonKeys
  }
}

public enum KeyboardMapperError: Error, CustomStringConvertible {
  case invalidButton(Int)
  case unknownKey(String)
  case eventCreationFailed

  public var description: String {
    switch self {
    case .invalidButton(let button):
      "Button \(button) is outside the supported 1...19 range."
    case .unknownKey(let key):
      "Unknown key name: \(key)"
    case .eventCreationFailed:
      "macOS could not create a keyboard event."
    }
  }
}

public final class KeyboardMapper: @unchecked Sendable {
  private let mappings: [Int: CGKeyCode]
  private var previousButtons: UInt32 = 0

  public init(profile: KeyboardProfile) throws {
    var validated: [Int: CGKeyCode] = [:]
    for (button, name) in profile.buttonKeys {
      guard (1...19).contains(button) else { throw KeyboardMapperError.invalidButton(button) }
      guard let code = Self.keyCodes[name.lowercased()] else {
        throw KeyboardMapperError.unknownKey(name)
      }
      validated[button] = code
    }
    mappings = validated
  }

  deinit {
    releaseAll()
  }

  public static var isAccessibilityAuthorized: Bool {
    AXIsProcessTrusted()
  }

  public static func requestAccessibilityAuthorization() {
    let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
    _ = AXIsProcessTrustedWithOptions(options)
  }

  public static var supportedKeyNames: [String] {
    keyCodes.keys.sorted()
  }

  public func process(_ report: EnvisionReport) throws {
    for (button, keyCode) in mappings {
      let mask = UInt32(1 << (button - 1))
      let wasPressed = previousButtons & mask != 0
      let isPressed = report.buttons & mask != 0
      if wasPressed != isPressed {
        try post(keyCode: keyCode, keyDown: isPressed)
      }
    }
    previousButtons = report.buttons
  }

  public func releaseAll() {
    for (button, keyCode) in mappings {
      let mask = UInt32(1 << (button - 1))
      if previousButtons & mask != 0 {
        try? post(keyCode: keyCode, keyDown: false)
      }
    }
    previousButtons = 0
  }

  private func post(keyCode: CGKeyCode, keyDown: Bool) throws {
    guard let event = CGEvent(keyboardEventSource: nil, virtualKey: keyCode, keyDown: keyDown)
    else {
      throw KeyboardMapperError.eventCreationFailed
    }
    event.post(tap: .cghidEventTap)
  }

  private static let keyCodes: [String: CGKeyCode] = [
    "a": 0, "s": 1, "d": 2, "f": 3, "h": 4, "g": 5, "z": 6, "x": 7,
    "c": 8, "v": 9, "b": 11, "q": 12, "w": 13, "e": 14, "r": 15,
    "y": 16, "t": 17, "1": 18, "2": 19, "3": 20, "4": 21, "6": 22,
    "5": 23, "9": 25, "7": 26, "8": 28, "0": 29, "o": 31, "u": 32,
    "i": 34, "p": 35, "return": 36, "l": 37, "j": 38, "k": 40,
    "n": 45, "m": 46, "tab": 48, "space": 49, "delete": 51, "escape": 53,
    "command": 55, "shift": 56, "option": 58, "control": 59,
    "left": 123, "right": 124, "down": 125, "up": 126,
  ]
}
