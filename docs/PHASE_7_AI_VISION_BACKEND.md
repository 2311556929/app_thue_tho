# Phase 7 — AI Vision quét tem thông số (Backend)

> Trạng thái: đã triển khai và kiểm thử bằng Gemini giả (`tests/e2e/harness.js`). **Chưa gọi Gemini thật.**
> Hợp đồng API bên dưới là **bản cuối** (v1.1). Các chỗ khác hợp đồng v1 trong prompt được đánh dấu **[Khác v1]**,
> cần cập nhật vào prompt Admin (PROMPT 2) và App (PROMPT 3).

## 1. Tổng quan

Khách và thợ chụp **tem thông số** (nameplate) trên thiết bị. Server gọi Gemini với prompt cố định, kiểm chứng
kết quả bằng luật xác định (`specValidator`), lưu ảnh làm bằng chứng, so tem khách với tem thợ quét tại chỗ và
phát tín hiệu chống gian lận cho Admin.

| Thành phần | File |
|---|---|
| Luồng quét / gắn đơn / xác nhận / xem tem của đơn | `src/modules/vision/nameplateScanService.js` |
| So sánh khách ↔ thợ (thuần logic) | `src/modules/vision/nameplateCompare.js` |
| Hạn mức gọi Gemini theo ngày | `src/modules/vision/visionQuota.js` |
| API Admin (danh sách, chi tiết, duyệt, thống kê) | `src/modules/vision/visionAdmin.js`, `src/routes/adminVision.js` |
| Prompt Gemini + kết quả thô để cache | `src/services/visionService.js` |
| Kiểm chứng kết quả AI và trường nhập tay | `src/services/fraud/specValidator.js` |
| Route app | `src/routes/vision.js`, `src/routes/jobs.js` (`/:id/nameplates`), `src/routes/assets.js` |

Collection Firestore (đều **chỉ server**, `allow read, write: if false`):

| Collection | Nội dung |
|---|---|
| `nameplate_scans` (đã có) | Lần quét **thành công**: kết quả AI, `aiRaw` (cache), độ tin cậy từng trường, ảnh, xác nhận của người quét, duyệt của Admin, so sánh |
| `vision_scan_events` (mới) | **Mọi** lần gọi tới Gemini hoặc cache: `outcome` = `success` / `not_nameplate` / `unreadable` / `unavailable` / `quota_exceeded`, dùng cho thống kê |
| `vision_quota` (mới) | Bộ đếm `{uid}_{YYYY-MM-DD}` (giờ Việt Nam) |
| `fraud_signals` (đã có) | Thêm `NAMEPLATE_MISMATCH`, `NAMEPLATE_SERIAL_REUSED`, `NAMEPLATE_FRAUD` |

Ảnh tem lưu ở Mongo `ImageAsset`, thư mục `nameplates` (UNLISTED: link có token, cùng với ACL). Ảnh được xoay đúng chiều,
thu nhỏ còn cạnh dài ≤ 1600px, lưu JPEG và **không watermark** để chữ trên tem rõ khi Admin xem lại.
Gemini nhận **ảnh gốc** (≤ 4MB).

## 2. Luồng

### 2.1 Khách hàng
1. **Đặt đơn:** `POST /api/vision/nameplate` với `purpose: customer_job`, `jobId: null`. Nhận `scanId`, `nameplate` và `lowConfidenceFields` (app tô vàng các trường này để khách kiểm).
2. Khách sửa và xác nhận: `POST /api/vision/nameplate/:scanId/confirm` `{ fields }`. Server lưu `corrections` để đo độ chính xác AI.
3. Tạo đơn, rồi gắn tem: `POST /api/vision/nameplate/attach` `{ scanId, jobId }`. Đơn nhận **bản đã xác nhận**.
   Cũng có thể quét khi đã có đơn (`jobId` = đơn của chính khách), tem được gắn ngay.
4. **Thiết bị của tôi:** `purpose: customer_asset`, rồi `POST /api/assets` với `nameplateScanId`. `model`, `serialNumber`, `specs` và `brand`
   được điền từ tem; giá trị khách nhập được ưu tiên hơn giá trị trên tem.

### 2.2 Thợ
1. Danh sách đơn chờ (`GET /api/jobs/pending`) chỉ có `nameplateSummary`, **không có serial và không có ảnh**.
2. Sau check-in: `POST /api/vision/nameplate` với `purpose: technician_onsite`, `source: camera`, `capturedAt` và GPS.
   Server kiểm như ảnh SOP: đúng thợ, đơn đang ở nhà khách (`ARRIVED_INSPECTING` → `COMPLETED_PENDING_CONFIRM`),
   chụp trong vòng 10 phút, không ở tương lai (cho lệch giờ ≤ 2 phút), GPS trong geofence của đơn (tính cả `geofenceRadiusM` do Admin nới),
   không dùng vị trí giả, sai số GPS ≤ ngưỡng `maxGpsAccuracyM`.
3. Phản hồi có `comparison` với tem khách. Nếu kết quả là `PARTIAL` / `MISMATCH`: server ghi tín hiệu `NAMEPLATE_MISMATCH`, và khi thợ xác nhận
   (`/confirm`) thì **bắt buộc** gửi `mismatchReason`.

### 2.3 Thứ tự kiểm khi quét (rẻ trước, tốn tiền sau)
1. `purpose` và quyền với đơn.
2. Ảnh: base64 hợp lệ, ≤ 4MB, là JPEG/PNG/WebP thật (kiểm magic bytes), giải mã được, không trống.
3. Điều kiện chụp tại chỗ (chỉ áp dụng cho `technician_onsite`).
4. Cache: cùng sha256 ảnh **và** cùng người quét, trong 30 ngày. Nếu trúng cache: không gọi Gemini, không tính hạn mức, nhưng vẫn kiểm chứng lại theo loại
   thiết bị của đơn mới. Mỗi lần trúng cache tạo một scan mới (`cached: true`, `cachedFromScanId`) để gắn được vào đơn mới.
5. Hạn mức/ngày, rồi gọi Gemini (timeout `VISION_TIMEOUT_MS`), rồi `specValidator`. Nếu Gemini lỗi hoặc quá thời gian: **hoàn lại lượt**, trả 503.
6. Xử lý kết quả:
   - `NOT_NAMEPLATE`: không lưu ảnh.
   - `UNREADABLE`: lưu ảnh, không tạo scan.
   - Thành công: lưu ảnh, tạo scan, gắn đơn (dấu vân ảnh, `jobs.nameplate` hoặc `jobs.providerNameplate`), so sánh, kiểm serial trùng.

### 2.4 App bản cũ (không gửi `purpose`)
- Khách: coi như `customer_job`.
- Thợ của đơn: quét phía thợ như trước (ghi `providerNameplate`), **không kiểm GPS/thời điểm/ảnh trống** vì app cũ không gửi
  các trường này. Scan được lưu với `legacyRequest: true`, `captureVerified: false`, và Admin thấy hai cờ này trong chi tiết.
- Phản hồi giữ đủ các trường cũ `success, scanId, serialMatch, nameplate, warnings, needsManualReview, imageHash`.

## 3. Hợp đồng API AI Vision v1.1 (bản cuối)

Lỗi luôn có dạng `{ code, message, requestId, details? }` (qua `HttpError` và `errorHandler`). Riêng `/nameplate/attach` trả
`{ code, message, details? }` (không có `requestId`) để giữ cách gọi trực tiếp của test cũ.

### 3.1 `POST /api/vision/nameplate` — khách hoặc thợ (Firebase ID token)
Body (cho phép thêm trường lạ, vì app cũ có thể gửi `mimeType`):
```json
{
  "imageBase64": "...",
  "purpose": "customer_job | customer_asset | technician_onsite",
  "jobId": "string | null",
  "source": "camera | gallery",
  "capturedAt": 1764730000000,
  "latitude": 10.7769, "longitude": 106.7009, "accuracy": 12, "isMocked": false
}
```
- `customer_asset`: bỏ qua `jobId`. `customer_*`: tài khoản thợ gọi thì nhận `403 NOT_JOB_PARTY`.
- `technician_onsite`: bắt buộc có `jobId` (thiếu thì `400 JOB_ID_REQUIRED`).

Phản hồi 200 (ví dụ thật lấy từ harness, thợ quét lệch serial):
```json
{
  "success": true, "scanId": "auto_32", "reason": null,
  "nameplate": { "brand": "Sharp", "model": "SJ-X201E", "serialNumber": "SN-OTHER-9", "powerW": 150, "voltageV": 220,
                 "manufactureYear": 2021, "deviceType": "Sửa tủ lạnh", "confidence": 0.9 },
  "lowConfidenceFields": [], "warnings": [], "needsManualReview": false,
  "imageUrl": "https://<host>/api/images/<id>?t=<token>", "cached": false,
  "comparison": { "serial": "MISMATCH", "brand": "MATCH", "model": "MATCH", "deviceType": "MATCH",
                  "overall": "MISMATCH", "mismatchedFields": ["serial"] },
  "serialMatch": false, "imageHash": "ca533aa9…"
}
```
- **[Khác v1]** `deviceType` là **nhãn tiếng Việt** đang dùng trong toàn hệ thống: `Sửa điều hòa`, `Vệ sinh máy lạnh`,
  `Sửa tủ lạnh`, `Sửa máy giặt`, `Sửa TV`, `Sửa điện`, `Sửa nước`, `Khác`. Không dùng `air_conditioner`.
- **[Khác v1]** `comparison` có thêm `mismatchedFields` (mảng tên trường lệch: `serial`, `brand`, `model`, `deviceType`).
- `success=false` vẫn trả 200, với `reason`:
  - `NOT_NAMEPLATE`: `imageUrl: null`, `scanId: null`.
  - `UNREADABLE`: ảnh mờ, lóa, không đọc được chữ, hoặc Gemini trả JSON hỏng. Có `imageUrl`, `scanId: null`.
- `lowConfidenceFields`: các trường có độ tin cậy riêng < 0.6, hoặc bị `specValidator` cảnh báo. Thứ tự cố định: brand, model,
  serialNumber, powerW, voltageV, manufactureYear, deviceType.
- `comparison` chỉ có khi **thợ** quét và đơn đã có tem khách. Quy tắc tính `overall`:
  - `MISMATCH`: lệch serial hoặc model.
  - `PARTIAL`: chỉ lệch hãng hoặc loại thiết bị.
  - `MATCH`: không lệch trường nào và so được ít nhất 1 trường.
  - `UNKNOWN`: không so được trường nào.

  Trước khi so, giá trị được chuẩn hóa: bỏ khoảng trắng, `- _ . / \`, bỏ dấu, không phân biệt hoa/thường. Model khớp theo tiền tố khi một bên bị cắt, với phần chung
  ≥ 4 ký tự. `Khác` coi như chưa biết; `Sửa điều hòa` và `Vệ sinh máy lạnh` coi là cùng một máy.
- `serialMatch` = `true` / `false` / `null`, lấy theo `comparison.serial`.

### 3.2 `POST /api/vision/nameplate/:scanId/confirm` — chỉ người đã quét
```json
{ "fields": { "brand": "...", "model": "...", "serialNumber": "...", "powerW": 1050, "voltageV": 220, "manufactureYear": 2022, "deviceType": "Sửa điều hòa" },
  "mismatchReason": "MULTIPLE_DEVICES | CUSTOMER_SCAN_WRONG | DIFFERENT_DEVICE | OTHER", "mismatchNote": "≤ 300 ký tự" }
```
- `fields`: ít nhất 1 trường; chỉ nhận các trường trong schema; `null` nghĩa là xóa giá trị. Miền giá trị hợp lệ: serial 4–40 ký tự (chữ, số, `- / .`),
  điện áp 100–260V, năm từ 1990 đến năm hiện tại + 1, công suất từ trên 0 đến 50.000W, `deviceType` thuộc danh mục ở trên.
- Trả `{ scanId, nameplate, corrections: [{ field, ai, user }], comparison }`. Đổi hoa/thường hoặc định dạng mã
  (`DAIKIN` so với `Daikin`) **không** tính là sửa, nhưng giá trị được lưu đúng như người dùng gõ.
- Nếu scan đã gắn đơn: cập nhật `jobs.nameplate` hoặc `jobs.providerNameplate` (kèm `confirmed: true`) và tính lại `comparison`.
- Thợ xác nhận khi tem lệch (`PARTIAL`/`MISMATCH`) mà thiếu `mismatchReason`, hoặc chọn `OTHER` mà không có ghi chú, thì nhận `422 MISMATCH_REASON_REQUIRED`,
  `details: { comparison, allowed }`. Server kiểm điều này trước khi ghi bất cứ gì.
- Scan đã được Admin duyệt thì nhận `409 VISION_ALREADY_REVIEWED`.

### 3.3 `POST /api/vision/nameplate/attach` `{ scanId, jobId }`
Giữ hành vi cũ, trả `{ success: true, comparison }`. Sửa lỗi cũ: khi thợ gắn, tem được ghi vào `providerNameplate` (trước đây ghi nhầm
vào tem khách). Lần gắn còn cập nhật quyền xem ảnh, tính so sánh và kiểm serial trùng.

### 3.4 `GET /api/jobs/:id/nameplates` — khách của đơn hoặc thợ phụ trách
```json
{ "customer": ScanView|null, "technician": ScanView|null, "comparison": {...}|null }
ScanView = { "scanId", "nameplate", "imageUrl", "scannedAt", "confirmed", "needsManualReview", "reviewStatus" }
```
- `nameplate` lấy theo thứ tự ưu tiên: bản Admin sửa, rồi bản người quét xác nhận, rồi kết quả AI.
- Đơn cũ trước Phase 7 có tem trên đơn nhưng không có scan: `scanId: null`, `imageUrl: null`, `reviewStatus: null`.
- `reviewStatus`: `none` | `pending` | `VERIFIED` | `CORRECTED` | `NOT_NAMEPLATE` | `FRAUD`.

`GET /api/jobs/pending`: mỗi đơn có `nameplateSummary: { deviceType, brand, model, powerW, voltageV } | null`.
**[Khác v1]** Các trường `nameplate`, `providerNameplate`, `nameplateComparison` bị **bỏ** khỏi từng đơn trong danh sách này.

### 3.5 `/api/assets` (khách)
- `POST` và `PUT` nhận thêm `model`, `serialNumber`, `specs: { powerW, voltageV, manufactureYear }` và `nameplateScanId`.
  Scan phải do chính khách quét (`403 NOT_SCAN_OWNER`, `404 NAMEPLATE_SCAN_NOT_FOUND`). Giá trị sai miền nhận `400 INVALID_NAMEPLATE_FIELDS`.
- **Mới:** `GET /api/assets/:id` trả tài sản, các trường trên và `nameplateImageUrl`. Tài sản của người khác trả 404.

### 3.6 Admin (JWT Admin + RBAC)
Quyền: `vision:read` (OPS, SUPPORT), `vision:review` (OPS); SUPERADMIN có tất cả; FINANCE không có quyền nào ở đây.

| Endpoint | Quyền | Ghi chú |
|---|---|---|
| `GET /api/admin/vision/scans?tab=review\|mismatch\|low_confidence\|all&days=30` | `vision:read` | Tối đa 200 dòng, mới nhất trước; `days` tối đa 365; `tab` sai trả `400 INVALID_TAB` |
| `GET /api/admin/vision/scans/:id` | `vision:read` | `imageUrl` là link ký ngắn hạn (`IMAGE_SIGNED_URL_TTL_SEC`), `urlExpiresAt` |
| `POST /api/admin/vision/scans/:id/review` | `vision:review` | `{ decision, note?, fields? }` |
| `GET /api/admin/vision/stats?days=30` | `vision:read` | |

Dòng danh sách: `{ id, scannedAt, purpose, uploaderRole, uploader: { id, name }, jobId, deviceType, brand, model, serialNumber,
confidence, lowConfidenceFields, warnings, needsManualReview, reviewStatus, comparisonOverall, cached }`. Các giá trị `brand`, `model`, ... là bản đang có hiệu lực.

Chi tiết gồm các trường của dòng danh sách, cộng thêm `imageUrl, urlExpiresAt, ai (kèm fieldConfidence), userConfirmed, adminCorrected, corrections,
adminCorrections, mismatchReason, mismatchNote, capture, captureVerified, legacyRequest, job, counterpart, comparison, sameSerialJobs, reviewHistory`.
**[Khác v1]** Thêm các trường `adminCorrections`, `capture`, `captureVerified`, `legacyRequest`.

Duyệt:
- `CORRECTED` cần `fields`, thiếu thì `400 FIELDS_REQUIRED`. Bản sửa được đẩy lên đơn và so sánh được tính lại.
- `FRAUD` cần `note` ≥ 5 ký tự, thiếu thì `400 NOTE_REQUIRED`. Kèm tín hiệu `NAMEPLATE_FRAUD`.
- Duyệt chạy trong transaction; scan đã duyệt rồi thì nhận `409 VISION_ALREADY_REVIEWED`.
- Mỗi lần duyệt ghi `auditLog` với action `vision.review`.
- Trả `{ id, reviewStatus, nameplate, comparison }`.

Thống kê:
```json
{ "days": 30,
  "totals": { "scans", "success", "notNameplate", "unreadable", "unavailable", "cached", "quotaExceeded" },
  "avgConfidence", "manualReviewRate",
  "correctionRateByField": { "brand", "model", "serialNumber", "powerW", "voltageV", "manufactureYear", "deviceType" },
  "mismatchCount", "byDeviceType": [{ "deviceType", "scans", "avgConfidence" }], "topBrands": [{ "brand", "scans" }],
  "daily": [{ "date", "scans", "success" }] }
```
- `totals.scans` đếm các lần đã có kết quả: thành công, không phải tem, không đọc được (kể cả lần trúng cache).
- `correctionRateByField`: tỷ lệ scan đã xác nhận hoặc đã được Admin sửa có sửa trường đó (`null` khi chưa có scan nào được xác nhận).
- `daily` liệt kê đủ mọi ngày (giờ Việt Nam), kể cả ngày bằng 0.

Khác:
- `GET /api/admin/fraud/overview`: `queues.pendingVisionReviews`.
- `GET /api/admin/jobs/:id` và `GET /api/admin/disputes/:jobId`: `nameplates: { customer, technician, comparison }`, ảnh dùng link ký.

### 3.7 Tín hiệu chống gian lận
| Loại | Mức | Khi nào | Đối tượng |
|---|---|---|---|
| `NAMEPLATE_MISMATCH` | HIGH (lệch serial/model), MEDIUM (lệch trường khác) | Tem thợ lệch tem khách. Mỗi đơn 1 tín hiệu, `detail` được cập nhật thêm lý do thợ giải trình | Thợ |
| `NAMEPLATE_SERIAL_REUSED` | HIGH | Serial (đã chuẩn hóa) xuất hiện trong đơn của **khách khác** trong 90 ngày. Khách sửa lại máy của chính mình không tính | Người quét |
| `NAMEPLATE_FRAUD` | HIGH | Admin kết luận `FRAUD` | Người quét |

Engine chấm điểm trước khi giải ngân (`antiFraudRules`) vẫn dùng các luật `nameplate_serial_reused` và `provider_serial_mismatch` như cũ.

## 4. Mã lỗi

| HTTP | code | Khi nào |
|---|---|---|
| 400 | `VALIDATION_ERROR` | Body sai kiểu (Ajv) |
| 400 | `UNSUPPORTED_IMAGE_TYPE` | Không phải JPEG/PNG/WebP, hoặc base64 hỏng. **[Khác v1]** Trước đây trả 415 |
| 400 | `IMAGE_DECODE_FAILED` | Magic bytes đúng nhưng không giải mã được ảnh |
| 400 | `INVALID_PURPOSE`, `JOB_ID_REQUIRED` | `purpose` sai; quét tại chỗ mà thiếu `jobId` |
| 400 | `INVALID_NAMEPLATE_FIELDS` | Trường xác nhận hoặc trường tài sản sai miền giá trị (`details` = danh sách lỗi theo trường) |
| 413 | `IMAGE_TOO_LARGE` | Ảnh > 4MB sau khi giải mã base64 |
| 422 | `IMAGE_BLANK` | Ảnh gần như một màu (chỉ kiểm khi request có `purpose`) |
| 422 | `CAMERA_REQUIRED`, `CAPTURE_TIME_MISSING`, `CAPTURE_TOO_OLD`, `CAPTURE_IN_FUTURE`, `GEOFENCE_TOO_FAR` (`details.distanceM`), `MOCK_LOCATION`, `GPS_ACCURACY_LOW`, `INVALID_COORDINATES`, `JOB_LOCATION_MISSING` | Điều kiện chụp tại chỗ của thợ |
| 422 | `MISMATCH_REASON_REQUIRED` | Endpoint confirm: thợ không gửi lý do khi tem lệch |
| 403 | `NOT_JOB_PARTY` | Không thuộc đơn, hoặc dùng sai `purpose` so với vai trò |
| 403 | `NOT_SCAN_OWNER` | Xác nhận, gắn hoặc dùng scan không phải của mình |
| 404 | `JOB_NOT_FOUND`, `NAMEPLATE_SCAN_NOT_FOUND` | |
| 409 | `NAMEPLATE_NOT_AT_SITE` | Thợ quét khi chưa check-in hoặc đơn đã đóng (`details.status`) |
| 409 | `SCAN_ALREADY_ATTACHED` | Scan đã gắn vào đơn khác |
| 409 | `VISION_ALREADY_REVIEWED` | Admin duyệt lại scan đã duyệt; người quét sửa scan đã duyệt |
| 429 | `VISION_QUOTA_EXCEEDED` | `details: { limit, resetAt }`. `resetAt` = 00:00 giờ Việt Nam ngày kế tiếp (ms) |
| 429 | `RATE_LIMITED` | Giới hạn theo phút (`RATE_LIMIT_VISION_PER_MIN`, đã có từ trước) |
| 503 | `VISION_UNAVAILABLE` | Gemini lỗi, quá thời gian, hoặc thiếu `GEMINI_API_KEY`. App nên cho "Nhập tay" |
| 400 | `INVALID_TAB`, `FIELDS_REQUIRED`, `NOTE_REQUIRED` | API Admin |

Các mã chỉ có trong v1.1, không có trong bảng của v1: `IMAGE_DECODE_FAILED`, `JOB_ID_REQUIRED`, `INVALID_NAMEPLATE_FIELDS`, `CAPTURE_TIME_MISSING`,
`INVALID_COORDINATES`, `JOB_LOCATION_MISSING`, `NOT_SCAN_OWNER`, `JOB_NOT_FOUND`, `NAMEPLATE_SCAN_NOT_FOUND`, `SCAN_ALREADY_ATTACHED`,
`INVALID_TAB`, `FIELDS_REQUIRED`, `NOTE_REQUIRED`.

## 5. Biến môi trường mới (đã thêm vào `.env.example`)

| Biến | Mặc định | Ý nghĩa |
|---|---|---|
| `VISION_DAILY_QUOTA_CUSTOMER` | 20 | Số lần gọi Gemini tối đa mỗi ngày cho mỗi khách (không tính lần trúng cache) |
| `VISION_DAILY_QUOTA_TECHNICIAN` | 60 | Như trên, cho mỗi thợ |
| `VISION_TIMEOUT_MS` | 25000 | Quá thời gian này coi như Gemini không phản hồi (khoảng cho phép 1000–120000) |

Vẫn cần các biến đã có: `GEMINI_API_KEY`, `GEMINI_VISION_MODEL` (mặc định `gemini-2.5-flash`), `PUBLIC_BASE_URL` (dùng để dựng link ảnh),
`IMAGE_SIGNED_URL_TTL_SEC` (thời hạn link ký cho Admin).

## 6. Chi phí Gemini ước tính

> Đây là giả định để ước lượng, **cần kiểm lại bảng giá hiện hành** của Google cho model đang dùng. Giả định: Gemini 2.5 Flash,
> khoảng 0,30 USD / 1 triệu token đầu vào và khoảng 2,50 USD / 1 triệu token đầu ra (token "suy nghĩ" tính như token đầu ra).

Một lần quét:
- Đầu vào khoảng 1.500 token (ảnh tem khoảng 1.000–1.300 token, cộng prompt khoảng 400 token), tức khoảng 0,00045 USD.
- Đầu ra khoảng 150 token JSON, cộng tới khoảng 1.000 token suy nghĩ (giới hạn `maxOutputTokens` 2048), tức khoảng 0,0004–0,003 USD.
- Tổng khoảng **0,001–0,0035 USD/lần**, tương đương khoảng 25–90 đồng.

| Kịch bản | Số lần/ngày | Chi phí/ngày |
|---|---|---|
| Một khách dùng hết hạn mức (20) | 20 | ≤ 0,07 USD |
| Một thợ dùng hết hạn mức (60) | 60 | ≤ 0,21 USD |
| Một đơn bình thường (khách quét 1, thợ quét 1) | 2 | khoảng 0,002–0,007 USD/đơn |
| 1.000 đơn/ngày | khoảng 2.000 (trừ đi các lần trúng cache) | khoảng 2–7 USD/ngày |

Hạn mức chặn được trường hợp xấu nhất theo từng người dùng; cache và hoàn lượt khi Gemini lỗi giúp không tốn tiền vô ích.
Có thể giảm chi phí thêm bằng cách tắt hoặc giới hạn "thinking" cho tác vụ đọc tem (xem mục 8).

## 7. Thứ tự triển khai

1. **Backend** (tương thích ngược, app và Admin cũ vẫn chạy): đặt `GEMINI_API_KEY` và các biến `VISION_*` nếu muốn khác mặc định,
   kiểm tra `PUBLIC_BASE_URL` là địa chỉ https công khai, rồi deploy.
2. **Firestore Rules:** `firebase deploy --only firestore:rules` (thêm khóa `vision_scan_events` và `vision_quota`).
3. **Index:** không cần tạo index composite. Các truy vấn chỉ dùng điều kiện bằng (`uploadedBy` + `imageHash`, `serialNormalized`,
   `serialNumber`, `reviewStatus`, `jobId`) hoặc một khoảng trên một trường (`createdAt`, `atMs`); Firestore tự phục vụ được.
   Nếu console báo `FAILED_PRECONDITION` kèm link tạo index thì bấm link đó.
4. Khuyến nghị: bật **TTL policy** của Firestore trên `vision_quota` (thêm trường hết hạn nếu cần) để dọn bộ đếm cũ.
5. **Admin** (PROMPT 2): màn hàng chờ, chi tiết, thống kê, badge `pendingVisionReviews`, khối tem trong Hồ sơ đơn.
6. **App** (PROMPT 3): gửi `purpose`, `source`, `capturedAt` và GPS; xử lý `reason`, `lowConfidenceFields`, `confirm`, `mismatchReason`,
   503 (nhập tay), 429 (`resetAt`).
7. Sau khi đa số người dùng đã lên app mới: cân nhắc chặn request thợ không gửi `purpose` (đóng kẽ hở ở mục 2.4).

## 8. Giới hạn còn lại

- **Chưa gọi Gemini thật.** Mọi test dùng Gemini giả. Chưa kiểm thực tế việc model có trả `readable` và `fieldConfidence` đúng ý không,
  cũng như độ chính xác trên tem thật (tem mờ, lóa, tem tiếng Trung/Hàn).
- App cũ phía thợ (không gửi `purpose`) không bị kiểm GPS/thời điểm chụp; chỉ được đánh dấu `captureVerified: false`.
- Firestore giả trong test không mô phỏng truy cập đồng thời. Transaction của hạn mức và của duyệt Admin đúng về thiết kế
  (đọc trước, ghi sau), nhưng chưa được kiểm dưới tải song song thật.
- Danh sách và thống kê Admin đọc toàn bộ scan trong cửa sổ thời gian rồi lọc trong bộ nhớ. Ổn ở quy mô khóa luận (vài nghìn scan/tháng);
  quy mô lớn hơn cần tổng hợp sẵn theo ngày.
- Lần bị từ chối trước khi gọi Gemini (sai GPS, ảnh cũ, ảnh trống...) không được ghi lại như `sop_photo_rejections` của ảnh SOP.
- Admin kết luận `NOT_NAMEPLATE` hoặc `FRAUD` không tự xóa tem khỏi đơn; Admin xử lý tiếp ở Dispute Center.
- Ảnh tem của các lần quét không gắn đơn và các lần `UNREADABLE` chưa có job dọn dẹp.
- `POST /api/vision/assistant` và `/appliance-diagnosis` vẫn dùng kiểu lỗi cũ và không tính vào hạn mức/ngày.
- `geminiService` vẫn đọc `GEMINI_API_KEY` và `GEMINI_VISION_MODEL` trực tiếp từ `process.env` (có từ trước; quy ước của dự án là dùng `getConfig()`).
  Vẫn giữ như vậy để không đổi hành vi của test `visionService` hiện có.
- Chưa tắt "thinking" của Gemini 2.5 Flash cho tác vụ đọc tem (có thể giảm chi phí và độ trễ, cần đo trên ảnh thật trước).

## 9. Kiểm thử

- `tests/visionPhase7.test.js` (12 test): chuẩn hóa và so sánh serial/model/loại máy, `overall` và mức tín hiệu, `fieldConfidence` /
  `lowConfidenceFields` / `reason`, kiểm trường nhập tay, kiểm chứng lại kết quả cache, ngày giờ Việt Nam, hạn mức và hoàn lượt.
- `tests/e2e/vision.e2e.test.js` (12 kịch bản qua HTTP):
  - Luồng khách và thợ: khách quét → xác nhận có sửa → tạo đơn → gắn → đơn chờ chỉ có bản tóm tắt; thợ quét khớp; thợ quét lệch (tín hiệu, giải trình).
  - Điều kiện chụp tại chỗ: 409, 422, 403, 400, 413, kèm kiểm chứng rằng không lần bị từ chối nào gọi Gemini.
  - Kết quả AI và hạ tầng: `NOT_NAMEPLATE`, `UNREADABLE`; Gemini lỗi hoặc chậm → 503 và hoàn lượt; cache; hạn mức 429.
  - Chống gian lận: `NAMEPLATE_SERIAL_REUSED` (không báo khi khách quét lại máy của chính mình).
  - Tương thích và dữ liệu: app cũ; thiết bị của khách.
  - Admin: các tab, chi tiết với link ký mở được ảnh, duyệt CORRECTED/FRAUD/409, audit, thống kê, hồ sơ đơn, phân quyền SUPPORT/FINANCE.
- Toàn bộ `npm test`: **331 test pass** (trước Phase 7 là 307).
