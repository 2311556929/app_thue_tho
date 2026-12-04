// lib/views/customer/location_picker_screen.dart
//
// FILE MỚI — trước đây vị trí đơn hàng CHỈ lấy tự động từ GPS
// (`_getCurrentLocation()` trong post_job_screen.dart), không có cách
// nào cho khách tự điều chỉnh nếu GPS không chính xác (trong nhà, tòa
// nhà cao tầng, GPS yếu...). Tệ hơn, nếu lấy GPS thất bại, code cũ ÂM
// THẦM gán cứng 1 toạ độ mặc định ở trung tâm TP.HCM mà không báo gì
// cho khách biết — khiến thợ có thể bị điều tới nhầm địa điểm.
//
// Màn hình này cho khách xem bản đồ, kéo để đặt ghim đúng vị trí thật
// (kiểu Grab/Baemin chọn điểm đón), rồi xác nhận. Dùng lại được cho cả
// trường hợp GPS thất bại (khách tự chọn thủ công) lẫn khi khách muốn
// điều chỉnh lại vị trí GPS tự động cho chính xác hơn.
import 'package:flutter/material.dart';
import 'package:geocoding/geocoding.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

class PickedLocation {
  final double latitude;
  final double longitude;
  final String address;

  PickedLocation({required this.latitude, required this.longitude, required this.address});
}

class LocationPickerScreen extends StatefulWidget {
  final double initialLatitude;
  final double initialLongitude;

  const LocationPickerScreen({
    super.key,
    required this.initialLatitude,
    required this.initialLongitude,
  });

  @override
  State<LocationPickerScreen> createState() => _LocationPickerScreenState();
}

class _LocationPickerScreenState extends State<LocationPickerScreen> {
  static const primaryColor = Color(0xFF00AEEF);

  late LatLng _selectedPosition;
  String _address = 'Đang xác định địa chỉ...';
  bool _isResolvingAddress = false;

  @override
  void initState() {
    super.initState();
    _selectedPosition = LatLng(widget.initialLatitude, widget.initialLongitude);
    _resolveAddress(_selectedPosition);
  }

  Future<void> _resolveAddress(LatLng position) async {
    setState(() => _isResolvingAddress = true);
    try {
      final placemarks = await placemarkFromCoordinates(position.latitude, position.longitude);
      if (placemarks.isNotEmpty) {
        final place = placemarks.first;
        final parts = <String>[
          if (place.street != null && place.street!.isNotEmpty) place.street!,
          if (place.subLocality != null && place.subLocality!.isNotEmpty) place.subLocality!,
          if (place.subAdministrativeArea != null && place.subAdministrativeArea!.isNotEmpty) place.subAdministrativeArea!,
          if (place.administrativeArea != null && place.administrativeArea!.isNotEmpty) place.administrativeArea!,
        ];
        if (mounted) setState(() => _address = parts.isNotEmpty ? parts.join(', ') : 'Không xác định được địa chỉ');
      } else if (mounted) {
        setState(() => _address = 'Không xác định được địa chỉ');
      }
    } catch (e) {
      if (mounted) setState(() => _address = 'Không xác định được địa chỉ (${position.latitude.toStringAsFixed(5)}, ${position.longitude.toStringAsFixed(5)})');
    } finally {
      if (mounted) setState(() => _isResolvingAddress = false);
    }
  }

  void _onCameraMove(CameraPosition position) {
    _selectedPosition = position.target;
  }

  void _onCameraIdle() {
    _resolveAddress(_selectedPosition);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Xác nhận vị trí'),
        backgroundColor: primaryColor,
        foregroundColor: Colors.white,
      ),
      body: Stack(
        children: [
          GoogleMap(
            initialCameraPosition: CameraPosition(target: _selectedPosition, zoom: 17),
            onCameraMove: _onCameraMove,
            onCameraIdle: _onCameraIdle,
            myLocationButtonEnabled: false,
            zoomControlsEnabled: false,
          ),

          // Ghim cố định giữa màn hình — di chuyển bản đồ = di chuyển ghim
          // (kiểu Grab/Baemin chọn điểm đón), thay vì tap-to-place.
          const IgnorePointer(
            child: Center(
              child: Padding(
                padding: EdgeInsets.only(bottom: 40),
                child: Icon(Icons.location_pin, size: 48, color: Color(0xFFEF4444)),
              ),
            ),
          ),

          // Thẻ thông tin địa chỉ + nút xác nhận
          Positioned(
            left: 16,
            right: 16,
            bottom: 24,
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.15), blurRadius: 12, offset: const Offset(0, 4))],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.location_on, color: primaryColor, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _isResolvingAddress
                            ? const Text('Đang xác định địa chỉ...', style: TextStyle(fontSize: 13, color: Colors.grey))
                            : Text(_address, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton(
                      onPressed: _isResolvingAddress
                          ? null
                          : () {
                              Navigator.pop(
                                context,
                                PickedLocation(
                                  latitude: _selectedPosition.latitude,
                                  longitude: _selectedPosition.longitude,
                                  address: _address,
                                ),
                              );
                            },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: primaryColor,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      child: const Text('Xác nhận vị trí này', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
