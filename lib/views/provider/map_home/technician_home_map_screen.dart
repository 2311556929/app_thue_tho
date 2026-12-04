// lib/views/provider/map_home/technician_home_map_screen.dart
// ============================================================
// Màn hình nhận đơn dạng bản đồ cho thợ sửa chữa (tab "Nhận đơn" của ProviderMainScreen).
//
// Bố cục: Header cố định (avatar, trạng thái trực tuyến, TabBar)
//         + vùng nội dung theo tab:
//           • "ĐƠN QUANH ĐÂY": bản đồ + nút điều khiển nổi + thẻ đơn nổi phía dưới
//           • "ĐANG LÀM"     : đơn thợ đang phụ trách + nút cập nhật tiến độ
//
// Dữ liệu thật qua TechnicianMapProvider → TechnicianJobsRepository (Firestore + backend).
// Từ bước "đã đến nơi" trở đi, thẻ "ĐANG LÀM" mở JobProgressScreen (SOP, báo giá,
// báo hoàn thành, mã nghiệm thu) thay vì làm lại các bước đó ở đây.
//
// Bản đồ dùng flutter_map + OpenStreetMap (không cần API key).
// Muốn đổi sang google_maps_flutter (đã có trong pubspec):
//   - FlutterMap            → GoogleMap(initialCameraPosition: CameraPosition(target: LatLng(10.7769, 106.7009), zoom: 14))
//   - MapController         → GoogleMapController (nhận trong onMapCreated)
//   - _animatedMove()       → controller.animateCamera(CameraUpdate.newLatLngZoom(...))
//   - MarkerLayer           → markers: {Marker(markerId, position, icon: BitmapDescriptor...)};
//                             marker có chữ khoảng cách phải vẽ thành ảnh (BitmapDescriptor.bytes)
//   - CircleLayer (heatmap) → circles: {Circle(circleId, center, radius, fillColor)}
//   - onPositionChanged     → onCameraMove: (pos) => _zoom.value = pos.zoom
// Cần thêm API key Google Maps vào AndroidManifest.xml / AppDelegate.
// Lưu ý: máy chủ tile công cộng của OSM không dành cho app phát hành lưu lượng lớn
// (https://operations.osmfoundation.org/policies/tiles) — đổi urlTemplate sang nhà cung cấp tile riêng.
// ============================================================
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:appthuetho/widgets/fit_text.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../config/app_config.dart';
import '../../../controllers/technician_map_provider.dart';
import '../../../models/job_status.dart';
import '../../../models/order_model.dart';
import '../../../services/technician_jobs_repository.dart';
import '../../shared/nameplate/nameplate_cards.dart';
import '../job_progress_screen.dart';
import '../kyc/kyc_screen.dart';
import '../wallet_screen.dart';

part 'widgets/order_bottom_card.dart';
part 'widgets/map_floating_controls.dart';
part 'widgets/active_orders_list.dart';

// ── Bảng màu ─────────────────────────────────────────────────
const Color _kPrimary = Color(0xFF0088FF);
const Color _kTeal = Color(0xFF00BFA5);
const Color _kOrange = Color(0xFFFF6D00);
const Color _kOnline = Color(0xFF2EB82E);
const Color _kTextDark = Color(0xFF1F2937);
const Color _kTextMuted = Color(0xFF6B7280);

const double _kMinZoom = 10;
const double _kMaxZoom = 18;
const double _kInitialZoom = 13.5;

class TechnicianHomeMapScreen extends StatelessWidget {
  const TechnicianHomeMapScreen({super.key, this.repository, this.banner});

  /// Nguồn dữ liệu; mặc định Firestore + backend. Test truyền bản giả.
  final TechnicianJobsRepository? repository;

  /// Dải nhắc hiển thị ngay dưới header (vd KycStatusBanner).
  final Widget? banner;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => TechnicianMapProvider(repository: repository),
      child: _TechnicianHomeMapView(banner: banner),
    );
  }
}

class _TechnicianHomeMapView extends StatefulWidget {
  const _TechnicianHomeMapView({this.banner});

  final Widget? banner;

  @override
  State<_TechnicianHomeMapView> createState() => _TechnicianHomeMapViewState();
}

class _TechnicianHomeMapViewState extends State<_TechnicianHomeMapView>
    with TickerProviderStateMixin {
  late final TabController _tabController = TabController(length: 2, vsync: this);
  final MapController _mapController = MapController();
  final ValueNotifier<double> _zoom = ValueNotifier<double>(_kInitialZoom);
  AnimationController? _moveController;
  bool _mapReady = false;
  bool _centeredOnTechnician = false;

  @override
  void dispose() {
    _moveController?.dispose();
    _tabController.dispose();
    _mapController.dispose();
    _zoom.dispose();
    super.dispose();
  }

  // ── Điều khiển bản đồ ──────────────────────────────────────

  /// Di chuyển camera mượt (flutter_map không có sẵn animated move).
  void _animatedMove(LatLng dest, double destZoom) {
    if (!_mapReady) return;
    final camera = _mapController.camera;
    final latTween = Tween<double>(begin: camera.center.latitude, end: dest.latitude);
    final lngTween = Tween<double>(begin: camera.center.longitude, end: dest.longitude);
    final zoomTween = Tween<double>(
      begin: camera.zoom,
      end: destZoom.clamp(_kMinZoom, _kMaxZoom).toDouble(),
    );

    _moveController?.dispose();
    final controller = AnimationController(
      duration: const Duration(milliseconds: 450),
      vsync: this,
    );
    _moveController = controller;
    final curve = CurvedAnimation(parent: controller, curve: Curves.easeInOutCubic);
    controller.addListener(() {
      _mapController.move(
        LatLng(latTween.evaluate(curve), lngTween.evaluate(curve)),
        zoomTween.evaluate(curve),
      );
    });
    controller.forward();
  }

  /// Lần đầu có vị trí thật của thợ → đưa bản đồ về đó.
  void _maybeCenterOnTechnician(TechnicianMapProvider provider) {
    if (_centeredOnTechnician || !_mapReady || !provider.hasRealPosition) return;
    _centeredOnTechnician = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _animatedMove(provider.technicianPosition, _kInitialZoom);
    });
  }

  void _zoomBy(double delta) {
    if (!_mapReady) return;
    final camera = _mapController.camera;
    _animatedMove(camera.center, camera.zoom + delta);
  }

  Future<void> _recenter() async {
    if (!_mapReady) return;
    final provider = context.read<TechnicianMapProvider>();
    final located = await provider.locate();
    if (!mounted) return;
    if (!located) {
      _showSnack('Chưa lấy được vị trí GPS. Hãy bật định vị và cấp quyền cho ứng dụng.');
    }
    _animatedMove(provider.technicianPosition, math.max(_mapController.camera.zoom, 14));
  }

  void _onMarkerTap(OrderModel order) {
    context.read<TechnicianMapProvider>().selectOrder(order.id);
    _animatedMove(
      LatLng(order.address.lat, order.address.lng),
      math.max(_mapController.camera.zoom, 14),
    );
  }

  Future<void> _refresh() async {
    final count = await context.read<TechnicianMapProvider>().refreshOrders();
    if (!mounted) return;
    _showSnack(count > 0 ? 'Đã cập nhật: có $count đơn quanh đây' : 'Chưa có đơn mới quanh đây');
  }

  Future<void> _toggleOnline(bool value) async {
    final error = await context.read<TechnicianMapProvider>().setAvailable(value);
    if (!mounted) return;
    // Thành công: header + thẻ dưới đã đổi theo, không hiện snackbar (sẽ đè lên nút trên thẻ).
    if (error != null) _showSnack(error, color: Colors.red.shade600);
  }

  void _showSnack(String message, {Color? color}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        backgroundColor: color,
        duration: const Duration(seconds: 3),
      ));
  }

  // ── Nhận đơn ───────────────────────────────────────────────

  Future<void> _confirmAccept(OrderModel order) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true, // nội dung dài vẫn cuộn được trên màn hình thấp
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Xác nhận nhận đơn', style: TextStyle(fontWeight: FontWeight.bold)),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(order.serviceName,
                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
              const SizedBox(height: 8),
              _DialogLine(
                icon: Icons.schedule,
                text: order.scheduledTime == null
                    ? 'Khách cần thợ ngay'
                    : 'Hẹn lúc ${_formatSchedule(order.scheduledTime)}',
              ),
              _DialogLine(icon: Icons.location_on, text: order.address.text),
              _DialogLine(
                icon: Icons.payments_outlined,
                text: '${_formatPrice(order.estimatedPrice)} • ${order.paymentMethod.label}',
              ),
              if (order.isScheduled && order.depositAmount > 0)
                _DialogLine(
                  icon: Icons.account_balance_wallet_outlined,
                  text: 'Cần cọc ${_formatVnd(order.depositAmount)} từ ví khi nhận. '
                      'Hủy sau khi nhận sẽ mất cọc.',
                ),
              const SizedBox(height: 8),
              const Text(
                'Sau khi nhận, vui lòng đến đúng giờ hẹn. Hủy đơn đã nhận có thể ảnh hưởng điểm uy tín.',
                style: TextStyle(fontSize: 12, color: _kTextMuted),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Hủy', style: TextStyle(color: _kTextMuted)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: _kPrimary,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Nhận đơn', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final outcome = await context.read<TechnicianMapProvider>().acceptOrder(order);
    if (!mounted) return;

    switch (outcome.failure) {
      case AcceptFailure.none:
        _showSnack('Đã nhận đơn ${order.serviceName}. Xem trong tab "ĐANG LÀM".', color: _kOnline);
        _tabController.animateTo(1);
      case AcceptFailure.alreadyTaken:
        _showSnack('Đơn này vừa được thợ khác nhận, vui lòng chọn đơn khác.',
            color: Colors.red.shade600);
      case AcceptFailure.insufficientDeposit:
        await _showInsufficientDepositDialog(outcome.message);
      case AcceptFailure.notApproved:
        await _showNotApprovedDialog();
      case AcceptFailure.other:
        _showSnack(outcome.message ?? 'Không thể nhận đơn, vui lòng thử lại',
            color: Colors.red.shade600);
    }
  }

  Future<void> _showInsufficientDepositDialog(String? message) async {
    final topUp = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true, // nội dung dài vẫn cuộn được trên màn hình thấp
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Số dư ví không đủ'),
        content: Text(message ??
            'Đơn này yêu cầu tiền cọc hoặc ký quỹ hoa hồng. Vui lòng nạp thêm tiền vào ví trước khi nhận.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Để sau')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: _kPrimary, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Nạp tiền ngay'),
          ),
        ],
      ),
    );
    if (topUp == true && mounted) {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const WalletScreen()));
    }
  }

  Future<void> _showNotApprovedDialog() async {
    final open = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true, // nội dung dài vẫn cuộn được trên màn hình thấp
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Chưa thể nhận đơn'),
        content: const Text(
            'Tài khoản thợ cần được duyệt hồ sơ xác minh danh tính (ảnh CCCD + chân dung) trước khi nhận đơn.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Để sau')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: _kPrimary, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Xem hồ sơ'),
          ),
        ],
      ),
    );
    if (open == true && mounted) {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const KycScreen()));
    }
  }

  Future<void> _skipOrder(OrderModel order) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true, // nội dung dài vẫn cuộn được trên màn hình thấp
        title: const Text('Bỏ qua đơn này?'),
        content: const Text('Đơn sẽ không hiện lại trong danh sách của bạn.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Hủy')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Bỏ qua'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    final error = await context.read<TechnicianMapProvider>().skipOrder(order.id);
    if (!mounted) return;
    _showSnack(error ?? 'Đã bỏ qua đơn', color: error == null ? null : Colors.red.shade600);
  }

  void _showDetails(OrderModel order) {
    final provider = context.read<TechnicianMapProvider>();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      // Bottom sheet nằm ở route khác → truyền lại provider để sheet đọc được trạng thái.
      builder: (ctx) => ChangeNotifierProvider.value(
        value: provider,
        child: _OrderDetailSheet(
          order: order,
          onAccept: () {
            Navigator.pop(ctx);
            _confirmAccept(order);
          },
          onSkip: () {
            Navigator.pop(ctx);
            _skipOrder(order);
          },
        ),
      ),
    );
  }

  // ── Build ──────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF3F5F8),
      body: Column(
        children: [
          _Header(tabController: _tabController, onToggleOnline: _toggleOnline),
          ?widget.banner,
          Expanded(
            child: ListenableBuilder(
              listenable: _tabController,
              builder: (context, _) => IndexedStack(
                index: _tabController.index,
                children: [
                  _buildMapTab(),
                  _ActiveOrdersList(onBrowseNearby: () => _tabController.animateTo(0)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMapTab() {
    final provider = context.watch<TechnicianMapProvider>();
    final orders = provider.isAvailable ? provider.nearbyOrders : const <OrderModel>[];
    final selected = provider.isAvailable ? provider.selectedOrder : null;
    _maybeCenterOnTechnician(provider);

    // Marker được chọn vẽ sau cùng để nằm trên các marker khác.
    final sorted = [...orders]
      ..sort((a, b) => (a.id == selected?.id ? 1 : 0) - (b.id == selected?.id ? 1 : 0));

    return LayoutBuilder(
      builder: (context, constraints) => Stack(
        children: [
          Positioned.fill(
            child: FlutterMap(
              mapController: _mapController,
              options: MapOptions(
                initialCenter: provider.technicianPosition,
                initialZoom: _kInitialZoom,
                minZoom: _kMinZoom,
                maxZoom: _kMaxZoom,
                interactionOptions: const InteractionOptions(
                  flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                ),
                onMapReady: () {
                  _mapReady = true;
                  _maybeCenterOnTechnician(context.read<TechnicianMapProvider>());
                },
                onPositionChanged: (camera, _) {
                  final z = double.parse(camera.zoom.toStringAsFixed(1));
                  if (z != _zoom.value) _zoom.value = z;
                },
              ),
              children: [
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'com.example.appthuetho',
                  maxZoom: _kMaxZoom,
                ),
                if (provider.showHeatmap)
                  CircleLayer(
                    circles: [
                      for (final zone in TechnicianMapProvider.highDemandZones) ...[
                        CircleMarker(
                          point: zone,
                          radius: 1300,
                          useRadiusInMeter: true,
                          color: _kOrange.withValues(alpha: 0.14),
                        ),
                        CircleMarker(
                          point: zone,
                          radius: 600,
                          useRadiusInMeter: true,
                          color: Colors.red.withValues(alpha: 0.22),
                        ),
                      ],
                    ],
                  ),
                MarkerLayer(
                  markers: [
                    Marker(
                      point: provider.technicianPosition,
                      width: 34,
                      height: 34,
                      child: const _TechnicianDot(),
                    ),
                    for (final order in sorted)
                      Marker(
                        key: ValueKey(order.id),
                        point: LatLng(order.address.lat, order.address.lng),
                        width: 72,
                        height: 72,
                        child: _OrderMarker(
                          order: order,
                          selected: order.id == selected?.id,
                          onTap: () => _onMarkerTap(order),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          Positioned.fill(
            child: _MapFloatingControls(
              zoom: _zoom,
              onZoomIn: () => _zoomBy(1),
              onZoomOut: () => _zoomBy(-1),
              onRefresh: _refresh,
              onRecenter: _recenter,
            ),
          ),
          if (provider.isLoading)
            const Positioned(
              top: 64,
              left: 0,
              right: 0,
              child: Center(child: _MapStatusChip(text: 'Đang tải đơn quanh đây...', loading: true)),
            )
          else if (provider.error != null)
            Positioned(
              top: 64,
              left: 64,
              right: 64,
              child: Center(child: _MapStatusChip(text: provider.error!, isError: true)),
            ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                const _OsmAttribution(),
                ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: constraints.maxHeight * 0.58),
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 280),
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeInCubic,
                    transitionBuilder: (child, animation) => FadeTransition(
                      opacity: animation,
                      child: SlideTransition(
                        position: Tween<Offset>(begin: const Offset(0, 0.12), end: Offset.zero)
                            .animate(animation),
                        child: child,
                      ),
                    ),
                    layoutBuilder: (current, previous) => Stack(
                      alignment: Alignment.bottomCenter,
                      children: [...previous, ?current],
                    ),
                    child: _buildBottomPanel(provider, selected),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomPanel(TechnicianMapProvider provider, OrderModel? selected) {
    if (!provider.profileLoaded || provider.isLoading) {
      return const SizedBox.shrink(key: ValueKey('loading'));
    }
    if (!provider.isAvailable) {
      return _OfflineNotice(
        key: const ValueKey('offline'),
        saving: provider.savingOnline,
        onGoOnline: () => _toggleOnline(true),
      );
    }
    if (selected == null) {
      return _EmptyNearbyCard(
        key: const ValueKey('empty'),
        refreshing: provider.isRefreshing,
        onRefresh: _refresh,
      );
    }
    return _OrderBottomCard(
      key: ValueKey(selected.id),
      order: selected,
      busy: provider.isBusy(selected.id),
      onDetail: () => _showDetails(selected),
      onAccept: () => _confirmAccept(selected),
    );
  }
}

class _MapStatusChip extends StatelessWidget {
  const _MapStatusChip({required this.text, this.loading = false, this.isError = false});

  final String text;
  final bool loading;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: isError ? const Color(0xFFFFEBEE) : Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 6, offset: Offset(0, 2))],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (loading)
            const SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(strokeWidth: 2, color: _kPrimary),
            )
          else
            Icon(isError ? Icons.error_outline : Icons.info_outline,
                size: 16, color: isError ? Colors.red : _kPrimary),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              text,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: isError ? Colors.red.shade700 : _kTextDark,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Header ───────────────────────────────────────────────────

class _Header extends StatelessWidget {
  const _Header({required this.tabController, required this.onToggleOnline});

  final TabController tabController;
  final ValueChanged<bool> onToggleOnline;

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<TechnicianMapProvider>();
    final online = provider.isAvailable;

    return Material(
      color: Colors.white,
      elevation: 3,
      shadowColor: Colors.black26,
      child: SafeArea(
        bottom: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 8, 4),
              child: Row(
                children: [
                  _Avatar(name: provider.technicianName, url: provider.avatarUrl, online: online),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          provider.technicianName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: _kTextDark,
                          ),
                        ),
                        const SizedBox(height: 2),
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 200),
                          child: Row(
                            key: ValueKey(online),
                            children: [
                              Container(
                                width: 8,
                                height: 8,
                                decoration: BoxDecoration(
                                  color: online ? _kOnline : Colors.grey,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  !provider.profileLoaded
                                      ? 'Đang tải...'
                                      : (online ? 'Đang hoạt động' : 'Ngoại tuyến'),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w500,
                                    color: online ? _kOnline : Colors.grey.shade600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  Switch(
                    value: online,
                    onChanged: provider.savingOnline || !provider.profileLoaded ? null : onToggleOnline,
                    activeTrackColor: _kOnline,
                    thumbColor: const WidgetStatePropertyAll(Colors.white),
                  ),
                ],
              ),
            ),
            TabBar(
              controller: tabController,
              labelColor: _kPrimary,
              unselectedLabelColor: _kTextMuted,
              indicatorColor: _kPrimary,
              indicatorWeight: 3,
              indicatorSize: TabBarIndicatorSize.tab,
              labelStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
              unselectedLabelStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              tabs: [
                const Tab(child: FittedBox(child: Text('ĐƠN QUANH ĐÂY'))),
                Tab(
                  child: FittedBox(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text('ĐANG LÀM'),
                        if (provider.activeCount > 0) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                            constraints: const BoxConstraints(minWidth: 18),
                            decoration: BoxDecoration(
                              color: Colors.red,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              provider.activeCount > 99 ? '99+' : '${provider.activeCount}',
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar({required this.name, required this.url, required this.online});

  final String name;
  final String? url;
  final bool online;

  String get _initials {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return '${parts[parts.length - 2][0]}${parts.last[0]}'.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final hasUrl = url != null && url!.isNotEmpty;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: online ? _kOnline : Colors.grey.shade400, width: 2),
      ),
      child: CircleAvatar(
        radius: 22,
        backgroundColor: _kPrimary.withValues(alpha: 0.12),
        backgroundImage: hasUrl ? NetworkImage(url!) : null,
        child: hasUrl
            ? null
            : Text(
                _initials,
                style: const TextStyle(color: _kPrimary, fontWeight: FontWeight.bold),
              ),
      ),
    );
  }
}

// ── Marker ───────────────────────────────────────────────────

class _OrderMarker extends StatelessWidget {
  const _OrderMarker({required this.order, required this.selected, required this.onTap});

  final OrderModel order;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final baseColor = order.isUrgent ? _kOrange : _kTeal;
    return Center(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedScale(
          scale: selected ? 1.3 : 1.0,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOutBack,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            width: 46,
            height: 46,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selected ? _kPrimary : baseColor,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: selected ? 3 : 2),
              boxShadow: [
                BoxShadow(
                  color: (selected ? _kPrimary : Colors.black).withValues(alpha: selected ? 0.45 : 0.25),
                  blurRadius: selected ? 12 : 5,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: FittedBox(
                child: Text(
                  '${_formatKm(order.distanceKm)}km',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 11,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TechnicianDot extends StatelessWidget {
  const _TechnicianDot();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: _kPrimary.withValues(alpha: 0.2),
      ),
      alignment: Alignment.center,
      child: Container(
        width: 16,
        height: 16,
        decoration: BoxDecoration(
          color: _kPrimary,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 3),
          boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 4)],
        ),
      ),
    );
  }
}

class _OsmAttribution extends StatelessWidget {
  const _OsmAttribution();

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(right: 12),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(4),
      ),
      child: const Text(
        '© OpenStreetMap contributors',
        style: TextStyle(fontSize: 9, color: _kTextMuted),
      ),
    );
  }
}

class _DialogLine extends StatelessWidget {
  const _DialogLine({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: _kTextMuted),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 14))),
        ],
      ),
    );
  }
}

// ── Định dạng & tiện ích ─────────────────────────────────────

/// 250000 → "250.000đ"
String _formatVnd(int amount) {
  final digits = amount.abs().toString();
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buffer.write('.');
    buffer.write(digits[i]);
  }
  return '${amount < 0 ? '-' : ''}$bufferđ';
}

/// 2.0 → "2", 2.4 → "2.4"
String _formatKm(double km) =>
    km == km.roundToDouble() ? km.toStringAsFixed(0) : km.toStringAsFixed(1);

String _two(int n) => n.toString().padLeft(2, '0');

/// Giá 0 (chưa báo giá / chờ chẩn đoán) → "Thương lượng", tránh hiểu nhầm là miễn phí.
String _formatPrice(int amount) => amount <= 0 ? 'Thương lượng' : _formatVnd(amount);

/// "14:30" nếu hôm nay, "14:30 05/12" nếu ngày khác, "Ngay" nếu đơn gọi ngay.
String _formatSchedule(DateTime? t) {
  if (t == null) return 'Ngay';
  final now = DateTime.now();
  final time = '${_two(t.hour)}:${_two(t.minute)}';
  final sameDay = t.year == now.year && t.month == now.month && t.day == now.day;
  return sameDay ? time : '$time ${_two(t.day)}/${_two(t.month)}';
}

IconData _serviceIcon(String serviceName) {
  final s = serviceName.toLowerCase();
  if (s.contains('điều hòa') || s.contains('máy lạnh')) return Icons.ac_unit;
  if (s.contains('tủ lạnh')) return Icons.kitchen;
  if (s.contains('máy giặt')) return Icons.local_laundry_service;
  if (s.contains('điện nước') || s.contains('nước')) return Icons.plumbing;
  if (s.contains('điện')) return Icons.electrical_services;
  return Icons.handyman;
}

Future<void> _launchExternal(BuildContext context, Uri uri, String errorMessage) async {
  final messenger = ScaffoldMessenger.of(context);
  bool ok;
  try {
    ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    ok = false;
  }
  if (!ok) {
    messenger.showSnackBar(SnackBar(content: Text(errorMessage)));
  }
}
