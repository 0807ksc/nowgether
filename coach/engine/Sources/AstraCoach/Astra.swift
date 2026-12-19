import Foundation

public enum Astra {
  /// Stateless. Never applies a setting and never waits on the camera.
  public static func decide(_ scene: Scene) -> Decision {
    guard scene.enabled else { return .skip("disabled") }
    guard scene.valid else { return .skip("invalid_measurement") }
    guard scene.confidence >= 0.8, scene.stableFrames >= 3 else {
      return .skip("uncertain", scene.confidence)
    }
    let rules = Rules(scene: scene)
    if let exposure = scene.exposure {
      if let result = rules.light(exposure) ?? rules.motion(exposure) ?? rules.depth(exposure) {
        return result
      }
    }
    return rules.composition() ?? .skip("no_change", scene.confidence)
  }
}

private struct Rules {
  let scene: Scene
  var intent: Intent { scene.intent }
  let stop = 1.0 / 3
  let third = 1.0 / 3
  let motionSources = ["KO03", "JA04"]

  func suggest(
    _ action: Action, _ reason: String,
    _ sources: [String], _ target: Target? = nil
  ) -> Decision {
    Decision(
      action: action, reason: reason,
      confidence: scene.confidence, target: target, sources: sources)
  }

  /// Exposure bias is a metering goal. At least one physical auto control must have room.
  func light(_ e: Exposure) -> Decision? {
    guard let clipped = scene.clippedFraction, let goal = intent.light, goal != .highKey else {
      return nil
    }
    let protect =
      clipped >= 0.02 && scene.specularOnly == false
      && (goal == .detail || goal == .silhouette)
    let lift =
      goal == .subject && (scene.subjectLuma ?? 1) < 0.28
      && (clipped < 0.005 || scene.specularOnly == true)
    guard protect || lift else { return nil }
    let bias = e.ev
    guard !bias.locked else { return .skip("bias_locked", scene.confidence) }
    let change = lift ? stop : -stop
    let value = bias.value + change
    guard value >= bias.min && value <= bias.max, value != bias.value else {
      return .skip("bias_limit", scene.confidence)
    }
    // Avoid promising a brighter frame via a slower shutter when freezing motion.
    let timeRoom =
      (lift && intent.motion == .freeze) || (!lift && intent.motion == .trail)
      ? 0 : e.seconds.room(increase: lift)
    let apertureRoom = intent.depth == nil ? e.apertureRoom(brighten: lift) : 0
    guard e.iso.room(increase: lift) + timeRoom + apertureRoom >= stop else {
      return .skip("no_auto_headroom", scene.confidence)
    }
    let target = Target(control: .ev, value: value)
    if lift {
      return suggest(.liftSubject, "dark_subject", ["JA01", "EN02"], target)
    }
    return suggest(.protectHighlights, "clipped_detail", ["FR24", "JA01"], target)
  }

  func motion(_ e: Exposure) -> Decision? {
    let duration = e.seconds.value
    let shake = scene.shakeSpeed ?? 0
    let speed = scene.subjectSpeed ?? 0
    let blur = speed * duration
    let freeze = intent.motion == .freeze && blur > 2
    let trail = intent.motion == .trail && speed > 0 && blur < 5
    if !freeze, scene.supported == false, shake * duration > 2 {
      return steady()
    }
    guard freeze || trail else { return nil }
    guard !e.seconds.locked else { return .skip("shutter_locked", scene.confidence) }
    // Max 1.5 px for freeze, aim for 8 px for trail, in the caller's normalized preview.
    let desired = freeze ? 1.5 / max(speed, shake) : 8 / speed
    let bounded = freeze ? max(e.seconds.min, desired) : min(e.seconds.max, desired)
    let value = familiarTime(bounded, freeze: freeze, speed: speed, shake: shake)
    guard freeze ? value * speed <= 2 && value * shake <= 2 : value * speed >= 5 else {
      return .skip("shutter_limit", scene.confidence)
    }
    if trail && shake * value > 2 {
      return scene.supported == false ? steady() : .skip("uncertain", scene.confidence)
    }
    if trail && scene.supported != true && scene.shakeSpeed == nil {
      return .skip("uncertain", scene.confidence)
    }
    let needed = abs(log2(duration) - log2(value))
    let apertureRoom = intent.depth == nil ? e.apertureRoom(brighten: freeze) : 0
    guard needed <= e.iso.room(increase: freeze) + apertureRoom + 1e-9 else {
      return .skip("no_auto_headroom", scene.confidence)
    }
    let target = Target(control: .seconds, value: value)
    var result =
      freeze
      ? suggest(.freezeMotion, "subject_blur", motionSources, target)
      : suggest(.showMotion, "short_trail", ["JA21", "JA22"], target)
    let iso = e.iso.value * (duration / value)
    if !e.iso.locked && (e.iso.min...e.iso.max).contains(iso) {
      result.estimatedAutoISO = iso
    }
    return result
  }

  // Prefer a readable time only if it needs no extra compensation and the goal still holds.
  func familiarTime(_ time: Double, freeze: Bool, speed: Double, shake: Double) -> Double {
    let denominators: [Double] = [
      8000, 6400, 5000, 4000, 3200, 2500, 2000, 1600, 1250, 1000,
      800, 640, 500, 400, 320, 250, 200, 160, 125, 100, 80, 60, 50, 40, 30, 25, 20, 15, 13, 10, 8,
      6, 5, 4, 3, 2, 1,
    ]
    if freeze {
      return denominators.lazy.map { 1 / $0 }.first { $0 >= time && $0 * max(speed, shake) <= 2 }
        ?? time
    }
    return denominators.reversed().lazy.map { 1 / $0 }.first { $0 <= time && $0 * speed >= 5 }
      ?? time
  }

  func steady() -> Decision {
    suggest(.steadyCamera, "shake_risk", ["ES11"])
  }

  func depth(_ e: Exposure) -> Decision? {
    guard intent.depth == .separate, scene.distractingBackground == true else { return nil }
    if let dial = e.fNumber, dial.min < dial.max {
      guard let value = wider(dial) else { return .skip("aperture_unavailable", scene.confidence) }
      let needed = 2 * (log2(dial.value) - log2(value))
      let timeRoom = intent.motion == .trail ? 0 : e.seconds.room(increase: false)
      guard needed <= e.iso.room(increase: false) + timeRoom + 1e-9 else {
        return .skip("no_auto_headroom", scene.confidence)
      }
      return suggest(
        .openAperture, "distracting_background", ["KO03", "JA02"],
        Target(control: .fNumber, value: value))
    }
    guard let dial = e.effectFNumber, let value = wider(dial),
      (scene.maskConfidence ?? 0) >= 0.9
    else {
      return .skip("depth_unavailable", scene.confidence)
    }
    return suggest(
      .blurBackground, "reliable_mask", [], Target(control: .effectFNumber, value: value))
  }

  func wider(_ dial: Dial) -> Double? {
    guard !dial.locked, dial.value / dial.min >= exp2(stop / 2) else { return nil }
    let candidate = max(dial.min, (dial.value / sqrt(2) * 10).rounded() / 10)
    return candidate < dial.value ? candidate : nil
  }

  func composition() -> Decision? {
    if intent.horizon == .level, let degrees = scene.horizonDegrees, abs(degrees) >= 2 {
      return suggest(.levelHorizon, "tilted_horizon", ["KO04"])
    }
    guard intent.frame == .thirds, let x = scene.tapX, let y = scene.tapY else { return nil }
    let tx = x <= 0.5 ? third : 2 * third
    let ty = y <= 0.5 ? third : 2 * third
    guard hypot(tx - x, ty - y) >= 0.08 else { return nil }
    return suggest(
      .frameThirds, "off_intersection", ["KO04", "KO05"], Target(control: .point, x: tx, y: ty))
  }
}

extension Dial {
  fileprivate func room(increase: Bool) -> Double {
    if locked { return 0 }
    return increase ? log2(max) - log2(value) : log2(value) - log2(min)
  }
}

extension Exposure {
  fileprivate func apertureRoom(brighten: Bool) -> Double {
    2 * (fNumber?.room(increase: !brighten) ?? 0)
  }
}
