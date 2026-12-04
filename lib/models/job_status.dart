// lib/models/job_status.dart
// ============================================================
// TRẠNG THÁI ĐƠN CHUẨN (khớp backend modules/orders/orderStatus.js, Phase 2A-2).
//
//   PENDING → ACCEPTED → EN_ROUTE → ARRIVED_INSPECTING → QUOTED_WAITING_APPROVAL
//          → IN_PROGRESS → COMPLETED_PENDING_CONFIRM → CLOSED   (hoặc CANCELLED / DISPUTED)
//
// Dữ liệu cũ (chưa chạy migrate:jobs) có thể còn giá trị viết thường ('pending', 'completed'...):
// JobStatus.normalize() chuyển mọi giá trị về trạng thái chuẩn để màn hình so sánh an toàn.
// ============================================================
class JobStatus {
  JobStatus._();

  static const pending = 'PENDING';
  static const accepted = 'ACCEPTED';
  static const enRoute = 'EN_ROUTE';
  static const arrivedInspecting = 'ARRIVED_INSPECTING';
  static const quotedWaitingApproval = 'QUOTED_WAITING_APPROVAL';
  static const inProgress = 'IN_PROGRESS';
  static const completedPendingConfirm = 'COMPLETED_PENDING_CONFIRM';
  static const closed = 'CLOSED';
  static const cancelled = 'CANCELLED';
  static const disputed = 'DISPUTED';

  static const all = [
    pending, accepted, enRoute, arrivedInspecting, quotedWaitingApproval,
    inProgress, completedPendingConfirm, closed, cancelled, disputed,
  ];

  static const _legacy = {
    'pending': pending,
    'accepted': accepted,
    'on_the_way': enRoute,
    'arrived': arrivedInspecting,
    'checking': arrivedInspecting,
    'in_progress': inProgress,
    'completed': closed,
    'cancelled': cancelled,
    'no_technician_found': cancelled,
  };

  /// Giá trị dùng cho truy vấn Firestore `whereIn` khi dữ liệu còn lẫn giá trị cũ.
  static const pendingValues = [pending, 'pending'];
  static const closedValues = [closed, 'completed'];

  /// Chuẩn hóa mọi giá trị (cũ/mới, hoa/thường) về trạng thái chuẩn. Không nhận ra → PENDING.
  static String normalize(dynamic value) {
    final raw = (value ?? '').toString().trim();
    if (all.contains(raw)) return raw;
    final upper = raw.toUpperCase();
    if (all.contains(upper)) return upper;
    return _legacy[raw.toLowerCase()] ?? pending;
  }

  static bool isClosed(dynamic s) => normalize(s) == closed;
  static bool isCancelled(dynamic s) => normalize(s) == cancelled;
  static bool isTerminal(dynamic s) => isClosed(s) || isCancelled(s);
  static bool isActive(dynamic s) => !isTerminal(s) && normalize(s) != pending;

  /// Thợ đã ở hiện trường (hoặc sau đó).
  static bool isAtSite(dynamic s) => const [
        arrivedInspecting, quotedWaitingApproval, inProgress, completedPendingConfirm, disputed,
      ].contains(normalize(s));

  /// Khách/thợ còn được hủy trực tiếp (sau IN_PROGRESS phải mở tranh chấp).
  static bool canCancel(dynamic s) => const [
        pending, accepted, enRoute, arrivedInspecting, quotedWaitingApproval,
      ].contains(normalize(s));

  /// Khách được mở tranh chấp ở các trạng thái này.
  static bool customerCanDispute(dynamic s) => const [
        arrivedInspecting, quotedWaitingApproval, inProgress, completedPendingConfirm,
      ].contains(normalize(s));

  /// Thợ được mở tranh chấp ở các trạng thái này (khi chờ nghiệm thu chỉ khách/Admin được mở).
  static bool technicianCanDispute(dynamic s) => const [
        arrivedInspecting, quotedWaitingApproval, inProgress,
      ].contains(normalize(s));

  static const _labels = {
    pending: 'Đang tìm thợ',
    accepted: 'Đã có thợ nhận',
    enRoute: 'Thợ đang tới',
    arrivedInspecting: 'Thợ đã đến, đang kiểm tra',
    quotedWaitingApproval: 'Chờ duyệt báo giá',
    inProgress: 'Đang sửa chữa',
    completedPendingConfirm: 'Chờ nghiệm thu',
    closed: 'Hoàn tất',
    cancelled: 'Đã hủy',
    disputed: 'Đang tranh chấp',
  };

  static String label(dynamic s) => _labels[normalize(s)] ?? 'Không rõ';
}
