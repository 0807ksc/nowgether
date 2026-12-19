# Nowgether 데이터베이스 설계

## 실행판 · 13개 테이블

[DDL](../api/schema.sql)과 [SQLAlchemy 모델](../api/db.py)이 현재 실행 기준이다. 아래 두 번째 절부터는 대규모 운영 전환안이며 두 스키마를 한 DB에 함께 적용하지 않는다.

| 테이블 | 키와 역할 |
| --- | --- |
| users | id, 유일한 handle과 token_hash. 데모 사용자 토큰의 해시만 저장 |
| publication_preferences | user_id PK/FK, timing은 계정의 다음 촬영 기본값. 미설정은 30m |
| follows | user_id와 target 복합 PK. favorite으로 우선 표시와 알림 설정 |
| blocks | 방향성 복합 PK. 조회 시 양방향 차단 |
| topics | code PK, label 유일. 대표 경험 분류 사전 |
| photos | id PK, owner와 capture_id 유일. 촬영·게시·수정 버전·KST 일자와 대표 경험을 보관 |
| assets | photo_id PK/FK. 원본 대신 EXIF를 제거한 JPEG만 저장 |
| reviews | id PK, photo_id와 revision마다 판정·주제·신뢰도·검수 시각 기록 |
| likes / saved | 각각 user_id와 photo_id 복합 PK로 반복 요청을 한 건으로 유지 |
| comments | id PK, 사진 및 작성자 FK, 200자 본문 |
| reports | user_id와 photo_id 복합 PK, 신고 이유 보존 및 개인 화면 제외 |
| notifications | id PK, 수신자와 사진 유일. 공개 처리와 같은 트랜잭션으로 생성 |

`photos.timing`은 사진별 발행 방식이다. 서버 접수 기준 `eligible`을 저장한다. 즉시는 접수 시각, 지연은 10·30·60분 뒤다. 수동(manual)과 작성자 보류(paused)는 시간 조건 평가에서 제외하고 소유자 API의 eligible을 null로 표시한다. 심사 보류(held)는 별도 상태다. 발행 버튼은 timing을 immediate로 바꾸고 eligible을 갱신한다. status가 approved인 행만 공개 전환할 수 있다.

현재 팟과 앨범은 조회 시 계산한다. 접근 가능한 public 행을 day와 topic으로 나눠 서로 다른 owner가 세 명 이상일 때만 묶음을 반환한다. 삭제·차단 후 오래된 참여 수를 읽지 않도록 팟 캐시를 두지 않았다. 시간은 Unix 초, day는 한국 날짜다. 상태 전이는 pending → approved → public이며 held는 재검수 가능, blocked는 공개 차단, deleted는 최종 상태다. 수정하면 revision을 높이고 pending으로 돌아간다. 원본 바이트나 정확한 GPS는 기록하지 않는다.

## 운영 확장 설계

PostgreSQL 초안이다. 시간은 `timestamptz`, 식별자는 UUID를 기본으로 쓴다. `experience_date`는 검증한 촬영 시간의 한국 표준시 날짜다. 앱의 비공개 원본·오프라인 촬영 상태는 SQLite와 앱 파일에 보관한다. 서버에는 공개 후보와, 이후 비공개 동기화를 도입할 경우 동의한 사진만 등록한다.

## 관계도

```mermaid
erDiagram
  users ||--|| user_preferences : selects
  users ||--o{ privacy_consents : records
  users ||--o{ photos : owns
  photos ||--o{ photo_assets : stores
  photos ||--o{ photo_metadata_runs : generates
  photos ||--o{ photo_publication_requests : requests
  photo_assets ||--o{ moderation_runs : checks
  photo_publication_requests ||--o{ moderation_runs : evaluates
  experiences ||--o{ pods : groups
  pods ||--o{ pod_photos : contains
  photos ||--o{ pod_photos : contributes
  pods ||--o| albums : closes_into
  users ||--o{ posts : writes
  posts ||--o{ post_photos : attaches
  photos ||--o{ post_photos : attaches
  posts ||--o{ comments : receives
```

## MVP · 계정, 촬영, AI, 공개

| 테이블 | 주요 컬럼 | 키와 규칙 |
| --- | --- | --- |
| `users` | `id, auth_issuer, auth_subject, handle, display_name, status, created_at, deleted_at` | PK `id`. 인증 제공자의 발급자·식별자 조합 유일. 사용자 핸들은 대소문자를 정규화해 유일. |
| `user_preferences` | `user_id, camera_notice_seen_at, active_consent_id, updated_at` | PK/FK `user_id`. 카메라 전체 공개 안내를 확인한 시각을 기록한다. 활성 동의는 같은 계정의 기록이어야 한다. |
| `privacy_consents` | `id, user_id, scope, decision, policy_version, recorded_at` | 촬영 전 안내와 사진 공개 요청이 참조하는 동의 이력. 사용자·범위·시각으로 조회. 계정 설정 갱신과 같은 트랜잭션에 기록한다. |
| `photos` | `id, owner_id, client_capture_id, captured_at, received_at, experience_date, capture_consent_id, content_revision, deleted_at` | `UNIQUE(owner_id, client_capture_id)`로 재시도 중복 방지. `(owner_id, captured_at DESC, id DESC)` 인덱스로 내 사진 페이지 이동. 기기 촬영 시각이 비정상인 경우 접수 시각 사용. |
| `photo_assets` | `id, photo_id, kind, revision, object_key, sha256, mime_type, byte_size, width, height, created_at, removed_at` | `kind`는 `staging`, `public_derivative`, 추후 `private_original`. `UNIQUE(photo_id,kind,revision)`, 오브젝트 키 유일. 원본과 공개용 사본 경로를 구분하고 버킷 공개 차단. |
| `photo_metadata_runs` | `id, photo_id, source, purpose, model_id, model_version, prompt_version, input_revision, output_json, status, created_at` | 기기 생성 결과와 서버 경험 분류 이력을 보관. `source`는 `device`, `server` 등. 기기의 제목·상태·태그는 최종 공개 승인 신호로 사용하지 않는다. 모델 실행에 실패해도 사진 기록을 유지한다. |
| `photo_metadata` | `photo_id, title, summary, generated_run_id, edited_by_user_at, updated_at` | 사진별 현재 제목과 설명. 사용자 수정 후 모델 재실행은 제안 이력에만 기록한다. 서버로 전송하지 않은 메타데이터는 기기 저장소에 남는다. |
| `tags` / `photo_tags` | `tags(id, normalized_label, display_label)` / `photo_tags(photo_id,tag_id,origin,position)` | 정규화 태그 유일. 연결 PK `(photo_id,tag_id)`. 사진별 표시 순서 인덱스, 태그 필터 조회용 역방향 인덱스. |
| `photo_publication_requests` | `id, photo_id, consent_id, content_revision, approved_asset_id, status, timing, requested_at, eligible_after, effective_decision_at, reason_code` | 상태는 `pending`, `review`, `approved`, `blocked`, `revoked`. 사진당 진행·승인 상태의 요청은 부분 유일 인덱스로 한 건. `eligible_after`는 즉시 또는 서버 수신 후 10·30·60분이며 수동·보류 중에는 비워 둔다. |
| `moderation_runs` | `id, publication_request_id, asset_id, provider, model_version, policy_version, signals_json, suggested_decision, started_at, finished_at, job_key` | `job_key` 유일. 안전·얼굴 검출·OCR의 사유 코드와 점수 저장. 주소나 전화번호 원문, 전체 OCR 결과, 이미지 바이트는 업무 로그에 남기지 않는다. |
| `moderation_reviews` | `id, request_id, run_id, reviewer_id, decision, reason_code, reviewed_at` | 운영자 검수와 재심은 추가 행으로 기록한다. 확정 판정과 요청 상태는 서버가 같은 트랜잭션에서 갱신한다. 운영자 화면은 역할을 검사한다. |
| `outbox_events` | `id, event_type, aggregate_id, event_key, payload_json, available_at, sent_at, attempts` | 도메인 변경과 함께 저장. `event_key` 유일, 미전송 이벤트의 `(available_at,id)` 부분 인덱스. 큐가 같은 메시지를 재전송해도 동일 작업 키로 처리한다. |

## MVP · 경험, 팟, 추억

| 테이블 | 주요 컬럼 | 키와 규칙 |
| --- | --- | --- |
| `experiences` | `id, slug, display_name, status` | `slug` 유일. 바다, 러닝, 카페 등 경험 범주를 등록한다. 지역 없이 같은 날의 경험을 연결한다. |
| `photo_experiences` | `photo_id, experience_id, source_run_id, score, status, classified_at` | PK `(photo_id,experience_id)`. 서버 분류 이력과 채택한 경험을 추적한다. 사진별 현재 묶음에 채택된 경험은 1차에서 하나. |
| `pods` | `id, experience_id, experience_date, title, state, min_distinct_owners, opened_at, closed_at` | `UNIQUE(experience_id,experience_date)`. `collecting`, `open`, `closed`는 수명 주기. 공개 여부는 요청·자산 상태와 유효 참여자 수로 확인한다. |
| `pod_photos` | `pod_id, photo_id, publication_request_id, joined_at, removed_at` | PK `(pod_id,photo_id,publication_request_id)`. 활성 참여의 `photo_id`는 부분 유일. 같은 계정의 사진 여러 장은 인원 집계에서 한 번만 센다. |
| `albums` | `id, pod_id, title, completed_at` | `pod_id` 유일. 마감된 팟의 앨범 표시 정보. 앨범 사진을 따로 복제하지 않고 현재 유효한 팟 사진을 조회한다. |

**공개 판정** — 공개 요청이 승인 상태이고 현재 사진 리비전과 승인된 사본이 일치하며, 최소 지연이 지났고 사진이 삭제되지 않은 경우에만 유효 참여로 센다. 서술형 제목·상태·태그를 공개할 때에도 해당 버전에 공개 정책을 적용한다. 발견·팟·추억과 미디어 읽기에서 같은 규칙을 적용한다.

**상태 변경** — 사진 등록과 큐 발행용 이벤트를 한 트랜잭션에 넣는다. 워커가 모델 호출을 마치면 적용 시점에 동의, 요청 상태, 입력 리비전을 다시 확인한다. 공개 철회·삭제는 공개 요청을 종료하고 참여를 제외하는 DB 변경을 먼저 커밋한 뒤 저장소 정리를 큐에 넣는다. 팟과 앨범 공개 여부는 유효 참여자가 기준에 못 미치면 같은 조회 경로에서 내려간다. 일정이 지나 대기 처리가 종료된 팟의 앨범 생성은 `pod_id` 유일 제약으로 재시도에 안전하다.

## MVP · 피드와 관계

| 기능 | 테이블과 주요 컬럼 | 관계·정책 |
| --- | --- | --- |
| 프로필 | `user_profiles(user_id, bio, avatar_asset_id, updated_at)` | 1:1. 아바타는 프로필용 미디어로 검수한다. |
| 팔로우 | `follows(follower_id, followee_id, created_at)` | 방향성 있는 복합 PK. 역방향 조회 인덱스. 자기 팔로우 방지. |
| 즐겨찾기 | `follows`에 `favorite_at, notify_new_now` 추가 | 구독자가 우선 노출과 알림을 관리한다. 계정 간 열람 권한에는 영향이 없다. |
| 차단 | `user_blocks(blocker_id, blocked_id, created_at)` | 복합 PK. 양방향 노출 정책을 게시글·팟·댓글·알림의 조회에서 검사한다. |
| 게시물과 피드 | `posts(id, author_id, audience, body, created_at, deleted_at)`, `post_photos(post_id, photo_id, position)` | 공개 범위는 public만 허용한다. 팟 참여와 무관하게 승인된 공개 사진 한 장을 게시한다. `(author_id,created_at DESC,id DESC)` 인덱스. 사진당 게시물 한 건을 보장하고 심사 통과 사본만 연결한다. 팟에서 쓴 공개본을 다른 경로로 우회하여 읽을 수 없도록 한다. |
| 댓글과 답글 | `comments(id, post_id, pod_id, author_id, parent_comment_id, body, created_at, deleted_at)` | 게시물·팟 중 대상 하나만 FK로 지정. 부모와 대상은 일치해야 한다. 대상 접근 검사 후 작성·조회한다. |
| 저장 | `saved_posts(user_id, post_id, saved_at)` | 사용자와 게시물 조합 유일. 삭제되거나 접근할 수 없는 게시물은 목록에서 제외한다. |
| 공감 | `reactions(id, user_id, post_id, pod_id, kind, created_at)` | 대상 하나만 지정. 사용자·대상·공감 유형 중복을 부분 유일 인덱스로 방지. |
| 신고·이의제기 | `reports(id, reporter_id, photo_id, post_id, comment_id, reason, status, created_at)`, `publication_appeals(id, request_id, applicant_id, status, resolved_at)` | 신고 대상 하나만 지정하고 대상별 FK 사용. 이의제기 운영 결과는 검수 이력에 연결. 사진 신고와 이의제기는 공개 파일럿 운영에서 먼저 연결한다. |
| 알림 | `notifications(id, recipient_id, kind, source_event_id, created_at, read_at)` | 수신자·이벤트·알림 유형 유일. 읽기 전에도 대상 공개 권한을 확인한다. |

Now의 공개 조건은 안전 승인, 유효한 게시 요청, 발행 조건 충족, 미삭제다. 팟 구성원 수와 경험 분류는 팟 표시에만 적용한다. 팟이 내려가도 공개 조건을 만족하는 다른 사진은 개별 피드에서 계속 볼 수 있다.

## 마이그레이션과 검수

- 순서는 **계정·동의 → 사진·자산·메타데이터 → 공개 요청·심사·큐 → 기본 SNS → 경험·팟·앨범**다. 첫 세 단계에서 이미지 읽기 권한과 철회 작업을 함께 만든다.
- 필수 검수 사례에는 동일 촬영 재등록, 다른 사용자 원본 접근, 동시 포스팅, 모델 작업 중 공개 취소, 파일 리비전 변경 후 기존 승인 무효화, 세 번째 참여자 철회 시 팟·앨범·이미지 접근 차단, 날짜 경계와 재실행을 포함한다.
- 사진 삭제 시 실제 객체 삭제는 재시도 가능하게 처리한다. 삭제 상태만 숨겨 두는 기간과 백업 포함 보존 기간은 출시 전에 운영 정책으로 확정한다.

[기술·인프라 가이드](architecture.md) · [화면 스토리보드](storyboard.md)
