# Phase 7 — AI Vision quét tem thông số (bản app)

Tài liệu phía app Flutter. Hợp đồng API nằm ở `docs/PHASE_7_AI_VISION_BACKEND.md` (bản sao từ repo backend, v1.1).
Tiến độ từng bước: `docs/PHASE_7_PROGRESS.md`. Ảnh chụp màn hình khi chạy thật: `docs/phase7_screens/`.

## 1. Tóm tắt

Khách và thợ chụp **tem thông số** dán trên máy (hãng, model, serial, công suất, điện áp, năm sản xuất). Server đọc ảnh bằng
Gemini; app chỉ gửi ảnh và hiển thị kết quả, không giữ khóa AI nào.

| Ai | Ở đâu | Để làm gì |
|---|---|---|
| Khách | Form đặt thợ (`post_job_screen`) | Thợ biết trước model, mang đúng linh kiện |
| Khách | Tủ đồ: thêm thiết bị, chi tiết thiết bị | Lưu thông số máy, đặt đơn sau tự kèm thông số |
| Khách | Theo dõi đơn | Quét bổ sung khi thợ chưa đến; xem kết quả thợ xác minh |
| Thợ | Bản đồ nhận đơn (chip + bảng chi tiết) | Xem trước thiết bị, **không thấy serial** trước khi nhận |
| Thợ | Chi tiết đơn (`job_progress_screen`) | Xác minh thiết bị tại nhà khách: chỉ camera + GPS, so với tem khách |
| Thợ | Báo giá (`estimate_screen`) | Thẻ thông số thu gọn để chọn linh kiện đúng model |

Bỏ so với bản cũ: quét tem tự động từ ảnh sự cố ở form đặt thợ, và nút "QUÉT TEM THIẾT BỊ TẠI CHỖ" (hộp thoại cũ) ở màn thợ.

## 2. Cấu trúc mã

| Tầng | File | Nội dung |
|---|---|---|
| Model | `lib/models/nameplate_models.dart` | `NameplateFields` (đọc/ghi JSON, `fromAsset`, `toAssetJson`, `detailRows`, `summary`, `withoutSerial`), `NameplateResult`, `NameplateComparison`, `MatchStatus`, `MismatchReason`, `JobNameplates`, `NameplateFailure` |
| Service | `lib/services/nameplate_scan_service.dart` | `scan`/`scanBytes` (`POST vision/nameplate`), `confirm`, `attach`, `jobNameplates` (`GET jobs/:id/nameplates`). Dùng `ApiService` (http), không thêm thư viện |
| Service | `lib/services/home_asset_service.dart` | `getAsset`, `createAsset(nameplate, nameplateScanId)`, `updateNameplate` |
| Controller | `lib/controllers/nameplate_scan_controller.dart` | `ChangeNotifier` cục bộ cho một lần quét: chụp → GPS (thợ) → tải lên → kết quả → xác nhận. Trạng thái `idle/capturing/locating/uploading/result/error/confirming/confirmed`; giữ ảnh để "Gửi lại ảnh này" |
| UI | `lib/views/shared/nameplate/nameplate_capture_screen.dart` | Màn hướng dẫn chụp; `NameplateCaptureScreen.open(...)` trả `NameplateScanOutcome?` |
| UI | `.../nameplate_result_sheet.dart` | Bảng kết quả: sửa từng trường, tô vàng trường độ tin cậy thấp, bắt chọn lý do khi thợ quét lệch |
| UI | `.../nameplate_compare_card.dart` | Bảng so sánh tem khách / tem thợ, câu chữ trung tính theo người xem |
| UI | `.../nameplate_cards.dart` | `NameplateAttachCard`, `NameplateDetailsCard`, `JobNameplatesCard`, `NameplateChip` |
| UI | `.../nameplate_messages.dart` | Bảng mã lỗi → câu tiếng Việt |

Camera/GPS theo mẫu `sop_photo_capture_screen`: `image_picker` (1600px, chất lượng 85) và `geolocator`. Không thêm package.

## 2b. Tem không còn nằm trên doc đơn (backend 03/12/2026)

Backend chuyển `nameplate`, `providerNameplate`, `nameplateComparison` từ `jobs/{id}` sang `job_nameplates/{id}` (chỉ server
đọc), vì mọi tài khoản đăng nhập đọc được `jobs` → lộ serial. Trên doc đơn chỉ còn:
- `nameplateSummary = { deviceType, brand, model, powerW, voltageV }` (không serial) — ghi khi khách gắn tem;
- `nameplateCheck = { customer, technician, overall, updatedAtMs }` — ghi mỗi lần ghi tem một phía và khi so sánh lại.

App đọc theo thứ tự mới → cũ (đơn chưa chạy `migrate:job-nameplates` vẫn mang trường cũ):
| Chỗ | Đọc |
|---|---|
| Chip/bảng chi tiết bản đồ (`OrderModel.nameplate`) | `nameplateSummary`, lùi về `nameplate` |
| Huy hiệu "Xác minh thiết bị" (`job_progress_screen`) | Dữ liệu `GET jobs/:id/nameplates` mà `JobNameplatesCard` tải (`onLoaded`), rồi `nameplateCheck`, rồi trường cũ |
| Tải lại thẻ thông số (Theo dõi đơn, Chi tiết đơn) | `jobNameplateRefreshToken(job, status)`: đổi khi `nameplateSummary`/`nameplateCheck` (hoặc trường cũ) đổi; màn thợ tải lại ngay sau khi chụp |
| Báo giá (`estimate_screen`) | `GET jobs/:id/nameplates`, lỗi thì dùng tóm tắt trên doc đơn |

Cần deploy lại `firestore.rules` của backend (thêm `job_nameplates` chỉ server).

## 3. Luồng chính

**Khách đặt thợ**: "Quét tem thông số (không bắt buộc)" → chụp hoặc chọn ảnh → sửa nếu cần → "Dùng thông tin này"
(`confirm`) → đặt đơn → app `attach` scan vào đơn vừa tạo. Lỗi `attach` không chặn đơn (thợ vẫn quét tại chỗ). Nhập tay: không có
trường backend, nên thông số được ghi kèm mô tả (`[Thông số thiết bị] Hãng: ..., Công suất: ...`). Đặt đơn từ Tủ đồ: thông số của
thiết bị được điền sẵn, nhãn "Từ Tủ đồ".

**Thợ xác minh**: chỉ hiện nút "Chụp tem" sau check-in và trước khi chờ nghiệm thu. Chỉ camera, không có thư viện, không nhập tay;
app lấy GPS ngay sau khi chụp. Nếu lệch tem khách thì phải chọn lý do (bắt buộc ghi chú khi chọn "Khác") — backend cũng chặn với
`422 MISMATCH_REASON_REQUIRED`. Bước này **không chặn** báo giá hay bắt đầu sửa (backend không bắt buộc).

Huy hiệu thẻ "Xác minh thiết bị": Chưa xác minh / Khớp tem khách / Khác tem khách / Đã xác minh / Đã lưu (khách chưa chụp tem).

**Câu chữ**: không bao giờ trách người dùng. Khách thấy "Thợ ghi nhận thông số khác — CSKH sẽ kiểm tra nếu cần."; thợ (sau khi đã
chọn lý do) thấy "... đã ghi nhận lý do, CSKH sẽ kiểm tra nếu cần." Không dùng chữ "gian lận".

## 4. Kiểm thử

- `flutter test`: 63 qua, 3 hỏng có từ trước (`login_screen_test`, `post_job_screen_test`, `widget_test` — thiếu mock `Firebase.initializeApp`).
- Test riêng Phase 7: `nameplate_models_test`, `nameplate_scan_controller_test`, `nameplate_result_sheet_test`,
  `nameplate_capture_screen_test`, `nameplate_customer_phase_c_test` (gồm cỡ chữ 130%), và 2 test chip/sheet trong
  `technician_home_map_screen_test`. Test dùng `test/support/nameplate_fakes.dart`, không gọi mạng.
- `flutter analyze`: 0 lỗi (271 mục info/warning có từ trước). Không còn `// TODO` trong `lib/`.

### Chạy thật (03/12/2026, emulator Pixel 7a API 36, backend local + `seed:demo`, Gemini thật)

Ảnh tem là ảnh tổng hợp (tem Daikin FTKB35XVMV, một bản khác serial, một ảnh không phải tem), đẩy vào thư viện emulator.

| # | Kịch bản | Kết quả | Ảnh |
|---|---|---|---|
| 1 | Khách quét ảnh thư viện → sửa 1 trường → đăng việc | Đọc đủ 6 trường, tin cậy 99%; sửa hãng DAIKIN → Daikin; đăng đơn thành công **trên app** sau khi deploy Firestore rules (lần đầu bị chặn, xem 5.1). Đơn `BNBDbdxm4BxVgqj1Uihs` có `jobs.nameplate` hãng "Daikin", `confirmed: true` | 01, 02, 15 |
| 2 | Khách quét ảnh không phải tem | "Ảnh này chưa phải tem thông số..." + nút "Nhập tay" | 03 |
| 3 | Thợ thấy chip ở Đơn mới | Chip "Daikin · FTKB35XVMV · 1050W"; bảng chi tiết có thông số, **không có serial** | 04, 05 |
| 4 | Thợ chưa check-in | Huy hiệu "Chưa xác minh", dòng "Thực hiện sau khi check-in"; **nút ẩn hẳn** (prompt ghi "nút mờ") | 06 |
| 5 | Thợ check-in → quét → so sánh → lệch thì chọn lý do | Check-in GPS qua; màn chụp chỉ có camera; ảnh camera ảo → báo "chưa phải tem", không có nhập tay. Bước quét tem lệch serial + lý do được gửi qua API với đúng payload `technician_onsite` (xem 5.2); backend trả 422 khi thiếu lý do, 200 khi có; app hiện bảng so sánh + "Khác tem khách" | 07, 08 |
| 6 | Khách thấy kết quả xác minh trong Theo dõi đơn | Bảng so sánh, serial "Khác", câu trung tính "CSKH sẽ kiểm tra nếu cần" | 09 |
| 7 | Tắt mạng | "Không kết nối được máy chủ. Kiểm tra mạng rồi thử lại." + "Gửi lại ảnh này"; bật mạng, gửi lại → có kết quả (server dùng kết quả đã lưu) | 10, 11 |
| – | Tủ đồ: thêm thiết bị từ tem, xem chi tiết | Tên/hãng/loại tự điền, chi tiết có mục "Thông số tem" + "Quét lại tem" | 12 |
| – | Cỡ chữ 130% | Không tràn. Đã sửa: model bị ngắt giữa chữ, nhãn "Loại máy" dính giá trị, tiêu đề thẻ không xuống dòng | 13, 14 |

## 5. Vấn đề còn mở

1. **Đã xử lý — đăng đơn lỗi `permission-denied` (ngoài Phase 7)**: `ContactService.saveMyPhone` ghi `user_private/{uid}` bị
   từ chối vì rule trên server cũ hơn file. Đã `firebase deploy --only firestore:rules` (03/12/2026), chạy lại kịch bản 1 qua.
   Kèm theo: màn "Thợ gợi ý gần bạn" (`technician_list_screen.dart`) vỡ vì đọc `distance`/`serviceTypes` trong khi backend trả
   `distanceKm` và không có `serviceTypes` — đã sửa đọc an toàn.
2. **Camera thật chưa thử**: camera ảo của emulator không hiện được ảnh tem, nên luồng thợ chụp tem thật → bảng kết quả → chọn lý do
   chỉ được kiểm bằng widget test và API. Cần thử trên điện thoại thật.
3. **Ảnh tem không tải** trên máy dev: backend trả link theo `PUBLIC_BASE_URL=http://192.168.1.5:5000` trong `.env`, IP máy đã đổi.
   Với emulator nên đặt `http://10.0.2.2:5000`; với máy thật đặt IP LAN hiện tại. App hiện ô xám rồi biểu tượng lỗi, không vỡ giao diện.
4. **Backend**: scan đã gắn một đơn thì không gắn được đơn khác (`409 SCAN_ALREADY_ATTACHED`), nên tem của thiết bị trong Tủ đồ chỉ
   tự gắn được vào đơn đầu tiên. Đề xuất: `POST jobs` có `assetId` thì server sao thông số thiết bị sang đơn.
5. Màn báo giá (`estimate_screen`) chưa được chạy thật trong lần thử này (cần đi hết luồng chẩn đoán); có thẻ thông số thu gọn.
6. Thanh tiến trình cuối màn thợ bị cắt chữ ở hai đầu ("ã nhận", "Hoàn t") và `orders_screen.dart:151` tràn 17px ở cỡ chữ 130% —
   có từ trước, không thuộc Phase 7.
