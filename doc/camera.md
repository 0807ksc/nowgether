# 사진 한 장을 직접 찍는 카메라

[낮은 눈금 시연](../poc/index.html?v=14.2&scene=arc) · [기준 장비와 사진 38건 분석](exposure-reference.md)

[코칭 시연](../poc/index.html?scene=coach) · [ISO](../poc/index.html?scene=iso) · [밝기](../poc/index.html?scene=exposure) · [조리개](../poc/index.html?scene=depth) · [셔터](../poc/index.html?scene=shutter)

## 확정한 카메라 화면 · V14.2

눈금 지름은 첫 단일 눈금의 90%로 줄였다. 390px 기준 반지름은 540px에서 486px로 바뀌었고 축을 위쪽으로 같은 거리만큼 옮겨 꼭대기와 너비를 유지한다. 기존 조작과 촬영 흐름을 유지한다.

코칭 제목의 상태는 조리개만 고정하면 A(조리개 우선), 셔터만 고정하면 S(셔터 우선), 둘을 모두 고정하면 M이다. M에서 감도가 자동이면 ‘M · 자동 ISO’, 감도까지 고정하면 ‘M · 수동’으로 구분한다. 둘 다 자동이거나 코칭을 끈 경우 제목에 상태를 추가하지 않는다. 별도 선택 메뉴는 없다.

## 한 화면에서 자동과 수동 오가기

- 사진 한 모드만 유지한다. 상단 M·AUTO·S·A는 위치가 고정되고 선택 밑줄과 강조색만 이동한다. ISO만 수동이면 M으로 표시하고 셔터 자동을 유지한다. 하단에는 가상 조리개·ISO·셔터를 둔다. 밝기는 초점 옆 해를 위아래로 밀어 조절하고 두 번 탭해 초기화한다. 기존 코칭은 미리보기 위에 유지한다. 가운데 기준선은 조리개에서 민트색, 셔터에서 보라색이다. 화면 너비 390px 기준 높이 110px, 한 칸 24px이다. 눈금을 좌우로 끌면 표시선에 가장 가까운 값으로 맞춘다. 보이는 숫자를 탭하면 해당 값으로 이동한다. 다시 누르면 닫히고 서로 전환해도 직접 고른 값은 남는다. 코칭과 조절 바의 배경 불투명도만 각각 기존보다 30% 낮췄다. 눈금을 움직이거나 값 고정을 누르면 그 항목만 M으로 고정한다. 자동은 한 항목만, 전체 자동은 구도와 초점을 유지하며 네 항목을 초기화한다.
- ISO·조리개·셔터가 모두 고정되면 수동 노출이다. 밝기는 자동 측광의 목표 보정량이다. 전부 고정한 상태에서 밝기를 움직이면 목표만 변한다. 코치는 자동으로 풀 수 있는 항목을 안내한다.
- 카페 사진에서 라테나 케이크를 탭한다. 화살표 방향으로 밀어 원에 맞추고 두 손가락으로 확대·축소한다. 안내의 오른쪽 화살표는 구도 → ISO → 밝기 → 조리개 → 셔터를 순환한다. 항목을 직접 열어도 된다. 하단 코칭을 누르면 안내와 격자가 함께 사라진다.
- 짧은 시연은 조리개부터 시작하고, 전체 시연은 구도부터 시작한다. 시연은 카페에서만 제공한다. ISO 400 → +0.3 EV → ƒ1.8 → ƒ5.6까지 변경하고 ISO와 조리개를 자동으로 되돌린 뒤 1/30초와 1/250초를 비교한다. 시연 중 촬영과 편집을 막고 중지·종료 시 이전 값을 복원한다. 실습에는 자동 촬영이나 점수, 필수 단계가 없다.
- 탭으로 초점을 옮기고 해 모양을 위아래로 끌면 밝기가 바뀐다. 원본을 누르는 동안 같은 구도의 효과 적용 전 사진을 본다. 발행 대기나 홈에서 자신의 예시 사진을 크게 열면 네 값과 A(자동)·M(수동)이 남는다.

## iPhone 구현 가능성

2026-12-17 기준 Apple 개발자 문서 검토 결과다. 웹 시연과 별도로 Swift와 AVFoundation 기반 캡처 모듈을 권장한다. 실제 iPhone 검증은 남아 있다.

| 동작 | 구현 판단 | 지원 조건과 제한 |
| --- | --- | --- |
| 두 손가락 줌 | 가능 | 핀치 시작 시 배율에 손가락 사이 거리의 변화율을 곱한다. 현재 세션의 [허용 줌 범위](https://developer.apple.com/documentation/avfoundation/avcapturedevice/minavailablevideozoomfactor)로 제한하고 `videoZoomFactor`에 적용한다. iOS 촬영 화면은 1배로 열리고 현재 적용 배율을 표시한다. 배율을 누르면 1배로 돌아간다. 시뮬레이터 샘플 미리보기는 1–5배 범위로 조작을 확인한다. 깊이 출력을 켜면 사용 가능한 범위가 달라질 수 있다. |
| 탭 초점 | 지원 렌즈에서 가능 | [프리뷰 좌표 변환](https://developer.apple.com/documentation/avfoundation/avcapturevideopreviewlayer/capturedevicepointconverted%28fromlayerpoint%3A%29) 후 초점 지점 지원 여부와 초점 모드를 확인한다. 전면 반전과 회전을 검증한다. 탭이 직접 설정한 ISO와 밝기를 바꾸지 않게 측광과 분리한다. |
| ISO·셔터·조리개 | 기기와 OS별 조합 검사 필요 | [Apple 우선 설정 API](https://developer.apple.com/documentation/avfoundation/avcapturedevice/setexposuremodecustom%28lensaperture%3Aduration%3Aiso%3Acompletionhandler%3A%29?language=objc)는 일부만 고정하고 나머지를 자동으로 유지할 수 있다. OS 가용성, 활성 포맷의 각 범위와 `supportsExposureModeCustomWithLensAperture:duration:ISO:`를 먼저 검사한다. |
| 밝기 | 자동 노출 목표 보정 | [노출 보정 동작](https://developer.apple.com/documentation/avfoundation/avcapturedevice/exposuretargetbias?language=objc)을 참고한다. iOS에서 ISO와 셔터를 모두 고정하면 밝기를 디지털로 보정한다. |
| 가상 조리개 | 광학 조절 미지원 기기의 대안 | 첫 빌드는 선택한 초점을 중심으로 반경에 따라 흐림을 적용한다. 거리를 측정하거나 인물 윤곽을 분리하지 않는다. 광학 조리개 값은 EXIF에 유지하고 효과 값은 별도로 기록한다. 미리보기는 근사치이므로 저장 결과와 대조한다. |

### 호환성 처리 순서

1. 자동은 연속 자동 노출로 시작한다. ISO·셔터·조리개 중 고정한 값과 자동 상수를 조합해 지원 여부를 조회한다. 조리개는 실제 허용 범위가 있는 렌즈만 광학 조절로 제공한다.
2. 지원하지 않으면 [기존 수동 ISO·노출 시간 제어](https://developer.apple.com/documentation/avfoundation/capture-device-exposure)를 확인한다. 한 값만 고정하려면 측광 오차에 따라 앱이 나머지 값을 계산해 함께 설정하고 한계에서 멈춘다. 지원할 수 없는 조합은 사용자에게 알린다.
3. 직렬 캡처 큐에서 설정을 적용한다. 렌즈 전환 시 범위를 다시 조회하고 미리보기 수치와 저장 메타데이터를 비교한다. 코칭 문구 생성은 기기 내부에서 처리 가능하다.

### 가장 먼저 실기기에서 확인할 위험

**같은 렌즈와 포맷에서 수동 노출·줌·깊이 출력을 동시에 사용할 수 있는지**가 핵심이다. 각 기능이 단독 지원되더라도 동시 사용 가능 여부는 별도 확인한다. 우선 후면 메인 카메라에서 수동 노출과 핀치를 검증하고, 깊이 출력을 붙여 줌 범위와 지원 조합을 다시 조회한다. 충돌 시 ISO와 노출을 유지하고 심도는 피사체 분리로 대체하거나 비활성화한다.

- 실시간 심도는 비디오 프레임과 깊이 프레임을 동기화하고, 저장 시 고해상도 사진의 깊이 정보를 다시 사용한다. 탭 지점이 머리카락이나 유리컵 경계일 때 번짐과 초점 이동을 검수한다.
- 단일·다중 카메라, 전후면, 밝은 창가·어두운 실내에서 초기값과 최솟값·최댓값, 줌 변경 전후, 조절 직후 셔터를 확인한다. 실제 ISO와 노출 시간, 미리보기 지연, 발열을 기록한다.
- 코칭 문구와 수치 조절은 기기 내부 로직으로 충분하다. 별도 LLM이나 서버 전송이 필요하지 않다. 사진 문구와 태그 생성은 [촬영 후 별도 처리](on-device-ai.md)한다.

## 웹 데모가 재현하는 범위

[기준 장비와 계산 근거](exposure-reference.md)에 따라 Z 7과 35mm 렌즈를 기준으로 측광과 가상 심도를 시연한다. 조리개는 ƒ1.8~16, 시간은 1/4~1/8000초, 감도는 ISO 64~25,600이다. 카페의 라테와 케이크는 미리 정한 두 지점으로 구도를 안내한다. 자동 조절과 코칭에는 규칙을 사용한다. 셔터가 느려지면 손떨림을 가정한 방향 흐림을 더한다.

예시 게시물은 작은 구도·설정 정보를 저장해 다시 그린다. 기기 연결 시 사진은 로컬 저장 전용이며 센서 파라미터를 직접 변경하지 않는다. 별도 실습 링크는 새로고침하면 초기화된다.

## 시연 이미지 제작 기록

내장 imagegen으로 생성한 [카페 배경](../poc/assets/cafe.png)에 사용한 프롬프트다.

> Create ONE edge-to-edge vertical 3:4 smartphone photograph of a sunlit Seoul cafe table by a large window, no UI or lettering anywhere. Wide enough to allow digital zoom. A small ivory porcelain latte cup with exquisite white heart rosetta latte art, handle on the right, on a saucer, near foreground. The CENTER of the latte art is at 54 percent across, 58 percent down and the cup rim spans just 24 percent of frame width. A slice of strawberry cream sponge cake with two bright red fresh strawberry halves on a separate plate behind to the left of the latte, center at 33 percent across and 44 percent down. Higher viewpoint looking slightly down so latte surface is clear. Left edge a small clear flower vase with tiny white blossoms, soft green leaves and dark window frames behind. The sun slants across the warm wood table, dappled shadows, tactile, delicate lived-in details, rich natural colors, airy highlights, cozy yet cool, modern Seoul food photography. Leave generous negative space around the cup, especially extra wood table at bottom and sides. No people, no hands, no borders, no graphics. Authentic candid optical depth of field, sharply detailed pastry and coffee, soft bokeh background.

### iOS 촬영 화면 검수

- 기기에서 카메라 접근을 허용한 뒤 다시 실행하면 미리보기를 바로 연다. 최초 요청과 권한 거절 상태는 각각 안내한다.
- 시뮬레이터는 카페 사진으로 촬영 흐름을 검수한다. 시뮬레이터의 밝기와 흐림은 모의 효과다. 실기기에서 ISO·셔터는 렌즈 지원 범위만 사용하며 가상 조리개는 별도 효과로 표시한다.
- 가상 조리개·ISO·셔터 모두 하단에 같은 가로 곡선 눈금을 펼친다. ISO는 왼쪽으로 밀면 증가하고 오른쪽으로 밀면 감소한다. 조작 전후 미리보기와 촬영 버튼 위치가 유지돼야 한다. 개별 자동은 눈금 아래, 전체 자동은 촬영 버튼 오른쪽이다.
- 코칭을 켜고 구도 단계에 들어가면 기기 내 Vision으로 눈에 띄는 영역을 찾는다. 결과가 없으면 작은 명암 격자에서 이어진 고대비 영역을 찾는다. 주 피사체 후보는 화면에 보이는 비율과 면적, 중심까지의 거리로 비교한다. 사람·카페 등 사물 종류를 분류하지 않는다.
- 구도 후보는 중앙, 삼분할, 좌우 여백, 상하 여백이다. 피사체가 잘리는 배치는 제외하고 크기·가로세로 비율·이동량에 따라 점수를 매긴다. 가장 높은 점수의 구도를 적용하고 차이가 작으면 코칭 문구를 좌우로 밀어 대안을 고른다. 프레임을 자동으로 자르거나 카메라 설정을 바꾸지 않는다.
- 목표 원과 화살표는 화면에서 피사체가 움직여야 하는 방향이다. 문구는 카메라를 돌릴 방향을 안내한다. 정렬되면 화살표를 숨기며 작은 흔들림에는 다시 표시하지 않는다. 자동 추적을 잃으면 다시 탐색하고, 사용자가 탭한 대상은 재탭을 우선한다. 코칭을 끄면 추적과 탐색을 중단한다.
- 안내 옆 화살표로 구도 → 감도 → 밝기 → 가상 조리개 → 셔터 → 촬영 준비를 순서대로 연다. 지원되지 않는 단계는 건너뛴다. 단계를 바꾸어도 직접 고정한 값이 유지되고 언제든 촬영할 수 있어야 한다.
- 코칭을 끄면 격자와 안내가 함께 사라진다. 왼쪽 최근 사진으로 보관함을 열어 비교·삭제하고 돌아온다. 웹의 단계별 시연과 사진 밀기는 실기기 카메라에 적용하지 않는다.

### 수동 노출 촬영과 저장값 대조

- 셔터를 누르는 순간의 설정으로 노출을 다시 요청한다. 카메라가 실제 프레임에 반영했다고 응답해야 사진을 촬영한다. 세션이 중단되거나 3초 안에 응답하지 않으면 촬영을 중단하고 재시도를 안내한다.
- ISO나 셔터 속도를 고정한 경우 [Apple의 수동 노출 촬영 지침](https://developer.apple.com/documentation/avfoundation/avcapturedevice/setexposuremodecustom%28duration%3Aiso%3Acompletionhandler%3A%29)에 따라 사진 처리 우선순위를 speed로 지정한다. 저조도에서 다중 프레임 합성이 고정값을 덮어쓰는 것을 방지한다.
- 촬영 후 요청한 고정값과 저장 사진 EXIF를 대조한다. 기기 단계와 분수 반올림 차이를 감안해 0.2스톱을 초과하면 차이를 표시한다. EXIF가 없으면 확인 불가로 표시한다. 보관함에서 사진별 ISO·셔터를 확인한다.
- 실기기에서는 고정 ISO만, 고정 셔터만, 두 값 모두 고정한 상태로 각각 밝은 곳과 어두운 곳에서 촬영한다. 다이얼을 놓자마자 누른 사진과 기다렸다 누른 사진의 EXIF를 비교한다. 시뮬레이터의 모의 노출은 센서 적용 증거로 사용하지 않는다.

## 후면 렌즈와 줌

후면 트리플, 듀얼 와이드, 듀얼, 광각 순서로 연결 가능한 입력 하나를 선택한다. 가상 카메라에서는 광각 시작점을 1×로 환산하고 시스템 전환 배율을 버튼으로 표시한다. 버튼은 시스템 줌 램프로 목표 배율까지 이동한다. 핀치는 진행 중인 전환을 멈추고 현재 실제 배율에서 이어진다. 전환 중 촬영하면 촬영 시점의 배율을 기록한다. 저장 기록의 줌도 광각 기준이다. 실제 렌즈 선택은 조도·초점 거리·노출 잠금에 따라 달라질 수 있다.

최종 검수에서 밝은 장면과 어두운 장면의 각 배율을 촬영해 실제 렌즈, 초점 거리, ISO와 셔터 지원 여부를 확인한다. 가상 조리개는 광학 FNumber와 구분한다.

[저장 형식과 사진 정보 설정 후보](settings-candidates.md)

자동 렌즈 전환 입력이 수동 노출을 지원하지 않으면 ISO 또는 셔터 고정 시 광각 입력으로 전환한다. 1× 미만은 광각 최솟값으로 제한하고, 망원 구간에서는 디지털 줌을 사용한다. 두 항목을 모두 자동으로 풀면 가상 카메라로 복귀한다. 렌즈 변경 후 초점을 다시 지정한다.

## 가상 조리개 우선 A

A는 ISO와 셔터를 자동으로 설정하고 가상 조리개를 유지한다. 기본 ƒ5.6에서 시작해 ƒ값을 낮추면 밝아지고 배경 흐림이 커진다. 미리보기와 저장 모두 하이라이트 보호를 위해 0.75 × log₂(5.6 / ƒ값) EV로 축소 보정한다. AUTO는 가상 조리개를 해제한다. EXIF의 물리 조리개는 그대로 둔다.

## 카메라 첫 화면

이미 권한을 허용한 경우 화면 모델 생성과 함께 세션을 먼저 시작하고 보관함 무결성 검사는 세션 시작 뒤에 예약한다. 첫 요청에서는 사용자가 카메라 열기를 누른 후 권한을 요청한다. 보관함 버튼은 비동기 축소본을 사용한다.

실기기에서 권한 허용 후 앱을 완전히 종료하고 다시 실행한다. 아이콘을 눌러 실행한 시점부터 실제 피사체가 처음 보일 때까지 500ms 이하가 목표다. Debug 로그의 `Nowgether first preview`는 앱 초기화부터 화면에 연결된 미리보기 레이어의 재생 시작까지 측정한다. 프로세스 초기화 이전과 디스플레이 표시 지연이 빠져 있어 보조 지표로만 쓴다. 실기기 화면 기록으로 전체 시간을 확인한다. 시뮬레이터는 시작 화면 분기와 권한 복귀만 검증한다.

### 자동 구도 표시와 센서 검수

- 추천 구도에 맞춰 중앙 십자, 삼분할, 여백선 또는 원뿔의 삼각형을 그린다. 위가 좁고 아래가 넓은 윤곽이면 원뿔 후보의 점수를 높인다.
- 탐지 영역을 32×32 명암 영상으로 줄여 양쪽 경계를 추정한다. 유효한 행이 부족하면 생략한다. 추적 중에는 윤곽을 평행 이동하므로 모양이나 거리 변화에는 오차가 있다. 저장 사진에 합성하지 않는다.
- 피사체 중심이 목표 반경에 들어오면 이동 화살표를 숨기고 체크 표시와 성공 햅틱을 제공한다. 위치 일치는 렌즈 초점이나 노출 성공을 보증하지 않는다.
- 중력 벡터로 수평 편차를 표시한다. 바닥이나 천장을 향해 수평 기준이 불안정하면 숨긴다. 화면 점유율에 따른 권장 배율과 점선은 참고용이며 줌은 사용자가 조절한다.
- 실기기에서는 양방향 회전, 기울기 부호, 배율 변경 후 재탐지, 저대비 배경의 윤곽 오차, 햅틱 반복 및 지연을 확인한다.
