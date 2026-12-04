// Thẻ đơn hàng nổi phía dưới bản đồ, bảng chi tiết đơn, thẻ trống và
// thông báo ngoại tuyến.
part of '../technician_home_map_screen.dart';

BoxDecoration _floatingCardDecoration() => BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.15),
          blurRadius: 16,
          offset: const Offset(0, 4),
        ),
      ],
    );

class _OrderBottomCard extends StatelessWidget {
  const _OrderBottomCard({
    super.key,
    required this.order,
    required this.busy,
    required this.onDetail,
    required this.onAccept,
  });

  final OrderModel order;
  final bool busy;
  final VoidCallback onDetail;
  final VoidCallback onAccept;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.all(12),
      decoration: _floatingCardDecoration(),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Dòng 1: loại dịch vụ + giờ hẹn
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(child: _ServiceBadge(serviceName: order.serviceName)),
                  const SizedBox(width: 8),
                  _ScheduleBadge(time: order.scheduledTime),
                ],
              ),
              const SizedBox(height: 12),
              // Dòng 2: khoảng cách • thu nhập • thanh toán
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 6,
                runSpacing: 4,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.near_me, size: 16, color: _kTextMuted),
                      const SizedBox(width: 3),
                      Text(
                        '${_formatKm(order.distanceKm)} km',
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: _kTextDark,
                        ),
                      ),
                    ],
                  ),
                  const _Dot(),
                  Text(
                    _formatPrice(order.estimatedPrice),
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: _kOrange,
                    ),
                  ),
                  const _Dot(),
                  Text(
                    order.paymentMethod.label,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: order.paymentMethod == PaymentMethod.cash ? _kOnline : _kPrimary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              // Dòng 3: mô tả sự cố
              _InfoLine(
                icon: Icons.build_outlined,
                iconColor: _kTextMuted,
                text: order.description,
                // Có chip thông số thì mô tả còn 1 dòng để thẻ không cao thêm (bảng chi tiết hiện đủ).
                maxLines: order.nameplate != null ? 1 : 2,
              ),
              // Thông số tem khách đã chụp (nếu có): thợ biết trước model để mang linh kiện.
              if (order.nameplate != null) ...[
                const SizedBox(height: 6),
                NameplateChip(fields: order.nameplate!),
              ],
              const SizedBox(height: 8),
              // Dòng 4: địa chỉ
              _InfoLine(
                icon: Icons.location_on,
                iconColor: Colors.red,
                text: order.address.text,
              ),
              if (order.isScheduled && order.depositAmount > 0) ...[
                const SizedBox(height: 8),
                _InfoLine(
                  icon: Icons.account_balance_wallet_outlined,
                  iconColor: _kOrange,
                  text: 'Đơn đặt lịch: cần cọc ${_formatVnd(order.depositAmount)} khi nhận',
                  maxLines: 1,
                ),
              ],
              const SizedBox(height: 14),
              // Dòng 5: hành động (30% / 70%)
              SizedBox(
                height: 48,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      flex: 3,
                      child: OutlinedButton(
                        onPressed: onDetail,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: _kTextDark,
                          side: BorderSide(color: Colors.grey.shade400),
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        child: const FittedBox(
                          child: Text('Chi tiết', style: TextStyle(fontWeight: FontWeight.w600)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 7,
                      child: ElevatedButton(
                        onPressed: busy ? null : onAccept,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _kPrimary,
                          foregroundColor: Colors.white,
                          disabledBackgroundColor: _kPrimary.withValues(alpha: 0.6),
                          elevation: 0,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        child: busy
                            ? const SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.5,
                                  color: Colors.white,
                                ),
                              )
                            : const FittedBox(
                                child: Text(
                                  'Nhận đơn',
                                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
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
      ),
    );
  }
}

class _ServiceBadge extends StatelessWidget {
  const _ServiceBadge({required this.serviceName});

  final String serviceName;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF4CC),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(_serviceIcon(serviceName), size: 16, color: const Color(0xFF8A6500)),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              serviceName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: Color(0xFF8A6500),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ScheduleBadge extends StatelessWidget {
  const _ScheduleBadge({required this.time});

  /// null = khách cần thợ ngay.
  final DateTime? time;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFFE53935),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        time == null ? 'Cần ngay' : 'Hẹn: ${_formatSchedule(time)}',
        maxLines: 1,
        style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
      ),
    );
  }
}

class _InfoLine extends StatelessWidget {
  const _InfoLine({
    required this.icon,
    required this.iconColor,
    required this.text,
    this.maxLines = 2,
  });

  final IconData icon;
  final Color iconColor;
  final String text;
  final int? maxLines;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: Icon(icon, size: 18, color: iconColor),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            maxLines: maxLines,
            overflow: maxLines == null ? null : TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 14, color: _kTextDark, height: 1.3),
          ),
        ),
      ],
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot();

  @override
  Widget build(BuildContext context) =>
      const Text('•', style: TextStyle(color: _kTextMuted, fontSize: 14));
}

// ── Bảng chi tiết đơn ────────────────────────────────────────

class _OrderDetailSheet extends StatelessWidget {
  const _OrderDetailSheet({required this.order, required this.onAccept, required this.onSkip});

  final OrderModel order;
  final VoidCallback onAccept;
  final VoidCallback onSkip;

  @override
  Widget build(BuildContext context) {
    final online = context.watch<TechnicianMapProvider>().isAvailable;
    final t = order.scheduledTime;
    final fullDate = t == null
        ? 'Cần thợ ngay'
        : '${_two(t.hour)}:${_two(t.minute)}, ${_two(t.day)}/${_two(t.month)}/${t.year}';

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.85),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(child: _ServiceBadge(serviceName: order.serviceName)),
                  const SizedBox(width: 8),
                  Text('Mã: ${order.id}', style: const TextStyle(color: _kTextMuted, fontSize: 12)),
                ],
              ),
              const SizedBox(height: 16),
              _DetailRow(label: 'Giờ hẹn', value: fullDate),
              _DetailRow(label: 'Khoảng cách', value: '${_formatKm(order.distanceKm)} km'),
              _DetailRow(
                label: 'Thu nhập dự kiến',
                value: _formatPrice(order.estimatedPrice),
                valueStyle: const TextStyle(
                  color: _kOrange,
                  fontWeight: FontWeight.w800,
                  fontSize: 16,
                ),
              ),
              _DetailRow(label: 'Thanh toán', value: order.paymentMethod.label),
              if (order.customerName.isNotEmpty)
                _DetailRow(label: 'Khách hàng', value: order.customerName),
              if (order.isScheduled && order.depositAmount > 0)
                _DetailRow(label: 'Tiền cọc khi nhận', value: _formatVnd(order.depositAmount)),
              if (order.isDiagnostic)
                const Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Text(
                    'Đơn chẩn đoán: bạn kiểm tra tại nhà rồi gửi báo giá, khách duyệt mới bắt đầu sửa.',
                    style: TextStyle(fontSize: 12, color: _kTextMuted),
                  ),
                ),
              const Divider(height: 24),
              const Text('Mô tả sự cố',
                  style: TextStyle(fontWeight: FontWeight.bold, color: _kTextDark)),
              const SizedBox(height: 6),
              _InfoLine(
                icon: Icons.build_outlined,
                iconColor: _kTextMuted,
                text: order.description,
                maxLines: null,
              ),
              if (order.nameplate != null) ...[
                const SizedBox(height: 14),
                const Text('Thông số thiết bị (khách chụp tem)',
                    style: TextStyle(fontWeight: FontWeight.bold, color: _kTextDark)),
                const SizedBox(height: 8),
                NameplateDetailsCard(
                  key: const Key('order-detail-nameplate'),
                  // Chưa nhận đơn → không hiện serial; xem đủ sau khi nhận ở màn tiến độ.
                  fields: order.isPending ? order.nameplate!.withoutSerial() : order.nameplate!,
                ),
              ],
              const SizedBox(height: 14),
              const Text('Địa chỉ khách hàng',
                  style: TextStyle(fontWeight: FontWeight.bold, color: _kTextDark)),
              const SizedBox(height: 6),
              _InfoLine(
                icon: Icons.location_on,
                iconColor: Colors.red,
                text: order.address.text,
                maxLines: null,
              ),
              const SizedBox(height: 4),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => _launchExternal(
                    context,
                    Uri.parse(
                      'https://www.google.com/maps/dir/?api=1'
                      '&destination=${order.address.lat},${order.address.lng}',
                    ),
                    'Không mở được ứng dụng bản đồ',
                  ),
                  icon: const Icon(Icons.directions, size: 18),
                  label: const Text('Xem đường đi'),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 48,
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: online && order.isPending ? onAccept : null,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _kPrimary,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  child: FitText(
                    online ? 'Nhận đơn' : 'Bật trực tuyến để nhận đơn',
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Center(
                child: TextButton(
                  onPressed: onSkip,
                  style: TextButton.styleFrom(foregroundColor: Colors.red),
                  child: const Text('Bỏ qua đơn này'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value, this.valueStyle});

  final String label;
  final String value;
  final TextStyle? valueStyle;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 130,
            child: Text(label, style: const TextStyle(color: _kTextMuted, fontSize: 14)),
          ),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: valueStyle ??
                  const TextStyle(
                    color: _kTextDark,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Thẻ trống & ngoại tuyến ──────────────────────────────────

class _EmptyNearbyCard extends StatelessWidget {
  const _EmptyNearbyCard({super.key, required this.refreshing, required this.onRefresh});

  final bool refreshing;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.all(12),
      padding: const EdgeInsets.all(16),
      decoration: _floatingCardDecoration(),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: _kPrimary.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.search_off, color: _kPrimary),
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Chưa có đơn phù hợp quanh đây',
                    style: TextStyle(fontWeight: FontWeight.bold, color: _kTextDark)),
                SizedBox(height: 2),
                Text('Thử đổi bộ lọc dịch vụ hoặc làm mới danh sách.',
                    style: TextStyle(fontSize: 13, color: _kTextMuted)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          refreshing
              ? const SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(strokeWidth: 2.5, color: _kPrimary),
                )
              : IconButton(
                  onPressed: onRefresh,
                  icon: const Icon(Icons.refresh, color: _kPrimary),
                  tooltip: 'Làm mới',
                ),
        ],
      ),
    );
  }
}

class _OfflineNotice extends StatelessWidget {
  const _OfflineNotice({super.key, required this.onGoOnline, this.saving = false});

  final VoidCallback onGoOnline;
  final bool saving;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.all(12),
      padding: const EdgeInsets.all(16),
      decoration: _floatingCardDecoration(),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: Colors.grey.shade200, shape: BoxShape.circle),
                child: Icon(Icons.power_settings_new, color: Colors.grey.shade700),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('Bạn đang ngoại tuyến',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: _kTextDark)),
                    SizedBox(height: 2),
                    Text('Bật trực tuyến để nhận đơn sửa chữa quanh bạn.',
                        style: TextStyle(fontSize: 13, color: _kTextMuted)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton.icon(
              onPressed: saving ? null : onGoOnline,
              style: ElevatedButton.styleFrom(
                backgroundColor: _kOnline,
                disabledBackgroundColor: _kOnline.withValues(alpha: 0.6),
                disabledForegroundColor: Colors.white,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              icon: const Icon(Icons.wifi_tethering),
              label: const FitText('Bật trực tuyến',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            ),
          ),
        ],
      ),
    );
  }
}
