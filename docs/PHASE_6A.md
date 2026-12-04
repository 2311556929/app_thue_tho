# Phase 6A — Hoàn tất 5 lớp chống gian lận: SOP chỉ cảnh báo, ảnh chụp tại chỗ (Lớp 2), lọc chat (Lớp 4)

Tệp này có ở cả 3 repo (`docs/PHASE_6A.md`).

**Đã kiểm tra:**
- Backend `npm test`: 258/258, gồm 6 kịch bản đầu-cuối mới (5 cho ảnh SOP và chat, 1 bật/tắt cờ SOP) và 7 test đơn vị mới.
- Admin `CI=true npm run build`: sạch.

**Chưa kiểm tra:**
- App Flutter chưa được biên dịch. Hãy chạy `flutter analyze`.
- Chưa chạy trên Firebase thật.

## 1. Áp dụng quyết định sau Phase 5

| Quyết định | Đã làm |
|---|---|
| SOP chỉ cảnh báo cho tới khi có ảnh chụp tại chỗ | Thêm cờ `sopPenaltyEnabled` (mặc định **tắt**). Đơn thiếu ảnh vẫn được chấm điểm và ghi vào `sopViolations` (≥ 3 lần/30 ngày thì gắn cờ cần xem xét), nhưng không trừ tiền. Màn nhập mã của thợ hiện lời nhắc "lần này chỉ nhắc nhở" |
| Chưa khóa cứng 24h | Thêm cờ `sopSuspensionEnabled` (mặc định **tắt**). Bước nhận đơn giờ có kiểm `sopSuspendedUntil`, nhưng chỉ khi cờ bật. Trước đây mốc này được ghi mà không nơi nào kiểm |
| Thưởng SOP | Thêm cờ `sopBonusEnabled`, cũng **tắt** mặc định — cùng lý do với phạt: ảnh chưa xác minh mà vẫn thưởng thì sàn trả tiền cho ảnh lấy từ thư viện. *(Đây là đề xuất của mình, bạn bật lại được.)* |
| Chợ mở | Giữ nguyên: thợ đã duyệt nhận được mọi đơn đang chờ |

**Bật lại sau này:** Admin → Cấu hình escrow → nhóm "Tuân thủ SOP".
- Khi bật phạt hoặc thưởng, **chỉ ảnh chụp tại chỗ đã xác minh mới được tính**. Ảnh gửi theo luồng URL cũ (có thể lấy từ thư viện) không giúp thợ tránh được phạt.
- E2E đã kiểm cả hai chiều: bật thì phạt/khóa đúng, tắt thì thợ nhận đơn lại được ngay.

## 2. Lớp 2 — ảnh SOP chỉ chụp tại chỗ

Endpoint mới: `POST /api/jobs/:id/sop/photo { type, imageBase64, capturedAt, latitude, longitude, accuracy, isMocked }`. App chỉ mở camera.

| Kiểm tra | Mã lỗi |
|---|---|
| Đúng thợ; đơn đã check-in và chưa đóng | 403 / 409 `SOP_PHOTO_NOT_AT_SITE` |
| Ảnh JPEG/PNG/WebP thật, không quá cỡ | 400 / 413 |
| Chụp trong 10 phút gần nhất, không ở tương lai (lệch giờ tối đa 2 phút) | 422 `CAPTURE_TOO_OLD` / `CAPTURE_IN_FUTURE` |
| GPS lúc chụp trong bán kính địa chỉ (giống check-in, có tính bán kính riêng Admin nới cho đơn), không vị trí giả, sai số đủ nhỏ | 422 `GEOFENCE_TOO_FAR` / `MOCK_LOCATION` / `GPS_ACCURACY_LOW` |
| Ảnh không trống/tối (che ống kính) | 422 `IMAGE_BLANK` |
| Không trùng ảnh đã nộp: SHA-256 (y hệt, mọi thợ) **và dHash 64-bit** (gần giống — ảnh cũ nén lại, đổi cỡ, chỉnh sáng). Chụp lại đúng điểm chạm trong cùng đơn thì được | 409 `SOP_PHOTO_REUSED` + tín hiệu cho Admin |

**Khi hợp lệ:**
- Ảnh được đóng watermark 2 dòng: *AppThuêThợ · Đơn #… · loại ảnh* / *thời gian · GPS (± sai số)*, rồi lưu dạng link có token như ảnh SOP cũ.
- Ghi dấu vân ảnh (dùng chung với engine chống gian lận).
- `job.sop.evidence[type] = { verified: true, capturedAt, lat, lng, distanceM, sha256, dhash }`.

**Mọi lần bị từ chối** được ghi vào `sop_photo_rejections`.

**Luồng cũ `/sop/media`** (chỉ gửi URL) vẫn chạy cho app bản cũ, nhưng ảnh được đánh dấu `verified: false`.

**Triển khai:**
- Backend cần thêm gói `sharp` (đã có trong `package.json`).
- Máy chủ cần phông có dấu tiếng Việt để watermark hiển thị đúng. Ví dụ Debian/Ubuntu: `apt-get install fonts-dejavu-core`; Docker Alpine: `apk add font-dejavu`.

## 3. Lớp 4 — chat qua server, che thông tin liên hệ

Trước đây app ghi tin nhắn thẳng vào Firestore nên không lọc được. Thông báo tin nhắn lại do app tự ghi vào hộp thông báo **của người khác**, việc Rules v2 đã chặn. Trong code còn một `// TODO` gửi thông báo.

**API mới:**
- `POST /api/chat/rooms { otherUserId }`: chỉ cặp khách ↔ thợ. Id phòng giữ định dạng cũ nên lịch sử chat còn nguyên.
- `POST /api/chat/rooms/:id/messages { text?, imageUrl? }`.

**Bộ lọc** (`modules/chat/contactFilter.js`):

| Che (thay bằng "[đã ẩn]") | Chỉ gắn cờ |
|---|---|
| SĐT kể cả viết lách: `0903 123 456`, `o9o3.123.456`, `+84…`, "không chín không ba một…", "chín không ba, một hai ba…"<br>Số tài khoản (khi có ngữ cảnh: stk, ngân hàng, momo…)<br>Link (`zalo.me/…`, `fb.com/…`, `t.me/…`)<br>Email, `@tên` | Nhắc Zalo/Facebook/Telegram…<br>Rủ giao dịch ngoài: "ngoài app", "khỏi mất phí", "chuyển khoản trực tiếp"… |

**Không bắt nhầm:** giá tiền (`350.000đ`, `2 triệu`, `150k`), giờ hẹn, ngày, địa chỉ, model máy, năm. Đã có test cho từng trường hợp.

**Khi gửi tin:**
- Firestore chỉ lưu **bản đã che**, nên người nhận không bao giờ thấy số gốc.
- Server gửi thông báo cho người nhận.
- Người gửi nhận câu nhắc vì sao bị che.
- Có dấu hiệu lách thì tạo tín hiệu `CONTACT_SHARING` cho Admin: HIGH nếu rủ giao dịch ngoài hoặc gửi số tài khoản, MEDIUM nếu chỉ là SĐT/link.
- Ảnh trong chat chỉ nhận link ảnh do hệ thống lưu.

**Rules:** client không còn tạo phòng, gửi tin hay xóa phòng (lịch sử chat là bằng chứng); vẫn đọc tin và đánh dấu đã đọc.

## 4. Admin

- **Cấu hình escrow:** nhóm mới "Tuân thủ SOP" với 3 công tắc.
- **Chống gian lận:** 2 loại tín hiệu mới — "Lách liên hệ trong chat" và "Dùng lại ảnh SOP".
- **Hồ sơ đơn / Dispute Center** có thêm:
  - **ảnh SOP**: ảnh thu nhỏ, nhãn "Chụp tại chỗ · cách N m" hoặc "Chưa xác minh", điểm SOP lúc đóng đơn;
  - **tin nhắn giữa hai bên**: bản đã che, tin bị gắn cờ được tô màu — bằng chứng khi khách khiếu nại thợ rủ giao dịch ngoài.

## 5. Thay đổi phá vỡ

1. **App bản cũ không gửi được tin nhắn và không tạo được phòng chat nữa** vì Rules đã chặn ghi thẳng. Cần phát hành app mới **cùng lúc** với Rules mới. Nếu cần chuyển tiếp, deploy backend trước, giữ Rules cũ vài ngày rồi mới deploy Rules mới.
2. App bản cũ nộp ảnh SOP qua URL vẫn chạy, nhưng ảnh "chưa xác minh". Không ảnh hưởng tiền khi cờ phạt đang tắt.

## 6. Chưa kiểm tra / chưa làm

- **Watermark trên máy chủ thật:** E2E đã chạy watermark thật bằng `sharp` trong sandbox (có phông). Trên máy chủ thiếu phông, chữ có thể hiện ô vuông. Xem mục 2.
- **Số điện thoại vẫn hiện trong hồ sơ người dùng và nút "Gọi" trong chat,** nên khách/thợ vẫn có thể liên lạc trực tiếp. Muốn chặn triệt để cần ẩn số (dịch vụ tổng đài ẩn số) hoặc chỉ hiện số khi đang có đơn. Mục này cần bạn quyết định.
- **Ảnh có chữ/QR chứa số điện thoại** trong chat không lọc được nếu không có OCR.
- **Còn lại (Phase 6B):** màn nộp KYC của thợ, VNPay/MoMo sandbox, Firebase App Check, bảng mã lỗi theo hãng.
