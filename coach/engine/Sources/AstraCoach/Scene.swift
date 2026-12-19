import Foundation

/// Active, jointly supported continuous range. Locked controls still carry their metered value.
public struct Dial: Codable, Sendable {
  public var value, min, max: Double
  public var locked: Bool

  public init(value: Double, min: Double, max: Double, locked: Bool) {
    self.value = value
    self.min = min
    self.max = max
    self.locked = locked
  }

  func valid(positive: Bool = true) -> Bool {
    min.isFinite && max.isFinite && (!positive || min > 0) && min <= value && value <= max
  }
}

public struct Exposure: Codable, Sendable {
  public var seconds, iso, ev: Dial
  public var fNumber, effectFNumber: Dial?

  public init(seconds: Dial, iso: Dial, ev: Dial, fNumber: Dial? = nil, effectFNumber: Dial? = nil)
  {
    self.seconds = seconds
    self.iso = iso
    self.ev = ev
    self.fNumber = fNumber
    self.effectFNumber = effectFNumber
  }

  var valid: Bool {
    seconds.valid() && iso.valid() && ev.valid(positive: false)
      && (fNumber?.valid() ?? true) && (effectFNumber?.valid() ?? true)
  }
}

public enum LightGoal: String, Codable, Sendable { case detail, subject, silhouette, highKey }
public enum MotionGoal: String, Codable, Sendable { case freeze, trail }
public enum DepthGoal: String, Codable, Sendable { case separate, deep }
public enum FrameGoal: String, Codable, Sendable { case thirds, center, symmetry, free }
public enum HorizonGoal: String, Codable, Sendable { case level, tilted }

public struct Intent: Codable, Sendable {
  public var light: LightGoal?
  public var motion: MotionGoal?
  public var depth: DepthGoal?
  public var frame: FrameGoal?
  public var horizon: HorizonGoal?

  public init() {}
}

public struct Scene: Codable, Sendable {
  public var enabled: Bool
  /// Lower bound over all supplied observations, not a photographic quality score.
  public var confidence: Double
  public var stableFrames: Int
  public var intent: Intent
  public var exposure: Exposure?
  public var clippedFraction, subjectLuma: Double?
  public var specularOnly: Bool?
  public var subjectSpeed, shakeSpeed: Double?
  public var supported: Bool?
  public var distractingBackground: Bool?
  public var maskConfidence: Double?
  public var horizonDegrees, tapX, tapY: Double?

  public init(enabled: Bool, confidence: Double, stableFrames: Int, intent: Intent) {
    self.enabled = enabled
    self.confidence = confidence
    self.stableFrames = stableFrames
    self.intent = intent
  }

  var valid: Bool {
    let ratios = [confidence, clippedFraction, subjectLuma, maskConfidence, tapX, tapY]
    let speeds = [subjectSpeed, shakeSpeed]
    return ratios.compactMap { $0 }.allSatisfy { (0...1).contains($0) }
      && speeds.compactMap { $0 }.allSatisfy { $0.isFinite && $0 >= 0 }
      && abs(horizonDegrees ?? 0) <= 90 && (tapX == nil) == (tapY == nil)
      && stableFrames >= 0 && (exposure?.valid ?? true)
  }
}

public enum Action: String, Codable, Sendable, CaseIterable {
  case protectHighlights = "protect_highlights"
  case liftSubject = "lift_subject"
  case freezeMotion = "freeze_motion"
  case showMotion = "show_motion"
  case steadyCamera = "steady_camera"
  case openAperture = "open_aperture"
  case blurBackground = "blur_background"
  case levelHorizon = "level_horizon"
  case frameThirds = "frame_thirds"
  case abstain
}

public struct Target: Encodable, Sendable {
  public enum Control: String, Encodable, Sendable {
    case ev, seconds, fNumber, effectFNumber, point
  }
  public let control: Control
  public var value, x, y: Double?
}

public struct Decision: Encodable, Sendable {
  public let action: Action
  public let message, shortMessage, reason: String
  enum CodingKeys: String, CodingKey {
    case action, message, reason, confidence, target, sources, estimatedAutoISO
  }

  init(action: Action, reason: String, confidence: Double, target: Target?, sources: [String]) {
    self.action = action
    self.reason = reason
    self.confidence = confidence
    self.target = target
    self.sources = sources
    let messages = action.messages(target)
    self.message = messages.full
    self.shortMessage = messages.short
  }

  public let confidence: Double
  public let target: Target?
  public let sources: [String]
  /// A prediction for the proposed shutter, never an additional setting.
  public internal(set) var estimatedAutoISO: Double?

  static func skip(_ reason: String, _ confidence: Double = 0) -> Decision {
    Decision(action: .abstain, reason: reason, confidence: confidence, target: nil, sources: [])
  }
}
