// Các nút điều khiển nổi trên bản đồ: lọc dịch vụ, zoom, làm mới,
// định vị, heatmap, hỗ trợ khẩn cấp.
part of '../technician_home_map_screen.dart';

class _MapFloatingControls extends StatelessWidget {
  const _MapFloatingControls({
    required this.zoom,
    required this.onZoomIn,
    required this.onZoomOut,
    required this.onRefresh,
    required this.onRecenter,
  });

  final ValueListenable<double> zoom;
  final VoidCallback onZoomIn;
  final VoidCallback onZoomOut;
  final VoidCallback onRefresh;
  final VoidCallback onRecenter;

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<TechnicianMapProvider>();

    // Stack không chặn cử chỉ ở vùng trống → bản đồ bên dưới vẫn kéo/zoom được.
    return Stack(
      children: [
        // Góc trên phải: lọc dịch vụ
        Positioned(
          top: 12,
          right: 12,
          child: _ServiceFilterDropdown(
            value: provider.serviceFilter,
            onChanged: provider.setServiceFilter,
          ),
        ),
        // Cạnh trái: zoom + làm mới
        Positioned(
          top: 12,
          left: 12,
          child: _ControlPanel(
            children: [
              _ControlButton(icon: Icons.add, tooltip: 'Phóng to', onTap: onZoomIn),
              ValueListenableBuilder<double>(
                valueListenable: zoom,
                builder: (_, z, _) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Text(
                    z.toStringAsFixed(1),
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: _kTextMuted,
                    ),
                  ),
                ),
              ),
              _ControlButton(icon: Icons.remove, tooltip: 'Thu nhỏ', onTap: onZoomOut),
              const SizedBox(width: 28, child: Divider(height: 9)),
              provider.isRefreshing
                  ? const SizedBox(
                      width: 40,
                      height: 40,
                      child: Padding(
                        padding: EdgeInsets.all(11),
                        child: CircularProgressIndicator(strokeWidth: 2.2, color: _kPrimary),
                      ),
                    )
                  : _ControlButton(
                      icon: Icons.refresh,
                      tooltip: 'Làm mới danh sách đơn',
                      color: _kPrimary,
                      onTap: provider.isAvailable ? onRefresh : null,
                    ),
            ],
          ),
        ),
        // Cạnh phải: định vị, heatmap, khẩn cấp
        Positioned(
          top: 68,
          right: 12,
          child: Column(
            children: [
              _RoundFab(
                tooltip: 'Về vị trí của tôi',
                onTap: onRecenter,
                child: const Icon(Icons.my_location, color: _kPrimary, size: 22),
              ),
              const SizedBox(height: 10),
              _RoundFab(
                tooltip: provider.showHeatmap ? 'Tắt khu vực nhu cầu cao' : 'Xem khu vực nhu cầu cao',
                background: provider.showHeatmap ? _kOrange : Colors.white,
                onTap: provider.toggleHeatmap,
                child: Icon(
                  Icons.local_fire_department,
                  color: provider.showHeatmap ? Colors.white : _kOrange,
                  size: 22,
                ),
              ),
              const SizedBox(height: 10),
              _RoundFab(
                tooltip: 'Hỗ trợ khẩn cấp',
                background: const Color(0xFFE53935),
                onTap: () => _showEmergencySheet(context),
                child: const Text(
                  '!',
                  style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  void _showEmergencySheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        final hotline = AppConfig.supportHotline;
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.warning_amber_rounded, color: Color(0xFFE53935)),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Hỗ trợ khẩn cấp',
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                const Text(
                  'Dùng khi gặp sự cố an toàn, tai nạn hoặc tranh chấp với khách tại hiện trường.',
                  style: TextStyle(fontSize: 13, color: _kTextMuted),
                ),
                const SizedBox(height: 8),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const CircleAvatar(
                    backgroundColor: Color(0xFFE3F2FF),
                    child: Icon(Icons.support_agent, color: _kPrimary),
                  ),
                  title: const Text('Gọi tổng đài App Thuê Thợ'),
                  subtitle: Text(hotline.isEmpty ? 'Chưa cấu hình số tổng đài' : hotline),
                  enabled: hotline.isNotEmpty,
                  onTap: () {
                    Navigator.pop(ctx);
                    _launchExternal(context, Uri(scheme: 'tel', path: hotline),
                        'Không thể thực hiện cuộc gọi');
                  },
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const CircleAvatar(
                    backgroundColor: Color(0xFFFFEBEE),
                    child: Icon(Icons.local_hospital, color: Color(0xFFE53935)),
                  ),
                  title: const Text('Cấp cứu 115'),
                  onTap: () {
                    Navigator.pop(ctx);
                    _launchExternal(context, Uri(scheme: 'tel', path: '115'),
                        'Không thể thực hiện cuộc gọi');
                  },
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const CircleAvatar(
                    backgroundColor: Color(0xFFE8EAF6),
                    child: Icon(Icons.local_police, color: Color(0xFF3949AB)),
                  ),
                  title: const Text('Cảnh sát 113'),
                  onTap: () {
                    Navigator.pop(ctx);
                    _launchExternal(context, Uri(scheme: 'tel', path: '113'),
                        'Không thể thực hiện cuộc gọi');
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _ServiceFilterDropdown extends StatelessWidget {
  const _ServiceFilterDropdown({required this.value, required this.onChanged});

  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    // Giới hạn bề rộng theo màn hình để không đè lên cụm nút bên trái.
    final width = math.min(180.0, MediaQuery.sizeOf(context).width * 0.48);
    return Container(
      width: width,
      height: 44,
      padding: const EdgeInsets.only(left: 12, right: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 6, offset: Offset(0, 2))],
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: value,
          isExpanded: true,
          borderRadius: BorderRadius.circular(12),
          icon: const Icon(Icons.filter_list, color: _kPrimary, size: 20),
          style: const TextStyle(fontSize: 13, color: _kTextDark, fontWeight: FontWeight.w600),
          items: [
            for (final f in TechnicianMapProvider.serviceFilters)
              DropdownMenuItem(
                value: f,
                child: Text(f, maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: (v) {
            if (v != null) onChanged(v);
          },
        ),
      ),
    );
  }
}

class _ControlPanel extends StatelessWidget {
  const _ControlPanel({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 2),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 6, offset: Offset(0, 2))],
      ),
      child: Column(mainAxisSize: MainAxisSize.min, children: children),
    );
  }
}

class _ControlButton extends StatelessWidget {
  const _ControlButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.color = _kTextDark,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: SizedBox(
          width: 40,
          height: 40,
          child: Icon(icon, size: 22, color: onTap == null ? Colors.grey.shade400 : color),
        ),
      ),
    );
  }
}

class _RoundFab extends StatelessWidget {
  const _RoundFab({
    required this.tooltip,
    required this.onTap,
    required this.child,
    this.background = Colors.white,
  });

  final String tooltip;
  final VoidCallback onTap;
  final Widget child;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: background,
        shape: const CircleBorder(),
        elevation: 4,
        shadowColor: Colors.black38,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(width: 44, height: 44, child: Center(child: child)),
        ),
      ),
    );
  }
}
