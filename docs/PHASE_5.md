# Phase 5 — Cấu hình môi trường, dữ liệu mẫu, kiểm thử đầu-cuối

Tệp này có ở cả repo backend và app (`docs/PHASE_5.md`). Admin web không đổi ở Phase 5.

**Đã kiểm tra:**
- `npm test` ở backend: 245/245, gồm 15 kịch bản đầu-cuối qua HTTP.
- `seed:demo` chạy thử 2 lần với Firebase giả nạp trước: lần hai không tạo trùng. Script từ chối chạy khi `NODE_ENV=production`.

**Chưa kiểm tra:**
- Chưa chạy trên Firebase Emulator, project Firebase thật hay MongoDB thật. Sandbox không tải được emulator lẫn MongoDB.
- App Flutter vẫn chưa được biên dịch. Hãy chạy `flutter analyze`.

## 1. Bộ kiểm thử phát hiện và đã sửa

| # | Lỗi | Hậu quả | Sửa |
|---|---|---|---|
| 1 | `submitEstimate` gọi `recordQuote({ techUid: uid })` nhưng biến `uid` không tồn tại (lỗi từ 2A-2) | **Mọi báo giá của đơn chẩn đoán trả 500.** Luồng chẩn đoán không đi qua được bước báo giá | `techUid` |
| 2 | Phạt SOP (5% giá đơn khi thiếu ảnh SOP) trừ ví thợ nhưng không ghi bút toán ở `platform_ledger` | Đối soát lệch: tiền rời ví thợ mà không có bên nhận | Ghi `SOP_PENALTY` / `SOP_BONUS` ở sổ sàn |
| 3 | API nhập mã OTP chỉ trả `payout` gộp | Màn của thợ báo "đã cộng 200.000đ" trong khi ví chỉ tăng 187.500đ | Trả thêm `sopAdjustment`, `sopScore`, `netWalletCredit`; app hiện từng dòng |
| 4 | **Lớp 3 (đôn giá) chưa có thật ở backend**: tiền công phát sinh tự nhập không giới hạn, không có cảnh báo vượt khoảng giá | Thợ gõ "công 9.000.000đ" vẫn qua; khách không được cảnh báo | Thêm `modules/orders/quoteGuard.js` (mục 5) |
| 5 | App tự ghi `Knowledge_Base` lên Firestore mỗi lần mở; Rules v2 chỉ cho Admin ghi | Lệnh ghi luôn thất bại ở máy người dùng | Bỏ ở app; `seed:demo` nạp thay |
| 6 | Firestore giả của test không hiểu `update({'dispute.status': …})` và `FieldValue.increment` | Test có thể "xanh" sai ở đơn tranh chấp và quỹ bảo hành | Nâng cấp `tests/fakeFirestore.js` |

## 2. Chạy cả hệ thống trên máy với Firebase Emulator (không đụng dữ liệu thật)

Cần: Node 20+, Java 11+, Firebase CLI (`npm i -g firebase-tools`), Flutter, MongoDB (local hoặc Atlas) cho đăng nhập Admin.

```bash
# Terminal 1 — emulator (trong thư mục backend; Firestore :8080, Auth :9099, giao diện :4000)
firebase emulators:start --project appthuetho

# Terminal 2 — backend
cp .env.example .env
#   bỏ dấu # ở FIRESTORE_EMULATOR_HOST, FIREBASE_AUTH_EMULATOR_HOST, FIREBASE_PROJECT_ID=appthuetho
#   đặt MONGO_URI, SEED_TEST_PASSWORD=..., ALLOW_SIMULATED_TOPUP=true
npm ci
npm run seed:demo
npm start

# Terminal 3 — Admin web
cd ../admin-appthuetho && cp .env.example .env && npm ci && npm start

# Terminal 4 — app (Android emulator)
flutter run --dart-define=USE_FIREBASE_EMULATOR=true --dart-define=API_BASE_URL=http://10.0.2.2:5000/api
```

- **Project id phải trùng ở cả ba chỗ:** `--project` của emulator, `FIREBASE_PROJECT_ID` của backend, và `projectId` trong `lib/firebase_options.dart` của app (hiện là `appthuetho`). Lệch một chỗ là app và backend nhìn thấy hai kho dữ liệu khác nhau.
- **Emulator áp dụng `firestore.rules` cho app.** Đây là cách thử Rules thật: ví dụ app cố ghi `balance` hay `role` sẽ bị từ chối. Backend dùng Admin SDK nên không bị Rules chặn.
- **Push (FCM) không chạy với emulator.** Trạng thái đơn vẫn cập nhật realtime qua Firestore.
- **Điện thoại thật:** đặt `FIREBASE_EMULATOR_HOST=<IP LAN máy dev>` và `API_BASE_URL=http://<IP LAN>:5000/api`. `firebase.json` đã cho emulator lắng nghe `0.0.0.0`.

## 3. Biến môi trường

**Backend (`.env.example`), biến mới:**

| Biến | Ý nghĩa |
|---|---|
| `FIRESTORE_EMULATOR_HOST`, `FIREBASE_AUTH_EMULATOR_HOST`, `FIREBASE_PROJECT_ID` | Chạy với emulator, không cần service account. Bị chặn khi `NODE_ENV=production` |
| `SEED_TEST_PASSWORD` | Mật khẩu chung cho tài khoản test (≥ 8 ký tự, có chữ và số). Trống thì sinh ngẫu nhiên và in một lần |
| `ALLOW_SIMULATED_TOPUP` | Bật nạp ví mô phỏng (luôn tắt ở production). Mỗi lần nạp tối đa 50.000.000đ |

**Admin (`.env.example`):** `REACT_APP_API_URL` (có từ Phase 4).

**App (`--dart-define`, mẫu ở `config/dart_defines.example.json`).** Chép thành `config/dart_defines.json` (đã có trong `.gitignore`), rồi `flutter run --dart-define-from-file=config/dart_defines.json`.

| Khóa | Ý nghĩa |
|---|---|
| `API_BASE_URL` | Địa chỉ backend, kết thúc bằng `/api`. Địa chỉ người dùng tự đổi trong app vẫn được ưu tiên |
| `USE_FIREBASE_EMULATOR`, `FIREBASE_EMULATOR_HOST` | Dùng emulator (mục 2) |
| `SUPPORT_HOTLINE`, `SUPPORT_EMAIL`, `MOMO_PARTNER_CODE`, `VNPAY_TMN_CODE` | Như trước |

## 4. Dữ liệu mẫu (`npm run seed:demo`)

Danh mục **suy ra từ cơ sở tri thức có sẵn của dự án** (`src/data/knowledge_base_thue_tho.csv`, 79 lỗi kèm khoảng giá), không bịa thêm thông số.

| Nhóm | Nội dung |
|---|---|
| Dịch vụ | 9 dịch vụ, khớp danh sách trong app |
| Triệu chứng / mã lỗi (`settings/diagnostics`) | Thêm 47 triệu chứng cho 7 dịch vụ (mã = id trong CSV, khoảng giá theo CSV). **Không ghi đè** danh mục đã có (vd "Sửa điều hòa" theo tài liệu đặc tả) |
| Bảng giá công (`material_items`) | 56 hạng mục "Công xử lý: …" (giá = `price_min` của lỗi tương ứng), cộng 7 hạng mục điều hòa mặc định |
| `Knowledge_Base` | 79 mục cho trợ lý AI của app |
| Tài khoản app (Firebase Auth + `users`) | `kh.an@` và `kh.binh@` (khách, ví 2.000.000đ / 1.000.000đ)<br>`tho.cuong@` (điều hòa, máy lạnh, tủ lạnh) và `tho.dung@` (máy giặt, điện, nước): thợ đã duyệt, ví 500.000đ để ký quỹ<br>`tho.em@`: thợ chờ duyệt<br>Tất cả thuộc `@test.appthuetho.vn`, uid cố định `test-…`, có cờ `isTestAccount` |
| Admin (MongoDB) | `admin.root@`, `admin.ops@`, `admin.finance@`, `admin.support@` (`@test.appthuetho.vn`): mỗi vai trò RBAC một tài khoản |

- **Không tạo trùng, không ghi đè:** chạy lại thì chỉ thêm phần còn thiếu, giữ mật khẩu cũ (trừ khi đặt `SEED_TEST_PASSWORD`).
- **Số dư khởi tạo đi qua sổ giao dịch ví,** nên `reconcile:wallets` vẫn khớp.
- **Chưa có:** mã lỗi riêng theo hãng/model (E21, U4…). Cần dữ liệu thật do Admin nhập.

## 5. Lớp 3 — chặn đôn giá (mới)

Mọi báo giá của đơn chẩn đoán đi qua `modules/orders/quoteGuard.js`:

**1. Tiền công phát sinh thợ tự nhập bị giới hạn.**
- Tối đa 5 dòng, mỗi dòng 1–5.000.000đ, tên dài 3–120 ký tự.
- Sai thì báo `400 INVALID_EXTRA_LABOR`. Trước đây dòng sai bị bỏ qua mà không báo, còn số tiền thì không giới hạn.

**2. So tổng báo giá với khoảng giá chẩn đoán đã báo cho khách lúc đặt đơn** (backend tự tính):
- ≥ 130% giá tối đa → `PRICE_SPIKE_WARNING`.
- ≥ 200% giá tối đa → `PRICE_SPIKE_EXTREME`.
- Kết quả lưu ở `estimate.priceCheck`.

**3. Khách phải xác nhận khi có cảnh báo.**
- Duyệt báo giá có cảnh báo mà không gửi `acknowledgePriceWarning: true` → `409 PRICE_WARNING_ACK_REQUIRED`, không trừ đồng nào.
- App hiện khung cảnh báo kèm ô xác nhận. Mốc khách xác nhận lưu ở `priceWarningAcknowledgedAt`.

**4. Lúc giải ngân, engine chống gian lận dùng cùng ngưỡng** (`estimate_inflation`).

**Thay đổi phá vỡ:** app bản cũ (chưa cập nhật thẻ duyệt báo giá) sẽ nhận 409 khi khách duyệt một báo giá có cảnh báo. App hiện thông báo lỗi, khách không bị trừ tiền.

## 6. Kiểm thử đầu-cuối

```bash
npm run test:e2e   # hoặc npm test (gồm cả)
```

**Cách bộ đầu-cuối chạy:**
- Dựng toàn bộ backend (`createApp`, mọi route thật) ngay trong tiến trình test, seed bằng chính module của `seed:demo`.
- Chỉ thay những gì nằm ngoài backend: Firestore (bản giả trong bộ nhớ), Firebase Auth (token `e2e.<uid>`), FCM, Gemini (chặn ở tầng `fetch`), kho tài khoản Admin.
- Mọi kịch bản có tiền đều kiểm **bảo toàn tiền:** thay đổi ví khách + ví thợ + tổng thu của sàn (`platform_ledger`) = 0.

**Vòng đời (`tests/e2e/lifecycle.e2e.test.js`):**
1. Seed sẵn sàng: triệu chứng, Knowledge_Base, số dư; nạp ví mô phỏng có trần.
2. Đơn giá cố định trả bằng ví: đặt → nhận → xuất phát → check-in → sửa → mã OTP → đóng. Kiểm giải ngân, phạt SOP, bảo hành 30 ngày, đánh giá (rating do server tính).
3. Đơn chẩn đoán trả tiền mặt: phí kiểm tra, checklist, báo giá theo bảng giá, ký quỹ 25%, phần tiền mặt còn lại.
4. Tranh chấp: tiền đóng băng, mã OTP không còn giải ngân được. Tài chính không phân xử được; Vận hành phân xử SPLIT; có nhật ký.
5. Rút tiền: trừ ví ngay, chặn yêu cầu trùng; Hỗ trợ không được duyệt; duyệt có mã giao dịch; không xử lý được hai lần; từ chối thì hoàn tiền.
6. Tự xác nhận sau 24h (bộ hẹn giờ): 23h chưa giải ngân, 25h thì giải ngân.
7. Khách hủy sau khi thợ đến: phí kiểm tra về thợ (trừ hoa hồng); Admin thấy tín hiệu Lớp 4.
8. Đồng bộ custom claim vai trò.

**Tấn công (`tests/e2e/attacks.e2e.test.js`):**

| Kịch bản | Kỳ vọng đã kiểm |
|---|---|
| Vượt quyền | Thiếu/giả token → 401<br>Khách tự nhận đơn → 403 `ROLE_NOT_ALLOWED`<br>Thợ chưa duyệt → 403 `TECHNICIAN_NOT_APPROVED`<br>Token Firebase gọi API Admin → 401<br>Hỗ trợ sửa cấu hình tiền hay khóa người dùng → 403<br>Tài khoản bị khóa → 403 `ACCOUNT_SUSPENDED` ngay (token vẫn còn hạn) |
| Truy cập đơn người khác | Xem tiền, lấy mã, mở tranh chấp, check-in hộ → bị chặn |
| Tự nghiệm thu | API cũ `PUT /status CLOSED` không đóng được đơn<br>Thợ không lấy được mã, không tự ký nghiệm thu<br>Khách hoặc thợ khác cầm mã cũng không giải ngân được; tiền vẫn trong escrow |
| Check-in giả | Đứng xa ~800 m, vị trí giả, GPS sai số 150 m → bị từ chối kèm khoảng cách; đơn vẫn "Đang đến"; Admin thấy 3 tín hiệu |
| Dùng lại ảnh tem | Cùng ảnh và serial cho đơn của khách khác → 409 `fraud_review_required`, tiền vẫn giữ<br>Admin thấy trong hàng đợi, duyệt xong thì nhập lại mã được |
| Đôn giá | 6 dòng công hoặc 9.000.000đ một dòng → 400<br>Báo giá gấp 2,43 lần → `PRICE_SPIKE_EXTREME`<br>Duyệt thiếu xác nhận → 409, không trừ tiền<br>Có xác nhận → engine chặn giải ngân |
| Dò mã OTP | Sai 4 lần → còn 4/3/2/1 lượt<br>Lần 5 → 423 khóa; mã đúng cũng bị khóa<br>Khách thấy mã đang khóa; Admin thấy `OTP_BRUTE_FORCE` |

**Giới hạn:**
- Firestore giả không kiểm Rules, index hay tranh chấp ghi đồng thời. Rules được kiểm tĩnh ở `rulesStatic.test.js` và kiểm thật khi chạy app trên emulator (mục 2).
- Kịch bản "lách SĐT trong chat" chưa có, vì bộ lọc chat chưa được làm (Phase 2B).

## 7. Phát hiện nhưng CHƯA sửa (cần bạn quyết định)

1. **Phạt SOP với đơn thiếu ảnh SOP.** Đơn không nộp ảnh đồng phục / bạt lót / dọn dẹp bị chấm điểm thấp (đơn thử: 40/100) và phạt 5% giá đơn. App hiện vẫn cho chọn ảnh từ thư viện (Phase 3). Cần chốt: giữ mức phạt, hay chỉ cảnh báo cho tới khi có ảnh chụp tại chỗ có watermark (Phase 2B).
2. **`sopSuspendedUntil` (tạm khóa 24h sau vi phạm SOP) được ghi nhưng không nơi nào kiểm.** Thợ vẫn nhận đơn bình thường. Bật kiểm ở bước nhận đơn sẽ chặn thợ ngay sau lần phạt đầu tiên, nên cần chốt cùng mục 1.
3. **Thợ nào đã duyệt cũng nhận được mọi đơn đang chờ,** không chỉ đơn được mời. Đúng ý đồ "chợ mở", hay chỉ cho thợ trong danh sách mời?

## 8. Chưa làm

Firebase App Check, lọc SĐT/Zalo trong chat, ảnh chứng cứ có watermark/hash, VNPay/MoMo, màn nộp KYC, bảng mã lỗi theo hãng/model.
