# Phase 7 (App) — AI Vision quét tem thông số: tiến độ

> Nguồn yêu cầu: PROMPT_3_APP_AI_VISION.md. Phiên bị ngắt → đọc file này, làm tiếp từ mục chưa tick đầu tiên.
> Hợp đồng API: **v1.1** của backend, chép tại `docs/PHASE_7_AI_VISION_BACKEND.md` (ưu tiên hơn bảng trong PROMPT_3).
> Khác v1: `deviceType` là nhãn tiếng Việt (+ `Khác`), `comparison.mismatchedFields`, thêm mã lỗi (`RATE_LIMITED`, `JOB_ID_REQUIRED`, `INVALID_NAMEPLATE_FIELDS`...).

## Phase A — Khảo sát và kế hoạch
- [x] Đọc CLAUDE.md, pubspec, api_service, nameplate_scan_service, sop_photo_capture_screen, vùng liên quan của các màn
- [x] Báo cáo kiến trúc / chỗ AI Vision đang có / luồng / danh sách file / quyền Android
- [x] Người dùng xác nhận kế hoạch + các mục "Cần chốt" (đồng ý cả 4 đề xuất)

## Hiện trạng ghi nhận (2026-12-03)
- Backend: Phase 7 mới xong Phase A. CHƯA có: `purpose`, `reason`, `lowConfidenceFields`, `comparison`,
  `POST vision/nameplate/:scanId/confirm`, `GET jobs/:id/nameplates`, `nameplateSummary`, trường mới của `/assets`, `GET /assets/:id`.
  Đang có: `POST vision/nameplate` (ghi `jobs.nameplate` / `jobs.providerNameplate`, trả `serialMatch`), `POST vision/nameplate/attach`.
- App: Provider + `ApiService` (gói `http`, timeout chung 15 s trong `_guard`, header App Check, `ApiException(statusCode, message, code:, details:)`).
- Thợ nhận đơn ở `TechnicianHomeMapScreen` (đọc Firestore trực tiếp), `new_jobs_screen.dart` không còn dùng.
- Không có `lib/widgets/` (CLAUDE.md: không có module widget dùng chung) → widget dùng chung đặt ở `lib/views/shared/nameplate/`.

## Đã chốt (2026-12-03)
1. Làm Phase B ngay (test bằng service giả); C–D làm khi backend sẵn sàng để thử với API thật.
2. BỎ việc tự gửi ảnh sự cố đi đọc tem ở `post_job_screen.dart` (`_pickImage` → `_scanNameplate()`) — làm ở Phase C.
3. Chip thông số cho thợ ở thẻ đơn + bảng chi tiết của màn bản đồ, đọc `jobs.nameplate` (Firestore). Báo backend: trường này còn chứa serial và mọi tài khoản đăng nhập đều đọc được.
4. Dropdown loại thiết bị dùng nhãn tiếng Việt (`nameplateDeviceTypes`, khớp `specValidator.DEVICE_TYPES`).

## Phase B — Lớp dùng chung ✅ (2026-12-03)
- [x] `ApiService`: tham số `timeout` riêng cho `postWithHeaders`/`getWithHeaders` (mặc định giữ 15 s)
- [x] `lib/models/nameplate_models.dart`: `NameplateFields`, `NameplateResult` (giữ getter cũ), `NameplateComparison`, `NameplateConfirmResult`, `NameplateScanView`, `JobNameplates`, enum purpose/source/MatchStatus/MismatchReason
- [x] `NameplateScanService`: scan / scanBytes / confirm / attach / jobNameplates, kiểm ≤ 4MB, timeout 45 s, nhận `ApiService` + header qua constructor; export lại model nên import cũ không đổi
- [x] Bảng mã lỗi `lib/views/shared/nameplate/nameplate_messages.dart`
- [x] `lib/controllers/nameplate_scan_controller.dart` + `NameplateCaptureDevice` (image_picker 1600/85, geolocator)
- [x] `nameplate_capture_screen.dart` (CustomPaint, 3 mẹo + mẹo GPS cho thợ, chặn quay lại khi đang gửi)
- [x] `nameplate_result_sheet.dart`
- [x] `nameplate_compare_card.dart` (viewer khách / thợ)
- [x] Test: `nameplate_models_test` (14), `nameplate_scan_controller_test` (16), `nameplate_result_sheet_test` (5), `nameplate_capture_screen_test` (3)
- [x] `flutter analyze`: 0 lỗi, 274 mục (trước 275), không mục nào ở file mới. `flutter test`: 42 qua, 3 hỏng có từ trước (Firebase.initializeApp, ghi trong CLAUDE.md)

## Phase C — Khách hàng ✅ (2026-12-03)
Backend đã xong Phase 7 (confirm, `jobs/:id/nameplates`, `GET assets/:id`, `nameplateSummary`) → dùng API thật.
- [x] Đăng việc (`post_job_screen.dart`): BỎ tự gửi ảnh sự cố đi đọc tem; thẻ "Quét tem thông số (không bắt buộc)" → `NameplateCaptureScreen(customer_job)`; thẻ tóm tắt + "Quét lại tem" / bỏ; attach sau khi tạo đơn (lỗi không chặn đơn)
  - Nhập tay (không có scanId): thông số ghi kèm mô tả đơn `[Thông số thiết bị] Hãng: …`
  - Đặt từ Tủ đồ (`assetId`): tự lấy thông số bằng `GET assets/:id`, nhãn "Từ Tủ đồ", attach `nameplateScanId` của thiết bị
- [x] Tủ đồ: form thêm thiết bị có quét tem (điền hãng / loại / tên, gửi `nameplateScanId` + model/serial/specs); chi tiết có mục "Thông số tem" (ảnh phóng to được) + "Quét tem"/"Quét lại tem" (`PUT assets/:id`)
- [x] Theo dõi đơn: `JobNameplatesCard` (khách + thợ); chỉ tem khách → danh sách; có tem thợ → thẻ so sánh (câu trung tính); chưa có tem và thợ chưa tới → mời khách quét (`customer_job` + jobId); tải lại khi doc đơn đổi
- [x] Widget mới: `lib/views/shared/nameplate/nameplate_cards.dart` (`NameplateAttachCard`, `NameplateDetailsCard`, `JobNameplatesCard`); `NameplateCaptureScreen.open()`; `NameplateCompareCard.awaitingReason`
- [x] `HomeAssetService`: nhận ApiService/header qua constructor, `getAsset`, `createAsset(nameplate, nameplateScanId)`, `updateNameplate`
- [x] Sửa kèm: `_infoRow` ở chi tiết thiết bị bị tràn chữ ở màn 360dp
- [x] Test `nameplate_customer_phase_c_test` (13). `flutter analyze`: 0 lỗi, 271 mục (trước 274). `flutter test`: 55 qua, 3 hỏng có từ trước

### Báo backend (chưa xử lý ở app)
- Tem trong Tủ đồ chỉ attach được vào **một** đơn: `attachScan` trả `409 SCAN_ALREADY_ATTACHED` khi scan đã có `jobId`.
  Đơn thứ 2 đặt từ cùng thiết bị sẽ không mang tem (app bỏ qua lỗi, thợ quét lại tại chỗ).
  Đề xuất: `POST jobs` nhận `assetId` thì server tự chép thông số của thiết bị sang đơn, hoặc attach tạo bản sao scan như khi trúng cache.

## Phase D — Thợ ✅ (2026-12-03)
- [x] Màn bản đồ nhận đơn: `OrderModel.nameplate` (đọc `jobs.nameplate` trên Firestore); `NameplateChip` "Hãng · Model · W" trên thẻ đơn (mô tả rút còn 1 dòng để thẻ không cao thêm); bảng chi tiết có mục "Thông số thiết bị (khách chụp tem)" — đơn chưa nhận thì **không hiện serial** (`withoutSerial()`)
- [x] Tiến độ đơn (`job_progress_screen.dart`): bỏ `_scanNameplateAtSite` (image_picker + dialog serialMatch); thêm
  - `JobNameplatesCard` (viewer thợ): xem tem khách trước khi tới, sau khi chụp thì so sánh, không nhắc chọn lý do lại (`awaitingReason: false`)
  - Thẻ "Xác minh thiết bị": huy hiệu Chưa xác minh / Khớp tem khách / Khác tem khách / Đã lưu (khách chưa chụp tem), nút "Chụp tem"/"Chụp lại" khi đơn ở nhà khách (sau check-in, trước chờ nghiệm thu) → `NameplateCaptureScreen(technician_onsite)` (chỉ camera, GPS, lý do bắt buộc khi lệch)
  - Bước này không chặn báo giá / bắt đầu sửa (backend không bắt buộc)
- [x] Báo giá (`estimate_screen.dart`): thẻ thu gọn (ExpansionTile), ưu tiên tem thợ, không có thì tem khách
- [x] Test: thêm 2 test màn bản đồ (chip, sheet không lộ serial), 1 test `withoutSerial`. Màn tiến độ / báo giá đọc Firestore và API trong initState nên chưa có widget test (sẽ kiểm ở Phase E)
- [x] `flutter analyze`: 0 lỗi, 271 mục (không đổi). `flutter test`: 58 qua, 3 hỏng có từ trước
- Ghi nhận: trên màn 320×568 nút hành động của thẻ đơn đã nằm dưới mép từ trước (thẻ cuộn được), chip làm thấp thêm ~19px

## Phase E — Chạy thật + báo cáo
- [x] Backend local (khởi động lại: tiến trình cũ chạy mã trước Phase 7) + `seed:demo --skip-admins`, emulator Pixel 7a, ảnh tem tổng hợp, GPS `geo fix`
- [x] 7 kịch bản + ảnh (`docs/phase7_screens/`). Kịch bản 1: lần đầu bị chặn bởi rule `user_private` chưa deploy; sau khi deploy, đăng đơn qua app thành công (kèm sửa `technician_list_screen` vỡ vì `distanceKm`); kịch bản 5 phần quét tem bằng camera thay bằng API (camera ảo không hiện ảnh tem)
- [x] Pixel 7a + cỡ chữ 130%: sửa thẻ so sánh (mã bị ngắt, nhãn dính) và tiêu đề `JobNameplatesCard`; thêm test 130%. Không còn `// TODO`
- [x] `docs/PHASE_7_AI_VISION.md` (bản app)
- `flutter analyze`: 0 lỗi, 271 mục. `flutter test`: 62 qua, 3 hỏng có từ trước

## Sau Phase E — theo backend chuyển tem sang `job_nameplates`
- [x] `OrderModel.nameplate` đọc `nameplateSummary` (lùi về `nameplate`); huy hiệu xác minh lấy từ API / `nameplateCheck`; `jobNameplateRefreshToken`; báo giá tải tem qua API
- [x] Test: OrderModel summary/legacy; sửa kỳ vọng `pending_jobs_api_test` (chip đọc summary, không serial). `flutter test`: 63 qua, 3 hỏng có từ trước; analyze 271
- [ ] Deploy lại firestore.rules (job_nameplates) — người dùng chạy
