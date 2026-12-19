import AstraCoach
import Foundation
import XCTest

final class RuleTests: XCTestCase {
  private func base() -> Scene {
    var scene = Scene(enabled: true, confidence: 0.9, stableFrames: 3, intent: Intent())
    scene.exposure = Exposure(
      seconds: Dial(value: 0.01, min: 0.000125, max: 0.25, locked: false),
      iso: Dial(value: 800, min: 50, max: 6400, locked: false),
      ev: Dial(value: 0, min: -2, max: 2, locked: false)
    )
    return scene
  }

  private typealias Variation = (String, Action, (inout Scene) -> Void)

  private func verify(
    _ input: Scene, _ cases: [Variation], file: StaticString = #filePath, line: UInt = #line
  ) throws {
    for (name, expected, mutate) in cases {
      var scene = input
      mutate(&scene)
      let data = try JSONEncoder().encode(scene)
      let decision = Astra.decide(try JSONDecoder().decode(Scene.self, from: data))
      XCTAssertEqual(decision.action, expected, name, file: file, line: line)
      XCTAssertEqual(decision.message.isEmpty, expected == .abstain, name, file: file, line: line)
      XCTAssertEqual(
        decision.shortMessage.isEmpty, expected == .abstain, name, file: file, line: line)
      if expected == .abstain { XCTAssertNil(decision.target, name) }
      XCTAssertNoThrow(try JSONEncoder().encode(decision), name)
    }
  }

  func testClipping() throws {
    var scene = base()
    scene.clippedFraction = 0.02
    scene.specularOnly = false
    scene.intent.light = .detail
    try verify(
      scene,
      [
        ("threshold", .protectHighlights, { _ in }),
        ("unconfirmed detail", .abstain, { $0.specularOnly = nil }),
        ("reflection", .abstain, { $0.specularOnly = true }),
        ("intentional white", .abstain, { $0.intent.light = .highKey }),
        ("insufficient", .abstain, { $0.clippedFraction = 0.0199 }),
        ("ev locked", .abstain, { $0.exposure?.ev.locked = true }),
        ("ev limit", .abstain, { $0.exposure?.ev.value = -1.9 }),
        (
          "no physical controls", .abstain,
          {
            $0.exposure?.seconds.locked = true
            $0.exposure?.iso.locked = true
            $0.exposure?.effectFNumber = Dial(value: 2, min: 1.4, max: 16, locked: false)
          }
        ),
        (
          "optical is real", .protectHighlights,
          {
            $0.exposure?.seconds.locked = true
            $0.exposure?.iso.locked = true
            $0.exposure?.fNumber = Dial(value: 2, min: 1.4, max: 16, locked: false)
          }
        ),
        (
          "manual optical", .abstain,
          {
            $0.exposure?.seconds.locked = true
            $0.exposure?.iso.locked = true
            $0.exposure?.fNumber = Dial(value: 2, min: 1.4, max: 16, locked: true)
          }
        ),
        (
          "clipping before composition", .protectHighlights,
          {
            $0.intent.horizon = .level
            $0.horizonDegrees = 4
          }
        ),
      ])
    XCTAssertEqual(Astra.decide(scene).target?.value, -1.0 / 3)
  }

  func testBacklight() throws {
    var scene = base()
    scene.subjectLuma = 0.23
    scene.clippedFraction = 0
    scene.intent.light = .subject
    try verify(
      scene,
      [
        ("dark subject", .liftSubject, { _ in }),
        ("silhouette", .abstain, { $0.intent.light = .silhouette }),
        ("no objective", .abstain, { $0.intent.light = nil }),
        ("risk to highlights", .abstain, { $0.clippedFraction = 0.02 }),
        ("unknown clipping", .abstain, { $0.clippedFraction = nil }),
        ("enough light", .abstain, { $0.subjectLuma = 0.28 }),
        (
          "no gain for freeze", .abstain,
          {
            $0.intent.motion = .freeze
            $0.exposure?.iso.value = 6400
          }
        ),
      ])
    XCTAssertEqual(Astra.decide(scene).target?.value, 1.0 / 3)
  }

  func testMotion() throws {
    var scene = base()
    scene.subjectSpeed = 300
    scene.shakeSpeed = 5
    scene.intent.motion = .freeze
    try verify(
      scene,
      [
        ("freeze", .freezeMotion, { _ in }),
        ("trail", .showMotion, { $0.intent.motion = .trail }),
        ("no motion goal", .abstain, { $0.intent.motion = nil }),
        ("already sharp", .abstain, { $0.subjectSpeed = 200 }),
        (
          "no movement", .abstain,
          {
            $0.intent.motion = .trail
            $0.subjectSpeed = 0
          }
        ),
        ("manual shutter", .abstain, { $0.exposure?.seconds.locked = true }),
        ("locked ISO", .abstain, { $0.exposure?.iso.locked = true }),
        ("no ISO gain", .abstain, { $0.exposure?.iso.value = 6400 }),
        ("shutter limit", .abstain, { $0.exposure?.seconds.min = 0.009 }),
        (
          "tripod first", .steadyCamera,
          {
            $0.intent.motion = .trail
            $0.shakeSpeed = 100
            $0.supported = false
          }
        ),
        (
          "no shake measure", .abstain,
          {
            $0.intent.motion = .trail
            $0.shakeSpeed = nil
          }
        ),
        (
          "contradictory support", .abstain,
          {
            $0.intent.motion = .trail
            $0.shakeSpeed = 100
            $0.supported = true
          }
        ),
        (
          "handheld", .steadyCamera,
          {
            $0.subjectSpeed = 0
            $0.supported = false
            $0.shakeSpeed = 300
          }
        ),
        (
          "already supported", .abstain,
          {
            $0.subjectSpeed = 0
            $0.supported = true
            $0.shakeSpeed = 300
          }
        ),
      ])
    XCTAssertEqual(Astra.decide(scene).target?.value, 0.005)
    XCTAssertEqual(Astra.decide(scene).shortMessage, "셔터를 1/200초로 맞춰 보세요.")
    XCTAssertEqual(Astra.decide(scene).estimatedAutoISO, 1600)
    scene.intent.motion = .trail
    XCTAssertEqual(Astra.decide(scene).target?.value, 1.0 / 40)
    XCTAssertEqual(Astra.decide(scene).estimatedAutoISO, 320)
    scene.exposure?.iso.locked = true
    scene.exposure?.fNumber = Dial(value: 2.8, min: 1.4, max: 16, locked: false)
    XCTAssertEqual(Astra.decide(scene).action, .showMotion)
    XCTAssertNil(Astra.decide(scene).estimatedAutoISO)
  }

  func testDepth() throws {
    var scene = base()
    let dial = Dial(value: 4, min: 1.8, max: 16, locked: false)
    scene.intent.depth = .separate
    scene.distractingBackground = true
    scene.maskConfidence = 0.9
    scene.exposure?.effectFNumber = dial
    try verify(
      scene,
      [
        ("effect", .blurBackground, { _ in }),
        ("poor mask", .abstain, { $0.maskConfidence = 0.89 }),
        ("effect locked", .abstain, { $0.exposure?.effectFNumber?.locked = true }),
        ("deep", .abstain, { $0.intent.depth = .deep }),
        ("physical first", .openAperture, { $0.exposure?.fNumber = dial }),
        (
          "fixed lens", .blurBackground,
          {
            $0.exposure?.fNumber = Dial(value: 2, min: 2, max: 2, locked: true)
          }
        ),
        (
          "manual lens", .abstain,
          {
            $0.exposure?.fNumber = dial
            $0.exposure?.fNumber?.locked = true
          }
        ),
        (
          "no compensation", .abstain,
          {
            $0.exposure?.fNumber = dial
            $0.exposure?.seconds.locked = true
            $0.exposure?.iso.locked = true
          }
        ),
      ])
    XCTAssertEqual(Astra.decide(scene).target?.control, .effectFNumber)
    scene.exposure?.fNumber = dial
    XCTAssertEqual(Astra.decide(scene).target?.control, .fNumber)
  }

  func testCompositionAndQuality() throws {
    var scene = base()
    scene.exposure = nil
    scene.intent.frame = .thirds
    scene.tapX = 0.54
    scene.tapY = 0.58
    try verify(
      scene,
      [
        ("coffee", .frameThirds, { _ in }),
        ("center", .abstain, { $0.intent.frame = .center }),
        ("symmetric", .abstain, { $0.intent.frame = .symmetry }),
        (
          "on intersection", .abstain,
          {
            $0.tapX = 0.33
            $0.tapY = 0.34
          }
        ),
        (
          "intentional tilt", .abstain,
          {
            $0.intent.frame = .free
            $0.intent.horizon = .tilted
            $0.horizonDegrees = -6
          }
        ),
        (
          "level first", .levelHorizon,
          {
            $0.intent.horizon = .level
            $0.horizonDegrees = -2
          }
        ),
        ("unsteady reading", .abstain, { $0.stableFrames = 2 }),
        ("uncertain", .abstain, { $0.confidence = 0.79 }),
        ("disabled", .abstain, { $0.enabled = false }),
        ("missing tap", .abstain, { $0.tapY = nil }),
        ("outside preview", .abstain, { $0.tapX = 1.1 }),
      ])
    XCTAssertEqual(Astra.decide(scene).shortMessage, "피사체를 오른쪽 아래 격자 교차점에 맞춰 보세요.")
    XCTAssertEqual(Astra.decide(scene).target?.x, 2.0 / 3)
    XCTAssertEqual(Astra.decide(scene).target?.y, 2.0 / 3)
  }

  func testBadMeasurements() {
    var scene = base()
    scene.exposure?.seconds.min = 0
    XCTAssertEqual(Astra.decide(scene).reason, "invalid_measurement")
    scene = base()
    scene.confidence = .nan
    XCTAssertEqual(Astra.decide(scene).reason, "invalid_measurement")
  }

  func testShutterSweep() throws {
    for duration in [0.000125, 0.001, 0.01, 0.05, 0.25] {
      for speed in [0.0, 5, 30, 300, 370, 3000, 40000] {
        for goal in [MotionGoal.freeze, .trail] {
          for locked in [false, true] {
            for iso in [50.0, 800, 6400] {
              var scene = base()
              scene.exposure?.seconds.value = duration
              scene.exposure?.seconds.locked = locked
              scene.exposure?.iso.value = iso
              scene.subjectSpeed = speed
              scene.shakeSpeed = 0
              scene.intent.motion = goal
              let result = Astra.decide(scene)
              if result.action == .abstain { continue }
              XCTAssertFalse(locked)
              XCTAssertEqual(result.target?.control, .seconds)
              let value = try XCTUnwrap(result.target?.value)
              XCTAssertTrue((0.000125...0.25).contains(value))
              let estimated = try XCTUnwrap(result.estimatedAutoISO)
              XCTAssertEqual(estimated * value, iso * duration, accuracy: 1e-8)
              if goal == .freeze {
                XCTAssertLessThan(value, duration)
                XCTAssertLessThanOrEqual(speed * value, 2)
              } else {
                XCTAssertGreaterThan(value, duration)
                XCTAssertGreaterThanOrEqual(speed * value, 5)
              }
            }
          }
        }
      }
    }
  }
}
