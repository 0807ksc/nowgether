# Nowgether · 로컬 파일럿 API

[화면 계약](../doc/storyboard.md) · [실행 DB 모델](db.py) · [PostgreSQL DDL](schema.sql) · [OpenAPI 3](openapi.json)

28개 경로에 37개 HTTP 동작이 있다. 웹 목업의 예시와 API의 테스트 데이터는 독립적이다. 카메라를 열어도 서버에 실사진이 전송되지 않는다. 실제 계정이나 민감한 사진을 사용하지 않는다.

## 시작

프로젝트 루트에서 실행한다. 검증한 런타임은 Python 3.10이다. 데이터베이스를 따로 지정하지 않으면 api 디렉터리의 SQLite 파일을 쓴다.

```sh
cd api
uv venv --python 3.10 .venv
uv pip install -r requirements.txt
export NOW_DEMO=1
export NOW_REVIEW_KEY="$(.venv/bin/python -c 'import secrets;print(secrets.token_urlsafe(32))')"
.venv/bin/python demo.py
.venv/bin/python -m uvicorn app:app --host 127.0.0.1 --port 54803
```

[Swagger UI](http://127.0.0.1:54803/docs)의 **Authorize**에 `demo-jiwoo`를 넣는다. 데모 사용자 토큰은 `demo-jiwoo`, `demo-yoon`, `demo-dohyun`, `demo-haeun`이다. `GET /discover`를 실행하면 샘플 바다 팟 한 개가 보인다. 날짜가 바뀌면 `demo.py`로 당일 샘플을 한 번 더 넣을 수 있다. 해당 스크립트는 로컬 SQLite 전용이다. 일반 업로드와 별도로 프로젝트의 가상 해변 사진 세 장만 미리 공개된 테스트 데이터로 넣는다.

```sh
base=http://127.0.0.1:54803
curl "$base/discover" -H 'Authorization: Bearer demo-jiwoo'
curl "$base/explore?topic=sea" -H 'Authorization: Bearer demo-jiwoo'
curl "$base/photos" -H 'Authorization: Bearer demo-jiwoo' \
  -F capture_id=jiwoo-001 -F image=@../poc/assets/surf.webp \
  -F caption='바닷가 산책'
```

응답의 `id`와 `revision`을 확인한다. 아래는 **직접 시작한 별도의 개발 서버**에서 검수 키가 설정된 터미널용 예시다. 앱에 검수 키를 넣지 않는다.

```sh
curl "$base/review/$PHOTO_ID" -H "X-Review-Key: $NOW_REVIEW_KEY" \
  -H 'Content-Type: application/json' \
  -d '{"decision":"approve","revision":1,"topic":"sea","confidence":0.93}'
```

## 발행 설정과 대기 목록

기본값은 지연 30분이다. `GET /me/publication`으로 읽고 `PUT /me/publication`에 `{"timing":"10m"}`을 보낸다. 허용값은 `immediate`, `10m`, `30m`, `1h`, `manual`이다. 이후 촬영에 적용하며 업로드가 늦어질 때는 촬영 시점의 timing을 multipart에 명시한다. 중복 요청은 이미 저장한 일정을 유지한다.

`GET /me/photos?waiting=true`에서 본인의 대기·승인·심사 보류 내역만 읽는다. `eligible`은 Unix 초이며 수동·보류 시 null이다. 아래 두 요청은 작성자만 현재 revision으로 실행할 수 있다.

| 버튼 | POST /photos/{pid}/publication | 효과 |
| --- | --- | --- |
| 보류 | `{"action":"hold","revision":1}` | 해당 사진의 자동 발행 중지. timing이 paused가 된다. |
| 발행 | `{"action":"publish","revision":1}` | 시간 제한을 해제한다. 미승인 사진은 승인까지 비공개다. |

작성자 보류는 심사자의 held와 독립적이다. 이미 공개·삭제·차단되거나 revision이 다른 사진은 409를 반환한다. 시범 서버는 예약 작업 호출이나 조회 시 도래한 건을 반영한다. 앱을 열지 않아도 처리하려면 운영에서 `POST /jobs/publish`를 주기적으로 실행한다. 기존 파일럿 DB는 새 버전 시작 시 timing 열과 환경설정 테이블을 추가한다. 이전 사진의 eligible은 그대로 둔다.

## 화면과 서버 계약

| 동작 | 요청과 응답 |
| --- | --- |
| 촬영 | `POST /photos` multipart. 필수 image와 capture_id, 선택 caption·tags·captured_at·timing. 시간대 있는 촬영 시각이 최근 24시간 밖이거나 미래이면 접수일 사용. JPEG, PNG, WebP 정지 이미지, 10MiB·2,400만 화소 이하. 같은 사용자와 같은 ID·파일은 기존 건을 반환한다. |
| 심사 | `POST /review/{pid}`. approve, hold, block 중 하나와 현재 revision이 필요하다. 안전 승인과 사진별 발행 조건이 모두 충족된 경우에만 공개한다. `POST /jobs/publish`로 처리하거나 공개 목록 조회 때 처리한다. 둘 다 승인 없이 게시할 수 없다. |
| 사진 | `GET /me/photos`에서 본인의 상태·버전·공개 가능 시각을 확인한다. `GET /photos/{pid}`의 pod는 유효한 묶음일 때만 경로가 있다. 이미지 주소도 사용자 인증이 필요하다. PATCH는 caption, tags, revision을 받아 재심사한다. DELETE는 취소와 삭제를 처리한다. |
| 발견·탐색 | `GET /discover`는 pods, photos, accounts를 반환한다. `GET /explore`와 `GET /feed`는 offset·limit으로 페이지를 나눈다. topic은 sea, run, coffee, dog, baseball, sky, dessert, flowers 중 하나다. `GET /search?q=`로 검색한다. |
| 팟 | `GET /pods`는 오늘 성립한 팟이다. 상세 주소는 /pods/YYYY-MM-DD/sea 형식이다. `GET /memories`는 본인이 기여한 지난 날짜 팟도 반환한다. |
| 소셜 | `/me/follows`, `/me/blocks`, `/me/saved`, `/notifications`와 사진별 like, save, comments, reports. 신고 사유는 privacy, spam, inappropriate다. |
| 오류 | 401 사용자 인증 오류, 403 검수 권한 오류, 404 해당 사용자가 볼 수 없는 대상, 409 중복 ID 또는 만료 버전, 413 용량 초과, 422 형식·주제·입력 오류. |

## 테스트와 배포 경계

```sh
.venv/bin/python -m unittest -v test_api
# NOW_TEST_PG에 전용 테스트 PostgreSQL 주소를 넣은 경우에만 실행
.venv/bin/python -m unittest -v test_postgres
```

PostgreSQL은 `postgresql+psycopg://...` 형식의 DATABASE_URL을 사용한다. 테스트는 NOW_TEST_PG에서 임의 이름의 전용 스키마에 schema.sql을 적용한 뒤 해당 테스트 스키마만 정리한다. 로컬 SQLAlchemy 모델에서 `python db.py > schema.sql`로 새 DB용 DDL을 다시 생성할 수 있다.

운영 전에는 데모 토큰을 폐기하고 OIDC 사용자 공급과 검수자별 권한·감사 이력, 업로드 게이트웨이의 본문 제한, 격리 저장소, 백그라운드 심사 워커, 신고 처리 UI, APNs, 보존·삭제 정책을 붙인다. 현재 테스트 서버는 루프백 전용이며 일반 사진 자동 판정, 외부 푸시, 영상 업로드를 하지 않는다. 대량 피드는 현재의 메모리 집계를 SQL 집계·커서 기반 페이지로 교체한다.
