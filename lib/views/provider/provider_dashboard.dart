import 'dart:async';

import 'package:flutter/material.dart';
import 'package:appthuetho/widgets/fit_text.dart';
import '../../models/job_status.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../services/job_service.dart';
import '../customer/notification_screen.dart';
import 'warranty/warranty_tickets_screen.dart';
import 'tier/my_tier_screen.dart';

class ProviderDashboard extends StatefulWidget {
  final VoidCallback? onViewNewOrders;
  final VoidCallback? onViewNotifications;

  const ProviderDashboard({super.key, this.onViewNewOrders, this.onViewNotifications});

  @override
  State<ProviderDashboard> createState() => _ProviderDashboardState();
}

class _ProviderDashboardState extends State<ProviderDashboard> with SingleTickerProviderStateMixin {
  bool _isOnline = false;
  late AnimationController _radarController;
  int _newOrdersCount = 0;

  // ── Stats thực từ Firestore ──
  double _todayEarnings = 0;
  int _todayCompleted = 0;

  @override
  void initState() {
    super.initState();
    _radarController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2500),
    );
    _loadOnlineStatus();
    _listenToNewOrders();
    _loadStats();
  }

  @override
  void dispose() {
    _onlineSub?.cancel();
    _newOrdersSub?.cancel();
    _radarController.dispose();
    super.dispose();
  }

  // Nghe realtime users/{uid}.isOnline: tab "Nhận đơn" (bản đồ) cũng bật/tắt được
  // trạng thái này, nên Dashboard phải tự cập nhật theo thay vì chỉ đọc 1 lần.
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _onlineSub;

  void _loadOnlineStatus() {
    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser == null) return;
    _onlineSub = FirebaseFirestore.instance
        .collection('users')
        .doc(currentUser.uid)
        .snapshots()
        .listen((doc) {
      final online = doc.data()?['isOnline'] == true;
      if (!mounted || online == _isOnline) return;
      setState(() {
        _isOnline = online;
        if (_isOnline) {
          _radarController.repeat();
        } else {
          _radarController.stop();
          _radarController.reset();
        }
      });
    }, onError: (_) {});
  }

  Future<void> _toggleOnlineStatus(bool value) async {
    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser != null) {
      try {
        await FirebaseFirestore.instance
            .collection('users')
            .doc(currentUser.uid)
            .update({'isOnline': value});

        setState(() {
          _isOnline = value;
          if (_isOnline) {
            _radarController.repeat();
          } else {
            _radarController.stop();
            _radarController.reset();
          }
        });
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Lỗi cập nhật trạng thái: $e')),
          );
        }
      }
    }
  }

  // Số đơn đang mời thợ này: qua backend (GET /api/jobs/pending), tải lại mỗi 20 giây.
  // Không đọc thẳng Firestore vì rules không cho thợ đọc đơn chưa thuộc về mình.
  StreamSubscription<List<Map<String, dynamic>>>? _newOrdersSub;

  void _listenToNewOrders() {
    if (FirebaseAuth.instance.currentUser == null) return;
    _newOrdersSub?.cancel();
    _newOrdersSub = JobService().watchPendingJobs().listen((rows) {
      if (mounted) setState(() => _newOrdersCount = rows.length);
    }, onError: (Object e) {
      // Lỗi mạng/máy chủ: giữ số cũ, lần tải sau sẽ thử lại.
      debugPrint('Không tải được số đơn mới: $e');
    });
  }

  Future<void> _loadStats() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;

    try {
      final today = DateTime.now();
      final startOfDay = DateTime(today.year, today.month, today.day);

      final allCompleted = await FirebaseFirestore.instance
          .collection('jobs')
          .where('technicianId', isEqualTo: uid)
          .where('status', whereIn: JobStatus.closedValues)
          .get();

      double todayEarnings = 0;
      int todayCount = 0;

      for (final doc in allCompleted.docs) {
        final data = doc.data();
        final netEarning = data['technicianEarning'];
        final price = netEarning != null
            ? (netEarning as num).toDouble()
            : (data['estimatedPrice'] ?? 0).toDouble();

        final completedAt = data['completedAt'];
        if (completedAt != null && completedAt is Timestamp) {
          if (completedAt.toDate().isAfter(startOfDay)) {
            todayEarnings += price;
            todayCount++;
          }
        }
      }

      if (mounted) {
        setState(() {
          _todayEarnings = todayEarnings;
          _todayCompleted = todayCount;
        });
      }
    } catch (e) {
      debugPrint('_loadStats error: $e');
    }
  }

  String _fmt(double amount) {
    if (amount >= 1000000) return '${(amount / 1000000).toStringAsFixed(1)}tr';
    if (amount >= 1000) return '${(amount / 1000).toStringAsFixed(0)}k';
    return amount.toStringAsFixed(0);
  }

  @override
  Widget build(BuildContext context) {
    const Color primaryColor = Color(0xFF00AEEF);
    const Color bgColor = Color(0xFFF9FAFB);

    return Scaffold(
      backgroundColor: bgColor,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // ── ĐÃ FIX OVERFLOW Ở THANH HEADER ──
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Xin chào, thợ ơi 👋',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF1F2937),
                      ),
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                    ),
                  ),
                  const SizedBox(width: 8),
                  _buildNotifButton(primaryColor),
                  const SizedBox(width: 8),
                  _buildWarrantyButton(primaryColor),
                  const SizedBox(width: 8),
                  GestureDetector(
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const MyTierScreen()),
                    ),
                    child: Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.04),
                            blurRadius: 12,
                            offset: const Offset(0, 3),
                          )
                        ],
                      ),
                      child: const Icon(
                        Icons.emoji_events_outlined,
                        color: Color(0xFFF59E0B),
                        size: 22,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _buildStatusHeaderCard(primaryColor),
              const SizedBox(height: 40),
              _buildRadarSection(primaryColor),
              const SizedBox(height: 40),
              _buildTodayStatsRow(),
              const SizedBox(height: 24),
              if (_newOrdersCount > 0) _buildNewOrdersAlert(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildWarrantyButton(Color primaryColor) {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    final availableStream = uid == null
        ? null
        : FirebaseFirestore.instance
        .collection('warranty_tickets')
        .where('candidateIds', arrayContains: uid)
        .where('status', isEqualTo: 'assigned')
        .snapshots();

    return GestureDetector(
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const WarrantyTicketsScreen()),
      ),
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.04),
              blurRadius: 12,
              offset: const Offset(0, 3),
            )
          ],
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            Icon(Icons.verified_user_outlined, color: primaryColor, size: 22),
            if (availableStream != null)
              StreamBuilder<QuerySnapshot>(
                stream: availableStream,
                builder: (ctx, snap) {
                  final count = snap.data?.docs.length ?? 0;
                  if (count == 0) return const SizedBox.shrink();
                  return Positioned(
                    right: 6,
                    top: 6,
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: const BoxDecoration(
                        color: Colors.red,
                        shape: BoxShape.circle,
                      ),
                      constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
                      child: Text(
                        '$count',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 9,
                          fontWeight: FontWeight.bold,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildNotifButton(Color primaryColor) {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    final unreadStream = uid == null
        ? null
        : FirebaseFirestore.instance
        .collection('notifications')
        .doc(uid)
        .collection('items')
        .where('isRead', isEqualTo: false)
        .snapshots();

    return GestureDetector(
      onTap: widget.onViewNotifications ??
              () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const NotificationScreen()),
          ),
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.04),
              blurRadius: 12,
              offset: const Offset(0, 3),
            )
          ],
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            Icon(Icons.notifications_outlined, color: primaryColor, size: 24),
            if (unreadStream != null)
              StreamBuilder<QuerySnapshot>(
                stream: unreadStream,
                builder: (ctx, snap) {
                  final count = snap.data?.docs.length ?? 0;
                  if (count == 0) return const SizedBox.shrink();
                  return Positioned(
                    right: 6,
                    top: 6,
                    child: Container(
                      width: 8,
                      height: 8,
                      decoration: const BoxDecoration(
                        color: Colors.red,
                        shape: BoxShape.circle,
                      ),
                    ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusHeaderCard(Color primaryColor) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 20,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: _isOnline ? primaryColor.withOpacity(0.15) : Colors.grey.shade100,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    _isOnline ? Icons.power_settings_new_rounded : Icons.power_off_rounded,
                    color: _isOnline ? primaryColor : Colors.grey.shade500,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        'Trạng thái làm việc',
                        style: TextStyle(
                          color: Colors.grey,
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _isOnline ? 'Đang hoạt động' : 'Ngoại tuyến',
                        style: TextStyle(
                          color: _isOnline ? const Color(0xFF1F2937) : Colors.grey.shade600,
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                        softWrap: true,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Switch.adaptive(
            value: _isOnline,
            activeColor: primaryColor,
            inactiveTrackColor: Colors.grey.shade300,
            onChanged: _toggleOnlineStatus,
          ),
        ],
      ),
    );
  }

  Widget _buildRadarSection(Color primaryColor) {
    return Column(
      children: [
        SizedBox(
          height: 220,
          width: double.infinity,
          child: Stack(
            alignment: Alignment.center,
            children: [
              if (_isOnline) _buildPulseWave(primaryColor, 0.0),
              if (_isOnline) _buildPulseWave(primaryColor, 0.5),
              AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                width: 100,
                height: 100,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: _isOnline ? primaryColor : Colors.grey.shade300,
                  boxShadow: _isOnline
                      ? [
                    BoxShadow(
                      color: primaryColor.withOpacity(0.4),
                      blurRadius: 25,
                      spreadRadius: 5,
                    )
                  ]
                      : [],
                ),
                child: Icon(
                  _isOnline ? Icons.wifi_tethering_rounded : Icons.wifi_off_rounded,
                  color: Colors.white,
                  size: 45,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 300),
          child: Text(
            _isOnline ? 'Đang dò tìm khách hàng quanh bạn...' : 'Bạn đang tắt nhận đơn',
            key: ValueKey<bool>(_isOnline),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w500,
              color: _isOnline ? primaryColor : Colors.grey.shade500,
              fontStyle: _isOnline ? FontStyle.italic : FontStyle.normal,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPulseWave(Color color, double delay) {
    return AnimatedBuilder(
      animation: _radarController,
      builder: (context, child) {
        final progress = (_radarController.value + delay) % 1.0;
        final size = 100 + (120 * progress);
        final opacity = 1.0 - progress;

        return Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: color.withOpacity(opacity * 0.8), width: 2),
            color: color.withOpacity(opacity * 0.15),
          ),
        );
      },
    );
  }

  Widget _buildTodayStatsRow() {
    return Row(
      children: [
        Expanded(
          child: _buildStatMiniCard(
            'Thu nhập h.nay',
            '${_fmt(_todayEarnings)}đ',
            Icons.account_balance_wallet_rounded,
            Colors.green,
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: _buildStatMiniCard(
            'Đã hoàn thành',
            _todayCompleted.toString(),
            Icons.task_alt_rounded,
            Colors.blue,
          ),
        ),
      ],
    );
  }

  Widget _buildStatMiniCard(String label, String value, IconData icon, MaterialColor color) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.shade50, width: 2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.02),
            blurRadius: 10,
            offset: const Offset(0, 2),
          )
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color.shade500, size: 24),
          const SizedBox(height: 12),
          // Số tiền lớn tự thu nhỏ thay vì bị cắt "1.250.0…" trên máy hẹp.
          FitText(
            value,
            alignment: Alignment.centerLeft,
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: color.shade800),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: TextStyle(fontSize: 12, color: Colors.grey.shade600, fontWeight: FontWeight.w500),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  Widget _buildNewOrdersAlert() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFFF8008), Color(0xFFFFC837)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: Colors.orange.withOpacity(0.4),
            blurRadius: 15,
            offset: const Offset(0, 6),
          )
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: const BoxDecoration(color: Colors.white24, shape: BoxShape.circle),
                child: const Icon(Icons.notifications_active_rounded, color: Colors.white, size: 28),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'TIN NÓNG!',
                      style: TextStyle(
                        color: Colors.white70,
                        fontWeight: FontWeight.w900,
                        fontSize: 12,
                        letterSpacing: 1.2,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Có $_newOrdersCount đơn mới quanh bạn',
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                      softWrap: true,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: Colors.orange.shade800,
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
              minimumSize: const Size(double.infinity, 48),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(25)),
              elevation: 0,
            ),
            onPressed: widget.onViewNewOrders,
            child: Text(
              'XEM NGAY ($_newOrdersCount)',
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15, letterSpacing: 0.5),
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ),
    );
  }
}