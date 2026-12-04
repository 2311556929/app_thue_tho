# Phase 6B — Ẩn số điện thoại, KYC thợ, nạp ví VNPAY/MoMo, Firebase App Check

Tệp này có ở cả 3 repo (`docs/PHASE_6B.md`).

**Đã kiểm tra:**
- Backend `npm test`: 280/280. Có 4 bộ đầu-cuối mới (21 kịch bản): ẩn số điện thoại, KYC, nạp ví (gồm IPN giả mạo, gửi lại, lệch số tiền), App Check.
- Admin `CI=true npm run build`: sạch.
- Chạy thử giao diện Admin trên Chromium với route backend thật:
  - duyệt / từ chối KYC, xem ảnh qua link ký, cảnh báo trùng CCCD;
  - chặn duyệt thợ chưa có KYC;
  - trang nạp ví, nhãn tín hiệu gian lận mới;
  - màn điện thoại 390px không tràn ngang.

**Chưa kiểm tra:**
- App Flutter chưa biên dịch: máy làm việc không tải được Flutter SDK. Hãy chạy `flutter pub get && flutter analyze`.
- Chưa gọi sandbox VNPAY/MoMo thật: máy làm việc không ra được Internet. Chữ ký làm theo mã mẫu Node.js chính thức của VNPAY 2.1.0 và đặc tả MoMo v2, đã kiểm bằng test. Cần chạy thử với sandbox thật trước khi mở cho người dùng (xem mục 4.4).
- Chưa chạy Firestore Rules trên Emulator, mới có test tĩnh.

## 1. Thứ tự triển khai (quan trọng)

| Bước | Việc | Ghi chú |
|---|---|---|
| 1 | Deploy **backend** | Tương thích app cũ: tài khoản chưa chuyển dữ liệu vẫn đọc số cũ trong `users` |
| 2 | Deploy **Admin** mới | Có mục "Hồ sơ KYC" và "Nạp ví qua cổng" |
| 3 | Phát hành **app** mới, bắt buộc cập nhật | App cũ sẽ hỏng ở bước 4 (mục 6) |
| 4 | Deploy **Firestore Rules** mới **và** chạy `npm run migrate:private -- --apply` | Chạy không `--apply` trước để xem trước |
| 5 | `APP_CHECK_MODE=monitor` vài ngày → `enforce` | Xem mục 5 |

## 2. Số điện thoại chỉ hiện khi hai bên đang có đơn

**Trước đây** số điện thoại lộ ở nhiều chỗ, nên ai cài app cũng xem được số của mọi khách và thợ:
- `users` cho **mọi tài khoản đăng nhập** đọc, mà số điện thoại nằm trong đó. Số tài khoản ngân hàng nhận tiền và số CCCD của thợ cũng nằm ở đây.
- Mỗi đơn chép số khách vào `customerPhone`. Danh sách đơn chờ gửi cho mọi thợ cũng kèm số này, kể cả thợ chưa nhận đơn.
- Danh sách thợ ứng viên trả cho khách kèm số của từng thợ.

**Bây giờ:**
- **Nơi lưu.** Số điện thoại, tài khoản ngân hàng và CCCD gõ tay cũ nằm ở `user_private/{uid}`. Chỉ chủ tài khoản và Admin đọc được. Rules kiểm định dạng số (`0` + 9–10 chữ số) và số tài khoản (6–20 chữ số).
- **Xem số của bên kia** phải hỏi server:

  | Endpoint | Dùng ở | Điều kiện |
  |---|---|---|
  | `GET /api/jobs/:id/contact` | Màn đơn / tiến độ | Người hỏi là khách hoặc **thợ phụ trách** đơn; đơn ở `ACCEPTED`, `EN_ROUTE`, `ARRIVED_INSPECTING`, `QUOTED_WAITING_APPROVAL`, `IN_PROGRESS` hoặc `COMPLETED_PENDING_CONFIRM` |
  | `GET /api/chat/rooms/:id/contact` | Nút "Gọi" trong chat | Server tìm đơn đang chạy giữa hai người trong phòng |

  Không đủ điều kiện thì trả `403 CONTACT_NOT_AVAILABLE`, kèm lý do (`NO_TECHNICIAN`, `JOB_NOT_ACTIVE`, `NO_ACTIVE_JOB`). App hiện lời giải thích tương ứng.
  - Đơn **đang tranh chấp** không hiện số. Admin làm trung gian.
  - Đơn đã đóng hay đã hủy cũng không hiện số.
- **Lịch sử xem số.** Mỗi lần xem được ghi vào `contact_reveals` (ai xem, lúc nào, từ màn nào). Admin thấy trong **Hồ sơ đơn / Dispute Center**. Đây là bằng chứng khi khách khiếu nại bị gọi rủ giao dịch ngoài, hoặc đơn bị hủy ngay sau khi thợ lấy được số.
- **Bỏ bản sao số.** Không còn `customerPhone` trong đơn mới. Ứng viên khớp đơn và danh sách đơn chờ không kèm số.
- **Admin** vẫn thấy số ở Người dùng, Thợ, Hồ sơ đơn, Chống gian lận, đọc từ `user_private`.

**Script chuyển dữ liệu `npm run migrate:private`** (mặc định chỉ xem trước; thêm `-- --apply` để ghi):
- Chuyển các trường riêng tư từ `users` sang `user_private` rồi xóa bản trong `users`:
  - `phone` (chuẩn hóa về `0xxxxxxxxx`);
  - `bankName`, `bankAccountNumber`, `bankAccountHolder`;
  - `idCard`, chuyển thành `legacyIdCard`.
- Xóa `customerPhone` / `technicianPhone` / `providerPhone` trong mọi đơn.
- Số không đúng định dạng vẫn được chuyển nguyên văn, kèm `phoneValid: false`.
- Nếu `user_private` đã có giá trị mới khác giá trị cũ: giữ giá trị mới và in danh sách xung đột.
- Chạy lại an toàn.

**Giới hạn:** số đã hiện thì người kia lưu lại được. Muốn chặn hẳn cần tổng đài ẩn số (gọi qua số trung gian), việc này cần hợp đồng với nhà mạng. Hiện tại, nhật ký xem số và bộ lọc chat (Phase 6A) là lớp răn đe.

## 3. KYC của thợ

**Luồng trong app (Hồ sơ → Xác minh danh tính, hoặc dải nhắc ở màn "Đơn mới" khi thợ chưa được duyệt):**
1. Chụp bằng camera (không chọn từ thư viện), mỗi ảnh được tải lên ngay để báo lỗi sớm:
   - mặt trước CCCD;
   - mặt sau CCCD;
   - ảnh chân dung cầm CCCD (camera trước);
   - tối đa 3 ảnh chứng chỉ nghề (không bắt buộc).
2. Nhập họ tên, số CCCD, ngày sinh đúng như trên thẻ.
3. Theo dõi trạng thái: chờ duyệt → đã duyệt (nhận đơn được) hoặc bị từ chối (xem lý do, nộp lại).

**Server kiểm:**

| Kiểm tra | Mã lỗi |
|---|---|
| Ảnh chụp trong 10 phút, không ở tương lai | `CAPTURE_TOO_OLD` / `CAPTURE_IN_FUTURE` |
| Ảnh thật (JPEG/PNG/WebP), cạnh ngắn ≥ 480px, không trống/tối | `UNSUPPORTED_IMAGE_TYPE` / `IMAGE_TOO_SMALL` / `IMAGE_BLANK` |
| Ảnh không trùng y hệt ảnh KYC của **tài khoản khác** | `KYC_DOC_REUSED` + tín hiệu cho Admin |
| Họ tên có họ và tên, không có số | `KYC_INVALID_NAME` |
| CCCD 12 số (mã tỉnh 001–096) hoặc CMND 9 số | `KYC_INVALID_ID_NUMBER` |
| **Năm sinh mã hóa trong CCCD khớp ngày sinh khai báo.** Chữ số thứ 4 là giới tính + thế kỷ, số 5–6 là năm sinh | `KYC_ID_DOB_MISMATCH` |
| Đủ 18 tuổi | `KYC_UNDERAGE` |
| Ảnh đúng chủ, đúng loại, chưa dùng cho hồ sơ trước, tải lên trong 24 giờ | `KYC_DOCUMENT_INVALID` |
| Mặt sau / chân dung không phải chính ảnh mặt trước (so dHash) | `KYC_SAME_IMAGE` |
| Đang chờ duyệt hoặc đã duyệt thì không nộp lại | `KYC_PENDING` / `KYC_ALREADY_APPROVED` |

**Lưu trữ:**
- Ảnh lưu PRIVATE. Kể cả khi tắt `IMAGES_PRIVATE_ENFORCE`, ảnh vẫn mang token không bao giờ trả ra ngoài. Chỉ thợ (đăng nhập) và Admin (qua link ký 5 phút) xem được.
- **Không lưu số CCCD dạng rõ**, chỉ lưu:
  - HMAC-SHA256 của số, dùng để phát hiện một số CCCD dùng cho nhiều tài khoản. Khóa suy ra từ `OTP_SECRET`, nên **đổi `OTP_SECRET` thì mất khả năng so trùng với hồ sơ cũ**.
  - 4 số cuối, để Admin đối chiếu với ảnh.
- Số CCCD trùng hồ sơ tài khoản khác: vẫn nhận hồ sơ, nhưng tạo tín hiệu `KYC_DUPLICATE_ID` (HIGH). Người nộp không được biết trùng với ai.

**Admin → "Hồ sơ KYC"** (quyền `technicians:review`; badge đếm hồ sơ chờ):
- Hồ sơ hiện:
  - ảnh giấy tờ;
  - cảnh báo đỏ kèm danh sách tài khoản trùng CCCD;
  - các lần nộp trước;
  - đối chiếu với số CCCD thợ từng gõ tay.
- **Duyệt** → thợ được nhận đơn ngay (`isApproved`), có thông báo cho thợ, ghi nhật ký.
- **Từ chối** → bắt buộc ghi lý do; thợ thấy lý do trong app. Từ chối KYC **không** gỡ duyệt của thợ đang hoạt động. Muốn ngừng thợ thì dùng nút "Từ chối" ở Quản lý thợ.
- **Quản lý thợ:**
  - có thêm cột trạng thái KYC;
  - nút duyệt thợ chưa có KYC bị chặn (`409 KYC_NOT_APPROVED`);
  - thợ cũ đã xác minh bằng cách khác vẫn duyệt được bằng "Duyệt khi chưa có KYC…": phải ghi lý do, có ghi nhật ký riêng `technician.kyc_override`.

**Chưa có:** OCR đọc thẻ, so khớp khuôn mặt tự động, kiểm tra người thật (liveness). Admin đối chiếu bằng mắt.

## 4. Nạp ví qua VNPAY / MoMo

### 4.1 Luồng
1. App: Ví → **Nạp tiền** (khách và thợ). Chọn số tiền (10.000đ – 50.000.000đ) và cổng.
2. Backend tạo đơn `payment_orders` và trả link thanh toán đã ký:
   - VNPAY: HMAC-SHA512 theo API 2.1.0;
   - MoMo: gọi `/v2/gateway/api/create`, ký HMAC-SHA256.
3. App mở trang của cổng (MoMo mở app MoMo nếu có). Khi người dùng quay lại, app hỏi lại trạng thái mỗi 3 giây.
4. **Tiền chỉ vào ví khi cổng gọi IPN** về server với chữ ký hợp lệ:
   - VNPAY: `GET /api/payments/vnpay/ipn`, trả `{RspCode, Message}`;
   - MoMo: `POST /api/payments/momo/ipn`, trả 204.
   Ví được cộng trong cùng transaction với việc chuyển đơn sang `PAID`, và có ghi sổ `walletTransactions` loại `topup`.

### 4.2 Chống gian lận
| Tình huống | Xử lý |
|---|---|
| Sửa số tiền / tham số trên đường đi | Sai chữ ký → VNPAY `97` / MoMo 400, không đụng đơn, ghi `payment_events` |
| Cổng gửi lại IPN | `02` / 204, **không cộng hai lần** |
| Chữ ký đúng nhưng số tiền khác đơn | `04`, không cộng, đơn gắn `AMOUNT_MISMATCH` (Admin thấy hàng đỏ) |
| Mã đơn lạ / sai cổng | `01` |
| Khách hủy rồi cổng báo thành công muộn | Vẫn cộng (tiền thật đã bị trừ), đơn gắn "xác nhận muộn" |
| Spam tạo đơn | Tối đa 5 đơn đang chờ / người → `429 TOO_MANY_PENDING_TOPUPS` |
| Trang trả về (redirect) | Chỉ hiển thị kết quả; **không** cộng tiền, trừ khi bật `PAYMENT_ACCEPT_SIGNED_RETURN=true` (dùng cho máy dev không nhận được IPN). Trang này cũng kiểm chữ ký và vẫn chống cộng trùng |

Mọi lần cổng gọi về (hợp lệ hay không) được ghi vào `payment_events` để đối soát.

### 4.3 Cấu hình (`.env`)
- **VNPAY:** `VNPAY_TMN_CODE`, `VNPAY_HASH_SECRET`.
- **MoMo:** `MOMO_PARTNER_CODE`, `MOMO_ACCESS_KEY`, `MOMO_SECRET_KEY`.
- Mỗi cổng chỉ bật khi điền đủ khóa. App chỉ hiện cổng đang bật.
- Mặc định trỏ tới sandbox. Ở production, server cảnh báo nếu vẫn trỏ sandbox, và **bắt buộc `PUBLIC_BASE_URL` là HTTPS**.
- Khóa cổng **không còn nằm trong app**. Trước đây `MOMO_PARTNER_CODE` / `VNPAY_TMN_CODE` là dart-define, và màn thanh toán cũ chỉ mở trang sandbox trống, không ký gì. Màn đó đã được gỡ (mục 6).

### 4.4 Chạy thử với sandbox thật
1. **VNPAY:**
   - Đăng ký sandbox, nhận `TmnCode` và `HashSecret`.
   - Khai báo URL IPN `https://<PUBLIC_BASE_URL>/api/payments/vnpay/ipn`.
   - Thẻ test NCB có trong trang hướng dẫn của VNPAY sandbox.
2. **MoMo:** dùng partnerCode / accessKey / secretKey test của MoMo và app MoMo bản test.
3. **IPN cần URL công khai.** Khi chạy trên máy cá nhân, dùng tunnel (cloudflared / ngrok) làm `PUBLIC_BASE_URL`. Hoặc tạm đặt `PAYMENT_ACCEPT_SIGNED_RETURN=true`.
4. **Kiểm sau khi chạy:**
   - Admin → "Nạp ví qua cổng": đơn `Đã cộng ví`, có mã giao dịch của cổng.
   - `npm run reconcile:wallets` khớp.

**Nạp mô phỏng** vẫn còn cho môi trường thử: chỉ khi `ALLOW_SIMULATED_TOPUP=true` và không phải production. App chỉ hiện lựa chọn này khi máy chủ chưa cấu hình cổng nào.

## 5. Firebase App Check

**Backend** (`APP_CHECK_MODE`):

| Chế độ | Hành vi |
|---|---|
| `off` (mặc định) | Không kiểm |
| `monitor` | Kiểm header `X-Firebase-AppCheck`. Thiếu/sai vẫn cho qua; ghi log thống kê tối đa 1 dòng/phút |
| `enforce` | Thiếu token → `401 APP_CHECK_REQUIRED`; token sai / hết hạn → `401 APP_CHECK_INVALID` |

App Check kiểm **trước** đăng nhập. Không áp dụng cho:
- Admin (`/api/admin`, `/api/auth`);
- IPN / trang trả về của cổng thanh toán;
- `GET` ảnh/video, vì `<img>` / `Image.network` không gắn được header (đã có quyền xem riêng).

**App:**
- **Gói:** `firebase_app_check: ^0.4.0`. Dòng 0.4.x đi cùng `firebase_core` 4.x mà app đang dùng; bản 0.5 cần `firebase_core` 5 và đổi API `activate`.
- **Khởi động:** `main.dart` gọi `AppCheckService.activate()`. `ApiService` gắn token vào **mọi** request.
- **Provider:**

  | Bản | Android | iOS |
  |---|---|---|
  | Release | Play Integrity | DeviceCheck |
  | Debug | debug provider | debug provider |

**Firebase Console — cần làm trước khi bật `enforce`:**
1. App Check → đăng ký app Android với **Play Integrity**:
   - liên kết project Google Cloud trong Play Console;
   - thêm SHA-256 của khóa ký release.
2. Đăng ký app iOS với **DeviceCheck**: tạo khóa DeviceCheck trong Apple Developer.
3. Bản debug: chạy app, lấy "debug token" trong logcat / Xcode, thêm ở App Check → Manage debug tokens.
4. Bật `APP_CHECK_MODE=monitor`, theo dõi log, rồi chuyển sang `enforce` khi tỷ lệ thiếu token đủ thấp.
5. (Tùy chọn) Bật enforce App Check cho Firestore / Storage trong Console. Firestore đang được app đọc thẳng, nên lớp này bảo vệ cả các truy vấn không qua backend.

**Chưa có:** App Check cho kết nối Socket.io; chống dùng lại token (`consume`) cho từng thao tác nhạy cảm.

## 6. Dọn dẹp trong app (quy tắc "không placeholder")
- **Gỡ code chết có dữ liệu giả:**
  - hệ thống đơn giả lập `order_service.dart`, `new_order_screen.dart`, `my_order_screen.dart`, `order_model.dart`, gồm danh sách đơn và số điện thoại bịa;
  - `technician_model.dart`;
  - `auth_service.dart` (gọi API đăng nhập Mongo cũ);
  - `fcm_service.dart` (không dùng, có `// TODO`);
  - `payment_screen.dart` (thanh toán VNPAY/MoMo giả: mở trang sandbox trống, không ký).
- **Thay `// TODO` bằng tính năng thật:**
  - `location_service.getAddressFromCoordinates` giờ tra địa chỉ thật bằng gói `geocoding`;
  - phiếu hỗ trợ của thợ trước đây chọn ảnh nhưng không gửi đi, giờ tải ảnh lên và lưu link;
  - xóa khối "thanh toán giả lập delay 2 giây" bị chú thích trong `orders_screen.dart`;
  - xóa nút lọc không làm gì ở màn "Đơn mới".
- **Sửa lỗi:**
  - ví thợ không có nút "Nạp tiền", trong khi hộp thoại "thiếu tiền cọc" lại dẫn tới ví;
  - ô "Số điện thoại liên hệ" ở màn đăng việc trước đây nhập vào nhưng không được dùng. Giờ số này được lưu để thợ nhận đơn gọi đúng số.
- **Màn sửa hồ sơ thợ:** ô "CMND/CCCD" gõ tay được thay bằng lối vào màn KYC.

## 7. Thay đổi phá vỡ
1. **Rules mới chặn ghi số điện thoại / ngân hàng / CCCD vào `users`.** App cũ ghi `phone` khi đăng ký nên **đăng ký sẽ lỗi**. App cũ đọc số của người khác cũng không còn thấy, sau khi chạy migration. Cần bắt buộc cập nhật app cùng lúc với Rules + migration.
2. **Duyệt thợ ở Quản lý thợ cần KYC** (hoặc bỏ qua có lý do). Quy trình duyệt cũ của Admin thay đổi.
3. **Khi bật `APP_CHECK_MODE=enforce`,** app cũ (không gửi App Check) không gọi được API.

## 8. Còn lại / đề xuất
- Tổng đài ẩn số (masked call) nếu cần chặn hẳn việc lưu số.
- OCR CCCD (đọc mã QR mặt sau) + so khớp khuôn mặt để giảm việc duyệt bằng mắt.
- Hoàn tiền nạp ví qua cổng (refund API) khi khách yêu cầu: hiện xử lý thủ công qua Admin.
- Bảng mã lỗi theo hãng (từ Phase 6A) vẫn chưa làm.
