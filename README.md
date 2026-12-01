# Mặc Ổn Không? — AI virtual try-on (MVP)

Pick a top from the catalog, take or upload a photo of yourself, and see an AI image of you wearing it.

- **Mobile app**: Flutter, at the repository root (`lib/`, `test/`). UI text is Vietnamese.
- **Backend**: Spring Boot 4 + PostgreSQL, in `backend/`.
- **AI**: [FASHN Virtual Try-On v1.6](https://docs.fashn.ai/api-reference/tryon-v1-6), with a free `mock` mode that is the default.

## Run it

Requirements: Flutter 3.47+, JDK 25, Docker.

```bash
# 1. Database (PostgreSQL on host port 5433)
cd backend && docker compose up -d

# 2. Backend on http://localhost:8080, mock mode
./mvnw spring-boot:run

# 3. App (from the repository root)
flutter run
```

The app talks to `http://10.0.2.2:8080` on the Android emulator and `http://localhost:8080` elsewhere.
On a real phone, pass your computer's LAN address:

```bash
flutter run --dart-define=API_BASE_URL=http://192.168.1.10:8080
```

Demo flow: catalog → garment detail ("Chi tiết áo") → "Thử áo này" → photo guide (first time only) → take/choose
a photo → confirm → "Thử áo này" → result (rate it "Ổn" / "Không ổn", "So sánh" before/after) → "Thử áo khác"
(the photo is kept for the next garment). The account icon opens "Tài khoản": change password, log out, delete account.

## Try-on modes

| `TRYON_PROVIDER` | What happens | Cost |
|---|---|---|
| `mock` (default) | Same job pipeline; the result is your photo with the garment pasted in a corner and a "Kết quả minh họa" label | Free |
| `fashn` | Calls FASHN `tryon-v1.6` with `category: "tops"`, `num_samples: 1` | 1 credit per successful image |

```bash
TRYON_PROVIDER=fashn FASHN_API_KEY=fa-... ./mvnw spring-boot:run
```

The key is read only by the backend. **The real FASHN API has not been called yet** — the integration is
tested against a local fake of the API (`FashnProviderTest`). Do a paid run only when the team decides to.

The nine catalog images in `backend/src/main/resources/static/garments/` are drawn placeholders. They are fine
for mock mode; replace them with real product photos (same file names) before a FASHN run, or results will be poor.

To hide a garment: `UPDATE garments SET active = false WHERE id = ...;`

Each garment has a `description` and `material`. On a database created before these columns existed,
`ddl-auto=update` adds them as `NULL`; on the next start the seed runner fills them for the nine seeded garments
(matched by image file). Any other garment without text shows "Chưa có mô tả" / "đang cập nhật" in the app.

## API

All errors use one shape; the app maps `code` to a Vietnamese message (`lib/common.dart`):

```json
{ "code": "EMAIL_TAKEN", "message": "EMAIL_TAKEN", "fields": { "email": "EMAIL_TAKEN" } }
```

| Endpoint | Auth | Notes |
|---|---|---|
| `POST /api/auth/register`, `POST /api/auth/login` | – | Body `{email, password}` → `{token, email, expiresAt}` |
| `POST /api/auth/logout` | Bearer | Revokes the token |
| `POST /api/auth/change-password` | Bearer | Body `{currentPassword, newPassword}` → `204`. Wrong current password: `403 CURRENT_PASSWORD_WRONG`; new password outside 8–128: `400 VALIDATION_FAILED` with `fields.newPassword`. Revokes every other session of the user; the calling one stays valid |
| `DELETE /api/auth/account` | Bearer | Body `{password}` → `204`. Wrong password: `403 CURRENT_PASSWORD_WRONG`. Deletes the user, all sessions, all try-ons (running ones included) and their files |
| `GET /api/garments?category=TSHIRT\|SHIRT\|POLO` | – | Active garments only; each with `description` and `material` (may be `null`) |
| `POST /api/try-ons` | Bearer | Multipart `personImage` + `garmentId`, header `Idempotency-Key` → `202` with `jobId` |
| `GET /api/try-ons/{jobId}` | Bearer, owner | `QUEUED`, `PROCESSING`, `COMPLETED` (+ `resultUrl`) or `FAILED` (+ `errorCode`); `rating` is `OK`, `NOT_OK` or `null` |
| `PUT /api/try-ons/{jobId}/rating` | Bearer, owner | Body `{rating: "OK" \| "NOT_OK" \| null}` (`null` clears) → the job. Not completed: `409 JOB_NOT_COMPLETED`; other value: `400 RATING_INVALID` |
| `GET /api/try-ons/{jobId}/result` | Bearer, owner | The result JPEG |
| `GET /api/try-ons` | Bearer | The caller's history, newest first |
| `DELETE /api/try-ons/{jobId}` | Bearer, owner | Finished jobs only; also deletes the result image |

Someone else's job answers `404 JOB_NOT_FOUND`, the same as a job that does not exist (read, result, rating, delete).
A wrong password on change-password or account deletion is `403`, not `401`, so the app does not treat it as an
expired session.

Sessions are opaque random tokens; the server stores only their SHA-256 hash, and the app keeps the token in
the platform secure storage. Emails are trimmed and lower-cased before the database unique constraint applies.
Passwords are hashed with PBKDF2.

### Duplicate protection

`Idempotency-Key` is scoped to the account and bound to the request content (hash of the uploaded bytes + garment id).

- Same key, same content → the existing job is returned (`202`, same `jobId`). The app reuses its key for double
  taps and for resends after a timeout.
- Same key, different photo or garment → `409 IDEMPOTENCY_KEY_REUSED`.
- The app generates a new key when the photo or garment changes, or after a job fails.

FASHN has no idempotency key of its own, so the backend sends the paid request exactly once per job. If the
connection breaks before FASHN answers, the job fails with `PROVIDER_UNCERTAIN` and is **not** resent; the user
chooses whether to try again. A job that exceeds `app.job-timeout` fails with `PROVIDER_TIMEOUT` (FASHN may still
finish and bill that prediction).

### Limits

Configured in `backend/src/main/resources/application.properties` and mirrored in `lib/validators.dart`.
All limits are inclusive.

| Limit | Value | Error code outside the limit |
|---|---|---|
| Password length (register, change password) | 8–128 characters | `PASSWORD_TOO_SHORT`, `PASSWORD_TOO_LONG` |
| Email length | up to 254 characters | `EMAIL_INVALID` |
| Photo file size (`app.max-upload-bytes`) | up to 10 MB (10 485 760 bytes) | `IMAGE_TOO_LARGE` |
| Photo shorter side (`app.min-image-side`) | at least 256 px | `IMAGE_TOO_SMALL` |
| Photo longer side (`app.max-image-side`) | up to 6000 px | `IMAGE_DIMENSIONS_TOO_LARGE` |
| Photo format | JPEG or PNG, detected from content | `IMAGE_FORMAT_UNSUPPORTED`, `HEIC_NOT_SUPPORTED`, `IMAGE_CORRUPT`, `IMAGE_EMPTY` |
| Session lifetime (`app.session-ttl`) | 7 days | `UNAUTHENTICATED` |
| Job timeout (`app.job-timeout`) | 120 s | job `FAILED` with `PROVIDER_TIMEOUT` |

HEIC: the app asks the image picker to resize, which re-encodes camera and gallery photos to JPEG. A HEIC file
that still reaches the backend is rejected with a message listing the supported formats.

The backend re-encodes every accepted photo as an upright JPEG (EXIF rotation applied, longer side at most
1536 px). This also strips EXIF metadata such as GPS.

### Image retention

- **Person photo**: stored in `data/uploads/` only while its job is processing, and deleted as soon as the job
  completes or fails. A sweep every minute removes anything older than `app.upload-retention` (1 hour) as a backstop.
- **Result image**: kept in `data/results/` until the owner deletes the try-on or the account.
- **Account deletion** removes the user row, every session, every try-on and its result and upload files at once.
  A job still running at that moment loses its row; when the worker finishes, its status update matches nothing and
  it deletes the result it wrote. A provider call already in flight still completes (in `fashn` mode it is billed).
- **In the app**: the person photo stays in memory only (to show "before" in "So sánh") and is gone when the app is
  closed, so comparing is unavailable for jobs reopened later from history. The photo guide shown before the first
  photo states this policy; keep its text (`GuideScreen` in `lib/screens/photo.dart`) in sync with this section.
- Jobs left `QUEUED`/`PROCESSING` by a restart are marked `FAILED` (`INTERRUPTED`) by the same sweep, about a
  minute after the job timeout.
- Images, tokens and API keys are never written to logs.

## Tests

```bash
cd backend && ./mvnw test   # 27 tests, H2 in-memory, no network
flutter test                # 21 tests
```

| Area | Where |
|---|---|
| Ownership: read, result, delete, rating by another account; expired session; logout | `ApiTest` |
| Change password: wrong current, new password 7/8/128/129, other sessions revoked, new password logs in | `ApiTest` |
| Delete account: wrong password, user/jobs/files gone, token rejected, running job cleaned up after the worker finishes | `ApiTest` |
| Rating: set, change, clear, invalid value, running and failed jobs rejected; garment `description`/`material` and back-fill of old rows | `ApiTest` |
| Invalid uploads: empty, mislabelled, HEIC, corrupt, oversize, too small; missing/unknown/hidden garment; missing reference image | `ApiTest`, `ImageCheckTest` |
| Limits just below / at / just above: password, file size, both image dimensions | `ApiTest`, `ImageCheckTest`, `test/validators_test.dart` |
| Duplicates: same key replay, key reuse with other photo or garment, four concurrent submits, storage failure mid-create | `ApiTest` |
| Provider: timeout with cleanup and no auto-retry, error codes, out of credits, dropped connection sent once, malformed responses | `ApiTest`, `FashnProviderTest` |
| EXIF rotation, PNG input, downscaling | `ImageCheckTest` |
| App flow with a fake server: login mid-flow, expired session, double tap, failed job retry, offline submit and polling, hidden garment, history reopen and delete | `test/flow_test.dart` |
| App flow: garment detail (with and without text) → try-on, photo guide shown once and remembered, rating + history filter, change password, delete account, compare with/without the original | `test/flow_test.dart` |

### Manual checklist (needs a phone or emulator — not yet done)

- [ ] Camera: take a photo, retake, deny the camera permission and read the message
- [ ] Gallery: choose a photo, cancel the picker, choose a HEIC photo on an iPhone, a portrait photo with EXIF rotation
- [ ] Leave the app while a job is processing, come back through "Lịch sử thử đồ"
- [ ] "Thử áo khác" keeps the photo; "Đổi ảnh" from the catalog banner replaces it
- [ ] Save the result; deny the photo permission and read the message
- [ ] Turn on airplane mode on the processing screen, then turn it off
- [ ] Garment detail: long description scrolls, image fits on a small phone
- [ ] Photo guide appears before the first camera/gallery pick only, also after an app restart; "?" reopens it
- [ ] Rate a result, change it, clear it; filter history by "Ổn" / "Không ổn"
- [ ] "So sánh": drag on the image and the slider; after restarting the app the button is disabled with the note
- [ ] Change password on one device, check that a second signed-in device is logged out
- [ ] Delete the account while a try-on is processing; check `data/results/` and `data/uploads/` afterwards

## Known simplifications

- Hibernate manages the schema (`ddl-auto=update`); add Flyway migrations before the schema needs careful changes.
- CORS is open and Android allows cleartext HTTP so local development works; tighten both before any public deployment.
- Jobs are processed in memory by one backend instance (4 at a time). Running several instances needs a shared queue.
- History thumbnails download the full result image.
- No login rate limiting.
