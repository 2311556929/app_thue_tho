# Phase 3 — App Flutter chạy với backend escrow / OTP / máy trạng thái

Phạm vi bản này: sửa các chỗ app **bắt buộc phải đổi** để chạy đúng với backend Phase 2A-2
(mục 5 "Thay đổi phá vỡ" trong `appthuetho-backend/docs/PHASE_2A2.md`), cộng các màn hình mới cho
nghiệm thu bằng mã OTP/QR, check-in GPS, tranh chấp và rút tiền qua server.

> **Chưa được biên dịch.** Môi trường làm việc không có Flutter SDK và không tải được pub.dev,
> nên mọi thay đổi chỉ được rà soát tĩnh (import, tên hàm/trường, cân bằng ngoặc, khai báo trùng).
> Hãy chạy `flutter pub get` và `flutter analyze` trên máy bạn trước khi build; nếu có lỗi, gửi lại log.

## 1. Cài đặt

1. `flutter pub get` — thêm 2 gói: `qr_flutter ^4.1.0` (khách hiển thị mã QR) và `mobile_scanner ^7.2.0` (thợ quét QR).
2. Android: đã có quyền `CAMERA`. Nếu build báo lỗi `minSdkVersion` do `mobile_scanner`, nâng `minSdk` trong `android/app/build.gradle` theo đúng con số trong thông báo lỗi.
3. iOS (zip hiện không có thư mục `ios/`): thêm `NSCameraUsageDescription` vào `Info.plist` khi tạo lại.
4. Backend phải là bản **2A-2 mới nhất** (có `warrantyDays` ở API hoàn thành).

## 2. Đã sửa gì

| Khu vực | Trước | Sau |
|---|---|---|
| Trạng thái đơn | So sánh chuỗi cũ (`'completed'`, `'on_the_way'`…) rải rác | `lib/models/job_status.dart`: trạng thái chuẩn + `normalize()` nhận cả giá trị cũ; nhãn/màu/biểu tượng trong `AppColors` có thêm khóa mới. Truy vấn Firestore dùng `whereIn` gồm cả giá trị cũ và mới |
| Lỗi API | Chỉ có `statusCode` + `message` | `ApiException` thêm `code` và `details` (vd `distanceM`, `attemptsLeft`, `requiredAmount`) — tương thích ngược |
| `JobService` | Đổi trạng thái qua `PUT /status` | Hàm riêng cho từng bước: `enRoute`, `checkIn`, `startWork`, `completeWork(warrantyDays)`, `getCompletionCode`, `confirmOtp`, `cancelJobWithReason`, `openDispute`, `getJobMoney`. Tên hàm cũ vẫn còn (gọi sang hàm mới) |
| Màn tiến trình của thợ | Bấm vào bước để nhảy trạng thái; tự ghi `status: arrived` lên Firestore (bị Rules chặn); "Hoàn thành" cần chữ ký khách | Theo dõi đơn realtime; mỗi trạng thái có **một** nút chính: Xuất phát → Check-in GPS → Bắt đầu sửa / Báo giá → Báo đã sửa xong (nhập số ngày bảo hành) → **Nhập mã nghiệm thu**. Có nút Hủy đơn / Báo sự cố đúng theo quyền của máy trạng thái |
| Check-in GPS | Chỉ gửi lat/lng | Gửi thêm `accuracy` và `isMocked`; bị từ chối (xa > 100 m, GPS kém, vị trí giả) thì hiện lý do + khoảng cách |
| Nghiệm thu | Thợ mời khách ký trên máy thợ | **Khách**: màn `CompletionCodeScreen` hiện mã 6 số + QR, đếm ngược thời gian tự xác nhận, nút mở tranh chấp, tự đóng khi thợ nhập đúng. **Thợ**: màn `CompletionOtpScreen` nhập mã hoặc quét QR, báo số lần thử còn lại / khóa / đối soát gian lận, hiện tiền đã vào ví |
| Bảo hành | Thợ ghi thẳng `warrantyDays` vào đơn (bị Rules chặn) | Gửi kèm khi báo hoàn thành; bảo hành bắt đầu khi đơn đóng (backend) |
| Theo dõi đơn của khách | "Thanh toán ngay" giả lập: ghi `paymentStatus: paid` lên Firestore, MoMo/VNPay chỉ chờ 2 giây | Bỏ thanh toán giả. Khách chọn **Ví** (tiền giữ trong escrow) hoặc **Tiền mặt** khi đặt đơn hoặc khi duyệt báo giá. Theo dõi đơn có: Xem mã nghiệm thu, Hủy đơn (cảnh báo mất cọc / phí kiểm tra), Báo sự cố, Đánh giá thợ |
| Duyệt báo giá | Chỉ đồng ý/từ chối | Thêm chọn Ví/Tiền mặt; thiếu số dư thì gợi ý nạp tiền hoặc chọn tiền mặt |
| Ví thợ | App tự trừ `balance`, tự ghi `withdrawalRequests` + `walletTransactions` (bị Rules chặn) | `POST /api/wallet/withdrawals`; "Đã rút" tính từ các yêu cầu đã chuyển khoản (`PAID`); chặn gửi khi đang có yêu cầu chờ duyệt |
| Hồ sơ thợ | Còn hàm cho thợ tự sửa `rating` | Đã xóa (server tính lại rating sau mỗi đánh giá) |

Tệp mới: `lib/models/job_status.dart`, `lib/views/shared/job_action_sheets.dart`,
`lib/views/shared/completion_code_screen.dart`, `lib/views/provider/completion_otp_screen.dart`.

## 3. Kịch bản thử tay (trên 2 máy: khách + thợ)

| # | Thao tác | Kỳ vọng |
|---|---|---|
| 1 | Khách đặt đơn giá cố định, chọn **Ví**, ví không đủ tiền | Báo thiếu số dư, gợi ý nạp tiền hoặc chọn tiền mặt; đơn không được tạo |
| 2 | Nạp tiền, đặt lại | Đơn tạo, số dư khách giảm đúng giá đơn |
| 3 | Thợ nhận → Xuất phát → Check-in khi đứng xa nhà khách | Hộp thoại "Bạn chưa ở đúng địa chỉ" kèm khoảng cách |
| 4 | Đến đúng chỗ, check-in | Trạng thái "Đã đến" trên cả 2 máy |
| 5 | Bắt đầu sửa → Báo đã sửa xong (bảo hành 30 ngày) | Khách nhận thông báo; màn Theo dõi đơn có "Xem mã nghiệm thu" |
| 6 | Thợ nhập sai mã | "Mã không đúng. Còn N lần thử" |
| 7 | Thợ quét QR trên máy khách | Đơn đóng; máy thợ hiện tiền đã vào ví; máy khách hiện "Nghiệm thu thành công" |
| 8 | Đơn chẩn đoán, thợ ví trống, khách duyệt báo giá chọn **Tiền mặt** | Khách thấy báo thợ chưa đủ ký quỹ hoa hồng, gợi ý chọn Ví; đơn vẫn chờ duyệt |
| 9 | Khách bấm Hủy khi thợ đang sửa | Báo không hủy được, mời mở tranh chấp |
| 10 | Thợ rút 100.000đ | Số dư giảm ngay, có yêu cầu chờ duyệt; gửi thêm yêu cầu bị chặn |

## 4. Chưa làm (nói rõ để không hiểu nhầm)

1. **Trang Admin web** (`admin-appthuetho`) chưa sửa: chưa có màn duyệt rút tiền, Dispute Center, cấu hình escrow (API đã có, xem `PHASE_2A2.md` mục 6.3).
2. Ảnh chứng cứ SOP vẫn cho chọn từ thư viện, chưa có watermark/hash (Lớp 2 phần ảnh — thuộc Phase 2B).
3. Chat chưa lọc số điện thoại/Zalo (backend chưa có — Phase 2B).
4. AI Vision giữ nguyên màn quét tem hiện có (Gemini); chưa có chẩn đoán sơ bộ + khoảng giá theo hãng/model.
5. VNPay/MoMo chưa tích hợp; nạp ví vẫn là luồng hiện có của backend.
6. KYC thợ (CCCD, chứng chỉ) chưa có màn nộp hồ sơ.
7. `payment_screen.dart` (thanh toán sau giả lập) không còn được mở từ đâu nhưng chưa xóa file.
