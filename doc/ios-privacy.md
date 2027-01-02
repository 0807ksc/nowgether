# iOS 개인정보 및 오프라인 동작

## 현재 앱 데이터 흐름

- 카메라 프레임과 지원되는 깊이 정보는 기기에서 미리보기, 촬영 효과, 피사체 감지 및 코칭에 사용한다. 깊이 지도는 저장 사진에 넣지 않는다.
- 촬영 결과와 촬영 설정은 앱의 Application Support `Captures` 폴더에 저장한다. 해당 폴더는 백업 대상에서 제외한다.
- 따뜻한·필름 촬영은 같은 구도와 노출에서 색감 효과만 제외한 비교용 JPEG도 같은 폴더에 보관한다. 한 컷으로 집계하며 삭제할 때 함께 지운다. 사진 앱에는 선택한 효과가 적용된 결과만 내보낸다.
- 자동 촬영 대기 중에는 기기에서 얼굴과 사람 영역을 검사한다. 얼굴 인식용 특징이나 인물 목록은 저장하지 않는다.
- 사용자가 ‘사진에 저장’을 선택할 때만 사진 추가 전용 권한을 요청한다. 기존 사진을 읽지 않는다. 내보낸 사본은 앱 삭제와 별도로 유지되며 기기 설정에 따라 iCloud 사진과 동기화될 수 있다. 앱 자체의 외부 전송 검수와 시스템 사진 동기화를 구분한다.
- 위치, 계정, 광고 식별자, 서버 전송 큐는 사용하지 않는다.
- 앱과 로컬 코칭 모듈에서 HTTP, URLSession, Network.framework 호출을 사용하지 않는다. 촬영·보관함·비교 흐름은 네트워크 연결을 전제로 하지 않는다.

## Privacy manifest

`client/ios/Nowgether/PrivacyInfo.xcprivacy`는 추적과 수집 데이터가 없음을 선언한다. 앱은 `ProcessInfo.systemUptime`을 프레임 처리 간격 제한과 앱 내 조작 경과 시간 계산에만 사용하므로 Required Reason API의 `SystemBootTime` 항목에 `35F9.1`을 기록한다. 이 값은 앱 밖으로 전송하지 않는다.

촬영 코칭 스위치는 앱 전용 UserDefaults에 `coachEnabled` 값만 저장한다. SwiftUI의 `@AppStorage`와 설정 앱이 같은 설정을 읽도록 [Apple의 사용 사유](https://developer.apple.com/documentation/bundleresources/app-privacy-configuration/nsprivacyaccessedapitypes/nsprivacyaccessedapitypereasons)에 따라 `UserDefaults`에 `CA92.1`을 선언한다. 다른 앱의 설정은 읽지 않는다.

검증은 iPhone 17 Pro 한 대에서 `tools/test-ios-single-simulator.sh` 전체 suite를 실행한다. Release 앱 번들에 `PrivacyInfo.xcprivacy`가 포함되고, 촬영·재실행·보관함 열기가 통과하는지 확인한다. 시뮬레이터 검증은 실기기 네트워크 관찰을 대신하지 않는다. 실기기의 외부 전송 0건 측정은 [#48 통합 검수](https://github.com/0807ksc/nowgether/issues/48)에서 별도로 기록한다.
