# AstraCoach 촬영 코칭 엔진

장면 한 건에 대해 한국어 행동 한 가지를 제안하거나 안내를 생략한다. Swift 6 패키지이며 외부 의존성이 없다. 카메라를 직접 열지 않는다. SubjectFinder는 호출자가 제공한 이미지를, SubjectTrack은 영상 버퍼를 사용한다. 측정값, 사용자 의도, 현재 렌즈의 지원 범위는 호출자가 제공한다. 수치와 문장은 로컬 규칙으로만 결정한다.

## 실행

패키지 폴더에서 실행한다. 예제는 가상의 측정값으로 만든 11개 장면이다.

```sh
swift test
swift run astra-coach < Examples/scenes.jsonl
```

같은 장면을 서로 다른 의도로 비교할 수 있다. 아래 명령은 각각 두 줄씩 출력한다.

```sh
# coffee_thirds / coffee_center
sed -n '1,2p' Examples/scenes.jsonl | swift run astra-coach
# backlit_subject / silhouette
sed -n '5,6p' Examples/scenes.jsonl | swift run astra-coach
# freeze_motion / show_motion
sed -n '7,8p' Examples/scenes.jsonl | swift run astra-coach
```

예제 7~8행에서 현재 셔터는 1/100초, ISO는 800, 움직임은 초당 300픽셀이다. 정지 의도에는 1/200초를, 궤적 의도에는 1/40초를 제안한다. 자동 ISO가 단독으로 화면 밝기를 유지한다고 가정하면 예상 감도는 각각 1600과 320이다. 어두운 실내에서 동작을 멈춰 담으려면 자동 ISO에 여유를 두는 편이 유리하다. 감도를 높일 때의 노이즈는 실기기에서 확인한다.

앱에서는 로컬 패키지의 `AstraCoach` 라이브러리를 연결한다.

```swift
import AstraCoach

var intent = Intent()
intent.frame = .thirds
var scene = Scene(enabled: true, confidence: 0.92, stableFrames: 4, intent: intent)
scene.tapX = 0.54
scene.tapY = 0.58
let decision = Astra.decide(scene)
if decision.action != .abstain {
    print(decision.shortMessage) // 피사체를 오른쪽 아래 격자 교차점에 맞춰 보세요.
}
```

## 입력 계약

JSONL 한 줄마다 `enabled`, `confidence`, `stableFrames`, `intent`가 필요하다. 예를 들어 아래 장면은 사용자가 기울인 구도를 유지한다.

```json
{"enabled":true,"confidence":0.9,"stableFrames":4,"intent":{"horizon":"tilted"},"horizonDegrees":-6}
```

| 필드 | 단위와 의미 |
| --- | --- |
| `confidence`, `stableFrames` | 사용한 측정 중 가장 낮은 신뢰도 0~1, 같은 조건이 이어진 프레임 수. 호출자가 렌즈 전환·장면 변경 시 다시 센다. |
| `intent` | 필요한 항목만 지정한다. `light`는 detail, subject, silhouette, highKey 중 하나다. `motion`은 freeze, trail이고 `depth`는 separate, deep이다. `frame`은 thirds, center, symmetry, free이며 `horizon`은 level, tilted다. 미지정 시 빈 객체를 쓴다. |
| `exposure` | 구도만 볼 때는 생략 가능하다. 노출을 넣을 때는 `seconds`(초), `iso`, `ev`(현재 목표 보정량)가 필요하다. `fNumber`는 물리 조리개, `effectFNumber`는 소프트웨어 효과다. |
| 각 노출 항목 | `{"value":800,"min":50,"max":6400,"locked":false}`처럼 현재 적용값, 동시에 지원하는 연속 범위, 수동 고정 여부를 제공한다. 고정 렌즈는 물리 조리개를 생략하거나 최솟값과 최댓값을 같게 둔다. |
| `clippedFraction`, `subjectLuma`, `specularOnly` | 보호하려는 영역 안에서 밝은 부분이 포화된 픽셀 비율, 탭한 피사체의 미리보기 휘도(각각 0~1), 포화 영역이 반사광에만 해당하는지 여부다. 하이라이트 보존은 마지막 값이 명시적으로 false일 때만 판단한다. |
| `subjectSpeed`, `shakeSpeed`, `supported` | 긴 변을 1080픽셀로 환산한 미리보기에서 피사체 속도와 손떨림 잔여 속도(픽셀/초), 지지대 사용 여부다. 의도한 패닝은 손떨림 측정에서 제외한다. |
| `distractingBackground`, `maskConfidence` | 배경과 피사체를 분리할 필요가 있는지, 분할 신뢰도 0~1이다. |
| `horizonDegrees`, `tapX`, `tapY` | 검출한 수평선 각도 −90~90도, 회전·반전이 반영된 미리보기의 왼쪽 위가 원점인 0~1 좌표다. 탭 좌표는 쌍으로 입력한다. |

## 선택 순서와 예외

측정 신뢰도 0.8 이상, 안정 프레임 3개 이상을 요구한다. 아래 순서로 첫 적용 후보 하나를 고른다. 우선한 후보가 수동 고정이나 기기 한계로 막히면 그 이유로 안내를 생략한다. 수동 고정을 해제하거나 센서를 조작하지 않는다.

1. **밝기** — `detail` 또는 `silhouette`에서 중요한 영역이 2% 이상 포화되면 `protect_highlights`로 ⅓ EV 낮춘다. `subject`에서 휘도가 0.28 미만이고 포화가 0.5% 미만이거나 반사광만 포화되면 `lift_subject`로 ⅓ EV 높인다. 실루엣을 밝히거나 하이키를 어둡게 하지 않는다.
2. **움직임** — 속도와 현재 노출 시간의 곱으로 번짐 길이를 추정한다. `freeze_motion`은 2픽셀 초과 시 1.5픽셀을, `show_motion`은 5픽셀 미만 시 8픽셀을 목표로 한다. 기기 범위 안에서 목표 방향을 유지하며 익숙한 분수 표기를 선호한다. 흔들림이 2픽셀을 넘고 받침이 없으면 `steady_camera`를 고려한다. 느린 셔터를 제안하려면 흔들림 측정이나 지지대 확인이 필요하다.
3. **배경 분리** — `separate`와 배경 방해가 함께 확인되면 `open_aperture`로 물리 조리개를 약 한 스톱 연다. 가변 조리개가 없는 경우 분할 신뢰도 0.9 이상일 때만 `blur_background`를 제안한다. 가상 조리개는 광학 노출에 영향을 주지 않는다.
4. **구도** — `level_horizon`은 수평을 요청하고 2도 이상 기울어진 경우에 적용한다. `frame_thirds`는 삼분할 의도가 있고 탭 지점에서 가장 가까운 교차점까지 정규화 거리 0.08 이상일 때 적용한다. 중앙·대칭을 선택하면 교차점으로 옮기라고 하지 않는다.

노출 여유는 고정되지 않은 각 항목에서 가능한 변화량을 스톱으로 합산한다. ISO와 셔터는 비율의 밑이 2인 로그, 광학 조리개는 역비율 로그의 두 배를 쓴다. 선택한 심도나 움직임에 반하는 조절 여유는 계산에서 제외한다. 셔터 변경에 따른 밝기 차를 자동 ISO 하나로 보완할 수 있으면 `estimatedAutoISO = 현재 ISO × 현재 시간 / 제안 시간`을 함께 반환한다. 촬영 시 실제 자동 노출 결과는 기기마다 다를 수 있다.

## 결과와 검증 범위

- `action`은 위 아홉 가지 중 하나 또는 `abstain`이다. `message`는 한 문장이고 생략 시 빈 문자열이다. 짧은 문구는 Swift의 `shortMessage`에서 읽는다. 두 문구가 같은 숫자와 방향을 사용한다.
- `target.control`은 ev, seconds, fNumber, effectFNumber, point 중 하나다. `value`는 변경 후의 절대값이다. 위치는 `x`, `y`로 전달한다. EV 표시는 보통 소수 첫째 자리까지 반올림한다. 수치 적용 여부는 원래의 `target`과 기기 지원 조합을 다시 확인해 결정한다.
- `confidence`는 입력 측정의 신뢰도다. `reason`에 선택·생략 이유가 남는다. 형식 오류는 `invalid_json_or_schema`, 범위 오류는 `invalid_measurement`, 보완할 여유 부족은 `no_auto_headroom`이다. 한 줄을 읽지 못해도 다음 입력은 계속 처리한다.
- `sources`는 조사 자료의 참고 ID다. 역광과 하이라이트는 JA01·EN02·FR24, 노출과 심도는 KO03·JA02·JA04, 느린 셔터와 흔들림은 JA21·JA22·ES11, 구도는 KO04·KO05를 참조한다. 분할 효과는 프로젝트의 카메라 설계에 따르므로 외부 ID를 비워 둔다.
- 수치 기준과 우선순위는 실험을 위한 초기값이다. 테스트는 합성 장면과 셔터·감도 조합 420건을 포함한다. 화면 분석의 정확도, 실제 하이라이트 복원, 기기별 지원 조합, 렌즈 변경 후 노출, 코칭 효과는 별도의 촬영 검증이 필요하다.

## 구도 검증

`swift test`는 후보 정렬, 잘림 제외, 정렬 진입과 이탈 구분, 빈 화면과 대비 물체를 검증한다. macOS에서는 저장소의 카페 샘플을 288×384로 줄이고 매 프레임 수평 3픽셀, 수직 2픽셀 이동시킨 12개 프레임을 동일한 Vision 추적 코드에 넣는다. 각 축의 허용 오차는 화면 길이의 3%다. 첫 탐지와 추적 처리 시간은 호스트의 합성 입력 측정값으로 기록한다. 실제 촬영 중의 발열·프레임 지연은 별도 검수한다.
