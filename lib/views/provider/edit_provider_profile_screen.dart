// lib/views/provider/edit_provider_profile_screen.dart
//
// FILE MỚI — trước đây nút "chỉnh sửa" (icon bút) trên
// provider_profile_screen_complete.dart chỉ có một chú thích "Navigate to
// edit profile", bấm vào không làm gì cả. Thợ hoàn toàn không có cách
// nào tự cập nhật thông tin hồ sơ (tên, SĐT, giới thiệu, dịch vụ cung
// cấp, ảnh đại diện) từ trong app.
//
// [6B] Số điện thoại lưu ở user_private (chỉ thợ, Admin và khách đang có đơn với thợ thấy). Ô "CMND/CCCD"
// gõ tay trước đây ghi thẳng vào users (ai đăng nhập cũng đọc được) → thay bằng màn nộp hồ sơ KYC
// (ảnh CCCD hai mặt + ảnh chân dung, Admin duyệt).
import 'dart:io';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'provider_profile_screen.dart';
import 'kyc/kyc_screen.dart';
import '../../services/contact_service.dart';
import '../../utils/image_upload_helper.dart';

class EditProviderProfileScreen extends StatefulWidget {
  final Map<String, dynamic> initialData;
  const EditProviderProfileScreen({super.key, required this.initialData});

  @override
  State<EditProviderProfileScreen> createState() => _EditProviderProfileScreenState();
}

class _EditProviderProfileScreenState extends State<EditProviderProfileScreen> {
  static const primaryColor = Color(0xFF00AEEF);

  final ProviderProfileService _profileService = ProviderProfileService();
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _nameController;
  late final TextEditingController _phoneController;
  late final TextEditingController _bioController;
  late final TextEditingController _addressController;

  late List<String> _selectedServices;
  String? _avatarUrl;
  File? _pickedAvatar;
  bool _isSaving = false;
  bool _isUploadingAvatar = false;

  static const List<String> _availableServices = [
    'Sửa điện',
    'Sửa nước',
    'Sửa điều hòa',
    'Vệ sinh máy lạnh',
    'Sửa tủ lạnh',
    'Sửa máy giặt',
    'Sửa TV',
    'Lò vi sóng',
  ];

  @override
  void initState() {
    super.initState();
    final data = widget.initialData;
    _nameController = TextEditingController(text: data['name'] ?? '');
    _phoneController = TextEditingController(text: data['phone'] ?? '');
    _loadMyPhone();
    _bioController = TextEditingController(text: data['bio'] ?? '');
    _addressController = TextEditingController(text: data['address'] ?? '');
    _selectedServices = List<String>.from(data['serviceTypes'] ?? []);
    _avatarUrl = data['avatar'];
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _bioController.dispose();
    _addressController.dispose();
    super.dispose();
  }

  Future<void> _pickAndUploadAvatar() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (context) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined, color: primaryColor),
              title: const Text('Chọn từ thư viện ảnh'),
              onTap: () => Navigator.pop(context, ImageSource.gallery),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined, color: primaryColor),
              title: const Text('Chụp ảnh mới'),
              onTap: () => Navigator.pop(context, ImageSource.camera),
            ),
          ],
        ),
      ),
    );
    if (source == null) return;

    final picker = ImagePicker();
    final picked = await picker.pickImage(source: source, imageQuality: 85, maxWidth: 800);
    if (picked == null) return;

    setState(() {
      _pickedAvatar = File(picked.path);
      _isUploadingAvatar = true;
    });

    final url = await _profileService.uploadAvatar(picked.path);

    if (!mounted) return;
    setState(() {
      _isUploadingAvatar = false;
      if (url != null) _avatarUrl = url;
    });

    if (url == null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Tải ảnh đại diện thất bại, vui lòng thử lại')),
      );
    }
  }

  Future<void> _loadMyPhone() async {
    try {
      final phone = await ContactService().getMyPhone();
      if (mounted && phone.isNotEmpty) setState(() => _phoneController.text = phone);
    } on FirebaseException catch (e) {
      debugPrint('Không đọc được số điện thoại: ${e.code}');
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isSaving = true);

    var ok = true;
    try {
      await ContactService().saveMyPhone(_phoneController.text);
    } on FirebaseException catch (e) {
      debugPrint('Lưu số điện thoại lỗi: ${e.code}');
      ok = false;
    }
    ok = await _profileService.updateProfile(
      name: _nameController.text.trim(),
      bio: _bioController.text.trim(),
      address: _addressController.text.trim(),
      serviceTypes: _selectedServices,
    ) && ok;

    if (!mounted) return;
    setState(() => _isSaving = false);

    if (ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('✓ Đã cập nhật hồ sơ'), backgroundColor: Colors.green),
      );
      Navigator.pop(context, true);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Cập nhật thất bại, vui lòng thử lại')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey[50],
      appBar: AppBar(
        title: const Text('Chỉnh sửa hồ sơ'),
        backgroundColor: primaryColor,
        foregroundColor: Colors.white,
      ),
      body: Form(
        key: _formKey,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Stack(
                  children: [
                    CircleAvatar(
                      radius: 55,
                      backgroundColor: Colors.grey[200],
                      backgroundImage: _pickedAvatar != null
                          ? FileImage(_pickedAvatar!) as ImageProvider
                          : (_avatarUrl != null && _avatarUrl!.isNotEmpty)
                              ? smartImageProvider(_avatarUrl!)
                              : null,
                      child: (_pickedAvatar == null && (_avatarUrl == null || _avatarUrl!.isEmpty))
                          ? const Icon(Icons.person, size: 55, color: Colors.grey)
                          : null,
                    ),
                    if (_isUploadingAvatar)
                      Positioned.fill(
                        child: CircleAvatar(
                          radius: 55,
                          backgroundColor: Colors.black.withOpacity(0.4),
                          child: const CircularProgressIndicator(color: Colors.white),
                        ),
                      ),
                    Positioned(
                      bottom: 0,
                      right: 0,
                      child: GestureDetector(
                        onTap: _isUploadingAvatar ? null : _pickAndUploadAvatar,
                        child: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: const BoxDecoration(color: primaryColor, shape: BoxShape.circle),
                          child: const Icon(Icons.camera_alt, color: Colors.white, size: 18),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 28),

              _label('Họ và tên *'),
              TextFormField(
                controller: _nameController,
                decoration: _decoration(Icons.person_outline, 'Nhập họ và tên'),
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Vui lòng nhập họ tên' : null,
              ),
              const SizedBox(height: 16),

              _label('Số điện thoại *'),
              TextFormField(
                controller: _phoneController,
                keyboardType: TextInputType.phone,
                decoration: _decoration(Icons.phone_outlined, 'Ví dụ: 0912xxxxxx'),
                validator: (v) => ContactService.validatePhone(v),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text('Chỉ khách đang có đơn với bạn mới thấy số này.',
                    style: TextStyle(fontSize: 12, color: Colors.grey[600])),
              ),
              const SizedBox(height: 16),

              _label('Giới thiệu bản thân'),
              TextFormField(
                controller: _bioController,
                maxLines: 3,
                decoration: _decoration(Icons.badge_outlined, 'Kinh nghiệm, thế mạnh của bạn...'),
              ),
              const SizedBox(height: 16),

              _label('Địa chỉ'),
              TextFormField(
                controller: _addressController,
                maxLines: 2,
                decoration: _decoration(Icons.location_on_outlined, 'Địa chỉ hiện tại'),
              ),
              const SizedBox(height: 16),

              _label('Xác minh danh tính'),
              Card(
                margin: EdgeInsets.zero,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: Colors.grey.shade300)),
                child: ListTile(
                  leading: const Icon(Icons.verified_user_outlined, color: primaryColor),
                  title: const Text('Hồ sơ CCCD + ảnh chân dung'),
                  subtitle: const Text('Nộp hoặc xem trạng thái duyệt hồ sơ'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const KycScreen())),
                ),
              ),
              const SizedBox(height: 20),

              _label('Dịch vụ cung cấp'),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _availableServices.map((service) {
                  final selected = _selectedServices.contains(service);
                  return FilterChip(
                    label: Text(service),
                    selected: selected,
                    selectedColor: primaryColor.withOpacity(0.15),
                    checkmarkColor: primaryColor,
                    labelStyle: TextStyle(
                      color: selected ? primaryColor : Colors.grey[700],
                      fontWeight: selected ? FontWeight.bold : FontWeight.normal,
                    ),
                    onSelected: (value) {
                      setState(() {
                        if (value) {
                          _selectedServices.add(service);
                        } else {
                          _selectedServices.remove(service);
                        }
                      });
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: 32),

              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  onPressed: _isSaving ? null : _save,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: primaryColor,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  child: _isSaving
                      ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5))
                      : const Text('Lưu thay đổi', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white)),
                ),
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  Widget _label(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(text, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
      );

  InputDecoration _decoration(IconData icon, String hint) => InputDecoration(
        hintText: hint,
        prefixIcon: Icon(icon),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        filled: true,
        fillColor: Colors.white,
      );
}
