// Tab "ĐANG LÀM": danh sách đơn thợ đã nhận + cập nhật tiến độ
// (Đang di chuyển → Đã đến nơi → Hoàn thành).
part of '../technician_home_map_screen.dart';

class _ActiveOrdersList extends StatelessWidget {
  const _ActiveOrdersList({required this.onBrowseNearby});

  final VoidCallback onBrowseNearby;

  @override
  Widget build(BuildContext context) {
    final orders = context.watch<TechnicianMapProvider>().activeOrders;

    if (orders.isEmpty) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.assignment_turned_in_outlined, size: 72, color: Colors.grey.shade400),
              const SizedBox(height: 12),
              const Text(
                'Chưa có đơn đang làm',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: _kTextDark),
              ),
              const SizedBox(height: 4),
              const Text(
                'Nhận đơn ở tab "ĐƠN QUANH ĐÂY" để bắt đầu.',
                textAlign: TextAlign.center,
                style: TextStyle(color: _kTextMuted),
              ),
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: onBrowseNearby,
                icon: const Icon(Icons.map_outlined),
                label: const Text('Xem đơn quanh đây'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: _kPrimary,
                  side: const BorderSide(color: _kPrimary),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.all(12),
      itemCount: orders.length,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (_, i) => _ActiveOrderCard(key: ValueKey(orders[i].id), order: orders[i]),
    );
  }
}

class _ActiveOrderCard extends StatelessWidget {
  const _ActiveOrderCard({super.key, required this.order});

  final OrderModel order;

  static String _statusText(String status) {
    switch (status) {
      case JobStatus.accepted:
        return 'Đã nhận đơn';
      case JobStatus.enRoute:
        return 'Đang di chuyển';
      case JobStatus.arrivedInspecting:
        return 'Đã đến nơi';
      case JobStatus.quotedWaitingApproval:
        return 'Chờ khách duyệt giá';
      case JobStatus.inProgress:
        return 'Đang sửa chữa';
      case JobStatus.completedPendingConfirm:
        return 'Chờ nghiệm thu';
      case JobStatus.disputed:
        return 'Đang tranh chấp';
      default:
        return JobStatus.label(status);
    }
  }

  static Color _statusColor(String status) {
    switch (status) {
      case JobStatus.accepted:
        return _kPrimary;
      case JobStatus.enRoute:
        return _kOrange;
      default:
        return _kTeal;
    }
  }

  void _openProgress(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => JobProgressScreen(jobId: order.id, jobData: order.raw),
      ),
    );
  }

  Future<void> _advance(BuildContext context) async {
    if (TechnicianMapProvider.nextStatus(order.status) == null) {
      // Đến nơi rồi: SOP, báo giá, báo hoàn thành, mã nghiệm thu đều ở JobProgressScreen.
      _openProgress(context);
      return;
    }
    final provider = context.read<TechnicianMapProvider>();
    final messenger = ScaffoldMessenger.of(context);
    final wasAccepted = order.status == JobStatus.accepted;

    final result = await provider.advanceStatus(order.id);
    if (!context.mounted) return;

    if (result.ok) {
      final d = result.data['distanceM'];
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            backgroundColor: _kOnline,
            content: Text(
              wasAccepted
                  ? 'Đã báo khách: bạn đang trên đường tới.'
                  : 'Đã xác nhận có mặt tại nhà khách${d != null ? ' (cách $d m)' : ''}.',
            ),
          ),
        );
      return;
    }

    if (!wasAccepted) {
      // Check-in bị chặn (sai vị trí, GPS kém, vị trí giả lập...) → giải thích rõ.
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          scrollable: true, // nội dung dài vẫn cuộn được trên màn hình thấp
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Text(
            result.code == 'GEOFENCE_TOO_FAR' ? 'Bạn chưa ở đúng địa chỉ' : 'Chưa xác nhận được vị trí',
          ),
          content: Text(result.message ?? 'Không thể xác nhận vị trí, vui lòng thử lại.'),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Đã hiểu'))],
        ),
      );
      return;
    }
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: Colors.red.shade600,
          content: Text(result.message ?? 'Không cập nhật được, vui lòng thử lại'),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final busy = context.select<TechnicianMapProvider, bool>((p) => p.isBusy(order.id));
    final statusColor = _statusColor(order.status);
    final isFinalStep = TechnicianMapProvider.nextStatus(order.status) == null;

    // Chạm vào thẻ → mở tiến trình đầy đủ (gọi/chat khách, hủy, tranh chấp...).
    return GestureDetector(
      onTap: () => _openProgress(context),
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: _floatingCardDecoration(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(child: _ServiceBadge(serviceName: order.serviceName)),
                const SizedBox(width: 8),
                AnimatedContainer(
                  duration: const Duration(milliseconds: 250),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    _statusText(order.status),
                    style: TextStyle(color: statusColor, fontSize: 12, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _ProgressSteps(step: TechnicianMapProvider.progressStep(order.status)),
            const SizedBox(height: 12),
            _InfoLine(
              icon: Icons.schedule,
              iconColor: _kTextMuted,
              text:
                  '${order.scheduledTime == null ? 'Cần ngay' : 'Hẹn: ${_formatSchedule(order.scheduledTime)}'}  •  '
                  '${_formatPrice(order.estimatedPrice)}  •  ${order.paymentMethod.label}',
            ),
            const SizedBox(height: 6),
            _InfoLine(icon: Icons.build_outlined, iconColor: _kTextMuted, text: order.description),
            const SizedBox(height: 6),
            _InfoLine(icon: Icons.location_on, iconColor: Colors.red, text: order.address.text),
            const SizedBox(height: 14),
            SizedBox(
              height: 48,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    flex: 3,
                    child: OutlinedButton(
                      onPressed: () => _launchExternal(
                        context,
                        Uri.parse(
                          'https://www.google.com/maps/dir/?api=1'
                          '&destination=${order.address.lat},${order.address.lng}',
                        ),
                        'Không mở được ứng dụng bản đồ',
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: _kPrimary,
                        side: BorderSide(color: Colors.grey.shade400),
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      child: const FittedBox(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.directions, size: 18),
                            SizedBox(width: 4),
                            Text('Chỉ đường', style: TextStyle(fontWeight: FontWeight.w600)),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 7,
                    child: ElevatedButton(
                      onPressed: busy ? null : () => _advance(context),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: isFinalStep ? _kOnline : _kPrimary,
                        foregroundColor: Colors.white,
                        disabledBackgroundColor: (isFinalStep ? _kOnline : _kPrimary).withValues(alpha: 0.6),
                        elevation: 0,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      child: busy
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white),
                            )
                          : FittedBox(
                              child: Text(
                                TechnicianMapProvider.actionLabel(order.status),
                                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                              ),
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Thanh tiến độ 3 bước: Di chuyển → Đến nơi → Hoàn thành.
class _ProgressSteps extends StatelessWidget {
  const _ProgressSteps({required this.step});

  /// 0 = vừa nhận, 1 = đang di chuyển, 2 = đã đến nơi, 3 = hoàn thành.
  final int step;

  static const _labels = ['Di chuyển', 'Đến nơi', 'Hoàn thành'];

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var i = 0; i < _labels.length; i++) ...[
          Expanded(
            child: Column(
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  width: 26,
                  height: 26,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: i < step ? _kOnline : (i == step ? _kPrimary : Colors.grey.shade300),
                  ),
                  child: Icon(
                    i < step ? Icons.check : Icons.circle,
                    size: i < step ? 16 : 8,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _labels[i],
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: i <= step ? FontWeight.w700 : FontWeight.w500,
                    color: i <= step ? _kTextDark : _kTextMuted,
                  ),
                ),
              ],
            ),
          ),
          if (i < _labels.length - 1)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 18),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  height: 3,
                  decoration: BoxDecoration(
                    color: i < step ? _kOnline : Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            ),
        ],
      ],
    );
  }
}
