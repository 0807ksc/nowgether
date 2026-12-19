import Foundation

// Only the engine supplies the target. No externally generated text is interpolated.
extension Action {
  func messages(_ target: Target?) -> (short: String, full: String) {
    let label = target?.displayLabel ?? ""
    switch self {
    case .protectHighlights:
      return ("밝기를 \(label) EV로 낮춰 보세요.", "밝은 곳의 결이 보이도록 밝기를 \(label) EV로 낮춰 보세요.")
    case .liftSubject:
      return ("밝기를 \(label) EV로 올려 보세요.", "피사체가 더 잘 보이도록 밝기를 \(label) EV로 올려 보세요.")
    case .freezeMotion:
      return ("셔터를 \(label)초로 맞춰 보세요.", "움직임을 또렷하게 담으려면 셔터를 \(label)초로 맞춰 보세요.")
    case .showMotion:
      return ("잔상이 남도록 셔터를 \(label)초로 맞춰 보세요.", "움직임의 궤적이 남도록 셔터를 \(label)초로 맞춰 보세요.")
    case .steadyCamera:
      return ("휴대폰을 단단한 곳에 받쳐 보세요.", "흔들림을 줄이려면 휴대폰을 단단한 곳에 받쳐 보세요.")
    case .openAperture:
      return ("조리개를 ƒ\(label)까지 열어 보세요.", "배경을 흐리게 하려면 조리개를 ƒ\(label)까지 열어 보세요.")
    case .blurBackground:
      return ("심도 효과를 ƒ\(label)로 맞춰 보세요.", "배경이 흐려지도록 심도 효과를 ƒ\(label)로 맞춰 보세요.")
    case .levelHorizon:
      return ("수평선을 격자에 맞춰 보세요.", "수평선이 격자와 나란해지도록 휴대폰을 기울여 보세요.")
    case .frameThirds:
      return ("피사체를 \(label) 격자 교차점에 맞춰 보세요.", "선택한 피사체를 \(label) 격자 교차점에 맞춰 보세요.")
    case .abstain:
      return ("", "")
    }
  }
}

extension Target {
  fileprivate var displayLabel: String {
    if control == .point, let x, let y {
      return (x < 0.5 ? "왼쪽" : "오른쪽") + (y < 0.5 ? " 위" : " 아래")
    }
    guard let value else { return "" }
    if control == .ev { return value.formattedEV }
    if control == .seconds {
      let reciprocal = 1 / value
      if reciprocal >= 2 && reciprocal.isFinite && abs(reciprocal.rounded() - reciprocal) < 1e-7 {
        return "1/" + number(reciprocal)
      }
    }
    return number(value)
  }

  fileprivate func number(_ value: Double) -> String {
    String(format: "%.5g", locale: Locale(identifier: "en_US_POSIX"), value)
  }
}

extension Double {
  fileprivate var formattedEV: String {
    let rounded = (self * 10).rounded() / 10
    if abs(self) < 1e-8 { return "0.0" }
    let format = rounded == 0 ? "%+.3g" : "%+.1f"
    return String(format: format, locale: Locale(identifier: "en_US_POSIX"), self)
  }
}
