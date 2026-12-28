# 카메라 설정 후보

[후보 관리 #91](https://github.com/0807ksc/nowgether/issues/91) · 채택 전이며 첫 배포 필수 조건에서 제외한다. 채택하면 항목별 구현 이슈를 연결한다.

iPhone 기본 설정 앱의 Nowgether 항목을 사용한다. 별도 설정 시트는 만들지 않는다. 촬영 코칭은 Settings.bundle의 표준 스위치와 촬영 화면이 같은 coachEnabled 값을 사용한다. 첫 실행 기본값은 켜짐이다. 권한은 iOS가 관리한다. 아래 저장 형식과 사진 정보는 구현 후에만 노출하며, 기기별 지원 여부가 달라지는 항목은 촬영 전에 확인한다. 기본값은 현재 동작을 유지한다. 변경은 다음 촬영부터 적용하며 이전 사진은 변환하지 않는다.

| 후보 | 기본 | 선택 시 동작과 확인 조건 |
|---|---|---|
| 저장 형식 | JPEG | HEIC는 현재 출력의 availablePhotoCodecTypes에 HEVC가 있을 때 제공한다. 촬영과 효과 적용 후 인코더를 함께 전환한다. 실제 파일 타입, 방향, 미리보기와 재열기를 대조한다. |
| RAW 원본 추가 | 끔 | Apple ProRAW 또는 Bayer RAW DNG와 보정본 한 쌍을 한 사진으로 관리한다. 현재 입력에서 isAppleProRAWSupported 및 availableRawPhotoPixelFormatTypes를 확인한다. 가상 카메라에서 Bayer를 사용할 수 없으면 단일 렌즈 전환 필요성을 표시한다. 렌즈 변경 시 재확인한다. |
| 앱 이름 기록 | 끔 | TIFF Software(0x0131)에 Nowgether와 앱 버전을 넣는다. 기존 Software 값 처리 방침을 정하고 무보정 JPEG는 재압축 없이 기록 가능한지 확인한다. 작가명이나 저작권, 전자서명과 구분한다. |
| 보정 정보 내보내기 | 끔 | 앱 전용 XMP에 VirtualAperture, DigitalEV 등 실제 적용한 효과와 버전을 기록한다. AUTO일 때 가상 수치를 만들어 넣지 않는다. 공유 중 XMP가 제거돼도 내부 기록을 유지한다. |

## 현재 구현과 검수 근거

- NowgetherApp.swift의 촬영 코덱은 JPEG, 효과 출력은 public.jpeg, 저장 및 재열기 경로는 photo.jpg다. info.json에 virtualAperture를 별도 저장한다. HEIC와 DNG 저장은 미구현이다.
- 물리 조리개 FNumber, 셔터 ExposureTime(초), 감도 PhotographicSensitivity(0x8827, ImageIO ISOSpeedRatings), 광학 초점 거리 FocalLength는 카메라가 기록한 값을 보존한다. ApertureValue는 APEX 단위다. 가상 흐림을 이 두 조리개 태그에 쓰지 않는다. 가상 조리개의 범용 Exif 전용 필드는 확인하지 못했다. 디지털 밝기 보정도 촬영 당시 ExposureBiasValue와 분리한다.
- 실제 CaptureEffects를 사용한 합성 JPEG 검증에서 원본, 가상 ƒ2.8, 디지털 +0.7 EV, 두 효과 동시 적용 모두 ISO 320, 0.008초, ƒ1.6, 5.1 mm, 노출 보정 +0.7, ExposureMode 1, 방향 6이 보존됐다. 태그의 존재와 수동 설정 일치 여부는 실사진으로 별도 대조한다. ISO와 셔터만으로 앱의 M/S/ISO 고정 의도를 복원하지 않는다.
- 형식 추가 전 Shot.file과 Library의 저장·검증·복구·삭제를 파일명 기반으로 바꾸고 기존 photo.jpg를 읽도록 한다. RAW와 보정본의 콜백 순서가 달라도 쌍으로 저장하고 실패 시 부분 파일을 정리한다. 공간 부족, 저장 지연, EXIF 보존, 재실행, 삭제를 검증한다. 가상 조리개 효과는 보정본에만 굽는다.

## 근거

[CIPA Exif 및 XMP 규격](https://cipa.jp/e/std/std-sec.html) · [Adobe XMP 네임스페이스](https://developer.adobe.com/xmp/docs/xmp-namespaces/) · [Apple 사진 출력](https://developer.apple.com/documentation/avfoundation/avcapturephotooutput) · [RAW와 ProRAW 촬영](https://developer.apple.com/documentation/avfoundation/capturing-photos-in-raw-and-apple-proraw-formats) · [ProRAW 지원 기종](https://support.apple.com/en-ie/119916)
