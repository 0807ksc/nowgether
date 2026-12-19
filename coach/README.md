# 나우게더 촬영 코칭 연구 · 2026.12.19

[사진과 코칭 비교 화면](library/index.html) · [출처 목록](library/sources.json) · [사진별 검토와 이용 조건](library/photos.json) · [Swift 결정 규칙](engine/README.md) · [학습과 결과](llm/README.md)

**첫 베타 권장안**은 기기에서 측정한 값과 사용자의 촬영 의도를 Swift 엔진에 넣고, 결정에 맞는 짧은 한국어 문장 하나를 표시하는 방식이다. 의도가 불분명하거나 기기 한계를 넘으면 개입하지 않는다. 카메라의 AUTO는 유지한다. 이번 코드는 독립 실행 패키지이며 실제 앱의 영상 분석, 센서 조작과 V14.2 화면 연결은 남아 있다.

## 조사와 사용 범위

Luna가 수집·정리한 강좌와 사진을 중심으로 Google 검색 결과와 지정 갤러리를 직접 대조했다. Astra가 Swift 규칙과 문장 실험을 개발했다. 학습 대상은 Mac에 있던 Qwen3-4B의 LoRA 어댑터다. Astra 자체의 가중치를 변경하지 않는다.

- 본문을 확인한 27개 URL을 남겼다. 한국어 10, 영어 4, 스페인어 5, 일본어 5, 프랑스어 3건이다. 같은 강좌의 번역판 EN01·ES03을 한 묶음으로 세면 26개다. 재확인이 안 된 검색 요약, 목록만 확인한 글과 중복 주소는 제외했다.
- [지정 갤러리](https://gall.dcinside.com/board/lists/?id=etc_g)의 [놀이공원](https://gall.dcinside.com/board/view/?id=etc_g&no=55758)과 [등대·정류장](https://gall.dcinside.com/board/view/?id=etc_g&no=55746) 글에서 게시 화면 사진을 두 장씩 확인했다. 이 사례로 ‘밝게 보이기와 실루엣’ 및 ‘중앙 유지와 삼분할’ 검수를 추가했다. 관련 갤러리 DC01~04는 별도 출처이고 DC01의 자동 비평은 검증된 정답으로 쓰지 않는다.
- [브런치 노출 강의](https://brunch.co.kr/@elanvital7/1)에서 정리한 심도와 셔터의 효과, [일본 니콘의 역광 설명](https://nij.nikon.com/learn/phototech/cameralesson/lesson11.html), [소니의 야경 사례](https://www.sony-latin.com/es/electronics/support/articles/00223367) 등 13개 글의 개념을 참고해 90개 한국어 상황과 문장을 새로 썼다. 본문이나 댓글을 모델 입력에 복제하지 않았다. ID와 URL은 [refs.json](llm/refs.json)에 있다. 촬영 성공과 문구 정확도는 서로 다른 평가다.
- 사진은 CC0 표기 13개와 공개 도메인 표기 3개를 받아 원본과 화면용 축소본을 분리했다. Wikimedia Commons 7개, [scikit-image 0.25.2](https://github.com/scikit-image/scikit-image/blob/v0.25.2/skimage/data/_fetchers.py) 예제 9개다. 작성자·원문·라이선스·SHA-256은 사진별로 기록했다. 원본의 EXIF가 남아 있을 수 있어 외부에 공개하거나 앱에 번들로 넣지 않는다. 비전 모델 학습에는 사용하지 않았다. 16개 파일에 게시판 사진은 포함하지 않는다.
- 관찰 메모는 그 장면에서 가능한 표현과 의도별 문제를 짚는다. 창문에 맺힌 빛의 번짐과 장노출 폭포는 의도적인 흐림의 예다. 시계 숫자를 읽으려는 목적이라면 가로 흔들림은 개선 대상이다. 밝기나 선명도 하나로 작가의 완성도를 평가하지 않는다.

## 서로 다른 상황의 수치 읽기

| 상황 | 자료가 보여주는 차이 | 구현에서의 판단 |
|---|---|---|
| 노출과 심도 | [후지필름](https://fujifilm.jp/support/digitalcamera/knowledge/focus/)은 ISO 100에서 ƒ16·1/60, ƒ8·1/250, ƒ4·1/1000의 비슷한 밝기를 비교한다. | 같은 노출에도 원하는 움직임과 배경에 따라 선택이 다르다. 합성 심도는 광량 보정에서 뺀다. |
| 움직임 | [탐론](https://tamron-americas.com/es/blog/que-es-el-barrido-en-fotografia/)은 1/60에서 1/30으로 늦추는 연습을, [프랑스 사례](https://www.nikonpassion.com/comment-faire-un-effet-de-file-en-photo-tutoriel-photo/)는 자전거 1/125와 보행자 1/30을 소개한다. | 속도와 추적 여부를 확인한다. 예제의 1/100초·ISO 800에서 정지 목표는 1/200초·예상 ISO 1600, 잔상 목표는 1/40초·예상 ISO 320이다. ISO만 보상할 수 있다고 가정했다. |
| 역광 | [영어권 인물 촬영](https://shootdotedit.com/blogs/news/4-tips-for-shooting-with-backlight/)은 피사체 측광을, [스페인어 실습](https://theimagen.com/practica/practica-5-contraluz/)은 실루엣을 보여준다. | 피사체를 밝히려는 경우에만 노출 여유를 보고 한 단계 제안한다. 스스로 고정한 수치를 바꾸지 않는다. |
| 구도 | [캐논코리아](https://kr.canon/magazine/detail/6088)는 삼분할과 대칭, 소실점을 함께 소개한다. | 삼분할을 의도할 때만 교차점을 제안한다. 해상 표지를 한가운데 두려는 사람에게는 침묵한다. |

## 결과와 한계

[21개 재생 사례](library/cases.json)는 가상 장면 11개, 갤러리 관찰에서 착안한 가상 입력 4개, 나무 비교 사진의 세 영역에 두 의도를 적용한 6개다. 동일 사진에서 파생한 사례가 섞여 있어 독립적인 정확도 표본으로 합산하지 않는다.

나무 사진은 위·가운데·아래의 1,000픽셀 영역 세 군데를 25픽셀 구분선 없이 읽는다. 긴 변 1,536픽셀 이내로 디코딩한 sRGB의 가중 밝기와 한 채널이라도 255인 픽셀의 비율을 측정했다. 센서의 RAW 포화도와 다를 수 있다. 잎 표본은 각 컷의 왼쪽 위를 원점으로 가로 50~80%, 세로 28~65% 구역이다. 영상 안정성, 신뢰도, 사용자 의도와 가용 범위는 예시 입력이다. 원본의 단일 EXIF를 세 장에 나눠 쓰지 않았다.

**재검토할 사례** — 윗장·가운데·아랫장 전체의 평균 밝기는 62.5%, 44.7%, 28.8%다. 가운데 컷은 ‘잎을 밝게’ 조건에서 잎 영역 밝기 25.7%가 임계값 28%보다 낮아 +0.3 EV를 제안한다. 기준 컷을 유지하자는 검수 가정과 어긋났다. 밝은 윗장도 채널 포화 비율은 0.12%에 그쳐 2% 규칙이 작동하지 않는다. 밝음과 포화는 다르다. 이 한 장으로 임계값을 재조정하지 않는다. 다음 실험에서 밝은 길과 그늘이 함께 보이는 별도 장면으로 불필요한 개입 횟수를 센다.

문장 평가 20건에서 기본 모델 2건, 학습 모델 18건, 사전 정의한 문장 조회 20건이 일치했다. 모델은 2건에서 요청한 이유를 생략했다. 문체가 맞지 않으면 출력 검증기가 거부한다. 정답 문장 자체가 고정돼 있어 실시간 제품에서는 조회 방식이 단순하다. [학습 어댑터](llm/run/adapter/adapters.safetensors)는 별도 실험용이며 기본 모델은 포함하지 않는다.

## 재검수

Mac에서 이 폴더를 기준으로 실행한다. 저장된 결과를 검증할 때 모델 다운로드나 GPU가 필요 없다.

```sh
swift test --package-path engine
(cd llm && python3 -B -m unittest && python3 -B audit.py)
python3 -B review.py "$(swift build --package-path engine --show-bin-path)/astra-coach"
```

측정치를 갱신할 때는 먼저 `swift library/measure.swift library/photos/* > library/observations.jsonl`을 실행한 뒤 위의 review.py 명령으로 비교 화면을 다시 만든다. 로컬에서 `library/index.html`을 직접 열 수 있다. 모든 화면 수치는 저장한 결과를 읽으며 실시간 모델 호출은 없다.
