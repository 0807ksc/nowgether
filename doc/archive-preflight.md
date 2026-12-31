# iOS 배포 아카이브 사전 검사

다음 명령은 Mac과 Xcode에서 Release 구성을 `generic/platform=iOS` 대상으로 서명 없이 아카이브한다.

```bash
bash tools/archive-ios-preflight.sh
```

기본 아카이브 경로가 이미 있으면 덮어쓰지 않는다. 경로를 바꿀 때는 `ARCHIVE_PATH=/새/경로.xcarchive`를 지정한다.

스크립트는 아카이브 안에서 `com.nowgether.app`, AppIcon asset catalog, `PrivacyInfo.xcprivacy`를 확인하고 시뮬레이터 카페 샘플이 없는지 확인한다. 카메라·동작·사진 추가 권한 문구가 비어 있거나 사진 읽기 권한이 선언되면 검사를 중단한다. 설정 번들의 한국어·영어 문자열 파일과 설정 목록의 문법을 검사하고 촬영 코칭 스위치가 기본으로 켜져 있는지 확인한다. 이 결과는 Release 구성과 번들 구성의 사전 점검이다. 개인 개발 서명, App Store 배포 서명, 유료 팀 권한, 업로드, TestFlight 심사·승인을 증명하지 않는다.

실제 서명과 업로드는 [#48 실기기 통합 검수](https://github.com/0807ksc/nowgether/issues/48)와 [#24 Apple 팀·TestFlight 권한](https://github.com/0807ksc/nowgether/issues/24)을 완료한 뒤 진행한다. 최종 업로드 빌드, 심사 상태, 승인된 빌드 번호는 서로 구분해 기록한다.
