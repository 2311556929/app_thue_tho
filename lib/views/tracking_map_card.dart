// lib/views/tracking_map_card.dart
//
// FILE MỚI — bản đồ theo dõi vị trí thợ REALTIME (kiểu Grab), dùng
// chung cho cả màn hình khách và thợ (order_tracking_screen.dart).
//
// Nguồn dữ liệu vị trí thợ: users/{technicianId}.latitude/longitude,
// được LocationService cập nhật mỗi 30 giây trong lúc app thợ đang chạy
// (xem main_provider.dart) — đã có sẵn từ trước, module này chỉ là nơi
// ĐẦU TIÊN thực sự hiển thị dữ liệu đó lên bản đồ.
//
// LƯU Ý: đường nối giữa 2 điểm là ĐƯỜNG THẲNG (khoảng cách chim bay),
// KHÔNG phải lộ trình đường bộ thật — vì việc gọi Google Directions API
// cần cấu hình billing riêng ngoài phạm vi khoá luận. Khoảng cách/thời
// gian ước tính vì vậy chỉ mang tính tham khảo, không phải điều hướng
// chính xác từng mét như Google Maps/Grab thật.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import '../services/location_service.dart';

class TrackingMapCard extends StatefulWidget {
  final String technicianId;
  final double destinationLat;
  final double destinationLng;
  final String destinationLabel;

  const TrackingMapCard({
    super.key,
    required this.technicianId,
    required this.destinationLat,
    required this.destinationLng,
    required this.destinationLabel,
  });

  @override
  State<TrackingMapCard> createState() => _TrackingMapCardState();
}

class _TrackingMapCardState extends State<TrackingMapCard> {
  GoogleMapController? _mapController;
  final LocationService _locationService = LocationService();
  bool _didFitBounds = false;

  LatLng get _destination => LatLng(widget.destinationLat, widget.destinationLng);

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot>(
      stream: FirebaseFirestore.instance.collection('users').doc(widget.technicianId).snapshots(),
      builder: (context, snapshot) {
        final data = snapshot.data?.data() as Map<String, dynamic>?;
        final techLat = data?['latitude'] as num?;
        final techLng = data?['longitude'] as num?;
        final hasTechLocation = techLat != null && techLng != null;

        final markers = <Marker>{
          Marker(
            markerId: const MarkerId('destination'),
            position: _destination,
            infoWindow: InfoWindow(title: widget.destinationLabel),
            icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure),
          ),
        };

        Set<Polyline> polylines = {};
        double? distanceKm;

        if (hasTechLocation) {
          final techPosition = LatLng(techLat.toDouble(), techLng.toDouble());
          markers.add(
            Marker(
              markerId: const MarkerId('technician'),
              position: techPosition,
              infoWindow: const InfoWindow(title: 'Vị trí thợ'),
              icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueGreen),
            ),
          );
          polylines = {
            Polyline(
              polylineId: const PolylineId('route'),
              points: [techPosition, _destination],
              color: const Color(0xFF00AEEF),
              width: 4,
              patterns: [PatternItem.dash(20), PatternItem.gap(10)],
            ),
          };
          distanceKm = _locationService.calculateDistance(
            techPosition.latitude,
            techPosition.longitude,
            _destination.latitude,
            _destination.longitude,
          );

          // Tự động zoom vừa khung để thấy cả 2 điểm — chỉ làm 1 lần lúc
          // có dữ liệu đầu tiên, tránh giật camera liên tục mỗi lần cập
          // nhật vị trí (mỗi 30s).
          if (!_didFitBounds && _mapController != null) {
            _didFitBounds = true;
            _fitBounds(techPosition, _destination);
          }
        }

        return Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.grey[200]!),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              SizedBox(
                height: 220,
                child: GoogleMap(
                  initialCameraPosition: CameraPosition(target: _destination, zoom: 14),
                  markers: markers,
                  polylines: polylines,
                  myLocationButtonEnabled: false,
                  zoomControlsEnabled: false,
                  onMapCreated: (controller) {
                    _mapController = controller;
                    if (hasTechLocation && !_didFitBounds) {
                      _didFitBounds = true;
                      _fitBounds(LatLng(techLat.toDouble(), techLng.toDouble()), _destination);
                    }
                  },
                ),
              ),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                color: Colors.grey[50],
                child: Row(
                  children: [
                    Icon(
                      hasTechLocation ? Icons.directions_car_filled_rounded : Icons.hourglass_top_rounded,
                      size: 16,
                      color: hasTechLocation ? const Color(0xFF00AEEF) : Colors.grey,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        hasTechLocation
                            ? 'Cách bạn khoảng ${distanceKm!.toStringAsFixed(1)} km · ~${_estimateMinutes(distanceKm)} phút di chuyển'
                            : 'Đang chờ cập nhật vị trí thợ...',
                        style: TextStyle(fontSize: 12, color: Colors.grey[700], fontWeight: FontWeight.w500),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  int _estimateMinutes(double? distanceKm) {
    if (distanceKm == null) return 0;
    const avgSpeedKmh = 25; // tốc độ trung bình nội thành, chỉ mang tính ước lượng
    final minutes = (distanceKm / avgSpeedKmh) * 60;
    return minutes.clamp(1, 999).round();
  }

  Future<void> _fitBounds(LatLng a, LatLng b) async {
    if (_mapController == null) return;
    final bounds = LatLngBounds(
      southwest: LatLng(
        a.latitude < b.latitude ? a.latitude : b.latitude,
        a.longitude < b.longitude ? a.longitude : b.longitude,
      ),
      northeast: LatLng(
        a.latitude > b.latitude ? a.latitude : b.latitude,
        a.longitude > b.longitude ? a.longitude : b.longitude,
      ),
    );
    try {
      await _mapController!.animateCamera(CameraUpdate.newLatLngBounds(bounds, 60));
    } catch (_) {
      // Bỏ qua nếu 2 điểm quá gần nhau khiến bounds suy biến
    }
  }
}
