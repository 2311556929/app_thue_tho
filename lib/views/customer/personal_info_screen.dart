// lib/views/customer/personal_info_screen.dart
//
// NÂNG CẤP:
//   1. Avatar: trước đây hiển thị ảnh CỐ ĐỊNH (pravatar giả) và nút máy
//      ảnh không làm gì cả. Giờ hiển thị đúng avatar thật của người
//      dùng (đọc từ Firestore users/{uid}.avatar) và cho phép chọn ảnh
//      từ thư viện / chụp ảnh mới, upload lên Firebase Storage.
//   2. Số điện thoại: trước đây đọc từ
//      FirebaseAuth.currentUser?.phoneNumber — luôn RỖNG vì app này
//      đăng nhập bằng email/mật khẩu chứ không phải Firebase Phone
//      Auth. Giờ đọc/ghi qua ContactService (Phase 6B: user_private/{uid},
//      chỉ chủ tài khoản và Admin đọc được), đồng bộ với các màn hình khác.
//   3. Thêm các trường thông tin chi tiết hơn: Ngày sinh, Giới tính.
import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import '../../services/contact_service.dart';
import '../../utils/image_upload_helper.dart';

class PersonalInfoScreen extends StatefulWidget {
  const PersonalInfoScreen({super.key});

  @override
  State<PersonalInfoScreen> createState() => _PersonalInfoScreenState();
}

class _PersonalInfoScreenState extends State<PersonalInfoScreen> {
  static const primaryColor = Color(0xFF00AEEF);

  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _emailController = TextEditingController();
  final _addressController = TextEditingController();

  String? _avatarUrl;
  File? _pickedAvatar;
  DateTime? _dateOfBirth;
  String? _gender; // 'male' | 'female' | 'other'

  bool _isLoading = false;
  bool _isUploadingAvatar = false;

  @override
  void initState() {
    super.initState();
    _loadUserData();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _addressController.dispose();
    super.dispose();
  }

  Future<void> _loadUserData() async {
    final userId = FirebaseAuth.instance.currentUser?.uid;
    if (userId == null) return;

    setState(() => _isLoading = true);

    try {
      final userDoc = await FirebaseFirestore.instance.collection('users').doc(userId).get();

      // [6B] Số điện thoại nằm ở user_private (chỉ mình đọc được), không còn trong users.
      _phoneController.text = await ContactService().getMyPhone();
      if (userDoc.exists) {
        final data = userDoc.data()!;
        _nameController.text = data['name'] ?? '';
        _emailController.text = data['email'] ?? FirebaseAuth.instance.currentUser?.email ?? '';
        _addressController.text = data['address'] ?? '';
        _avatarUrl = data['avatar'];
        _gender = data['gender'];
        final dobRaw = data['dateOfBirth'];
        if (dobRaw is Timestamp) {
          _dateOfBirth = dobRaw.toDate();
        } else if (dobRaw is String) {
          _dateOfBirth = DateTime.tryParse(dobRaw);
        }
      }
    } catch (e) {
      debugPrint('Lỗi tải thông tin cá nhân: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _pickAndUploadAvatar() async {
    final userId = FirebaseAuth.instance.currentUser?.uid;
    if (userId == null) return;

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

    try {
      final result = await ImageUploadHelper.upload(
        file: _pickedAvatar!,
        folder: 'avatars',
        subId: userId,
      );

      await FirebaseFirestore.instance.collection('users').doc(userId).set(
        {'avatar': result.url, 'updatedAt': FieldValue.serverTimestamp()},
        SetOptions(merge: true),
      );

      if (mounted) {
        setState(() {
          _avatarUrl = result.url;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(result.usedFallback
                ? '✓ Đã cập nhật ảnh đại diện (lưu tạm cục bộ)'
                : '✓ Đã cập nhật ảnh đại diện'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Lỗi tải ảnh lên: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isUploadingAvatar = false);
    }
  }

  Future<void> _pickDateOfBirth() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _dateOfBirth ?? DateTime(now.year - 20),
      firstDate: DateTime(now.year - 100),
      lastDate: now,
    );
    if (picked != null) setState(() => _dateOfBirth = picked);
  }

  Future<void> _saveData() async {
    if (!_formKey.currentState!.validate()) return;

    final userId = FirebaseAuth.instance.currentUser?.uid;
    if (userId == null) return;

    setState(() => _isLoading = true);

    try {
      await ContactService().saveMyPhone(_phoneController.text, uid: userId);
      await FirebaseFirestore.instance.collection('users').doc(userId).set({
        'name': _nameController.text.trim(),
        'email': _emailController.text.trim(),
        'address': _addressController.text.trim(),
        'gender': _gender,
        'dateOfBirth': _dateOfBirth != null ? Timestamp.fromDate(_dateOfBirth!) : null,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('✓ Đã cập nhật thành công'),
            backgroundColor: Colors.green,
          ),
        );
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Lỗi: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey[50],
      appBar: AppBar(
        title: const Text('Thông tin cá nhân'),
        backgroundColor: primaryColor,
        foregroundColor: Colors.white,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Form(
        key: _formKey,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Avatar section — ảnh THẬT của người dùng, có thể chỉnh sửa
              Center(
                child: Stack(
                  children: [
                    CircleAvatar(
                      radius: 60,
                      backgroundColor: Colors.grey[200],
                      backgroundImage: _pickedAvatar != null
                          ? FileImage(_pickedAvatar!) as ImageProvider
                          : (_avatarUrl != null && _avatarUrl!.isNotEmpty)
                              ? smartImageProvider(_avatarUrl!)
                              : null,
                      child: (_pickedAvatar == null && (_avatarUrl == null || _avatarUrl!.isEmpty))
                          ? const Icon(Icons.person, size: 60, color: Colors.grey)
                          : null,
                    ),
                    if (_isUploadingAvatar)
                      Positioned.fill(
                        child: CircleAvatar(
                          radius: 60,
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
                          decoration: const BoxDecoration(
                            color: primaryColor,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.camera_alt,
                            color: Colors.white,
                            size: 20,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 32),

              // Name
              _buildLabel('Họ và tên *'),
              TextFormField(
                controller: _nameController,
                decoration: _inputDecoration(hint: 'Nhập họ và tên', icon: Icons.person_outline),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Vui lòng nhập họ tên';
                  }
                  return null;
                },
              ),

              const SizedBox(height: 20),

              // Phone — lưu ở user_private (Phase 6B): chỉ bạn, Admin và thợ đang làm đơn của bạn thấy.
              _buildLabel('Số điện thoại *'),
              TextFormField(
                controller: _phoneController,
                keyboardType: TextInputType.phone,
                decoration: _inputDecoration(hint: 'Ví dụ: 0912xxxxxx', icon: Icons.phone_outlined),
                validator: (value) => ContactService.validatePhone(value),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  'Chỉ thợ đang làm đơn của bạn mới thấy số này.',
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                ),
              ),

              const SizedBox(height: 20),

              // Email
              _buildLabel('Email'),
              TextFormField(
                controller: _emailController,
                keyboardType: TextInputType.emailAddress,
                decoration: _inputDecoration(hint: 'Nhập email', icon: Icons.email_outlined),
              ),

              const SizedBox(height: 20),

              // Ngày sinh
              _buildLabel('Ngày sinh'),
              GestureDetector(
                onTap: _pickDateOfBirth,
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.grey.shade300),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.cake_outlined, color: Colors.grey),
                      const SizedBox(width: 12),
                      Text(
                        _dateOfBirth == null
                            ? 'Chọn ngày sinh'
                            : DateFormat('dd/MM/yyyy').format(_dateOfBirth!),
                        style: TextStyle(
                          color: _dateOfBirth == null ? Colors.grey.shade500 : Colors.black87,
                          fontSize: 15,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 20),

              // Giới tính
              _buildLabel('Giới tính'),
              Row(
                children: [
                  _buildGenderChip('male', 'Nam', Icons.male),
                  const SizedBox(width: 10),
                  _buildGenderChip('female', 'Nữ', Icons.female),
                  const SizedBox(width: 10),
                  _buildGenderChip('other', 'Khác', Icons.transgender),
                ],
              ),

              const SizedBox(height: 20),

              // Address
              _buildLabel('Địa chỉ'),
              TextFormField(
                controller: _addressController,
                maxLines: 3,
                decoration: _inputDecoration(hint: 'Nhập địa chỉ', icon: Icons.location_on_outlined),
              ),

              const SizedBox(height: 32),

              // Save button
              SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton(
                  onPressed: _isLoading ? null : _saveData,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: primaryColor,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Text(
                    'Lưu thay đổi',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 16),

              // Info box
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.blue[50],
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.blue[200]!),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.info_outline, color: Colors.blue[700]),
                        const SizedBox(width: 8),
                        const Text(
                          'Lưu ý',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '• Email dùng để nhận thông báo\n'
                          '• Địa chỉ giúp tìm thợ gần bạn\n'
                          '• Thông tin ngày sinh/giới tính chỉ hiển thị nội bộ, không công khai',
                      style: TextStyle(color: Colors.grey[700]),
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

  Widget _buildGenderChip(String value, String label, IconData icon) {
    final selected = _gender == value;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _gender = value),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: selected ? primaryColor.withOpacity(0.1) : Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: selected ? primaryColor : Colors.grey.shade300),
          ),
          child: Column(
            children: [
              Icon(icon, size: 20, color: selected ? primaryColor : Colors.grey),
              const SizedBox(height: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: selected ? FontWeight.bold : FontWeight.normal,
                  color: selected ? primaryColor : Colors.grey[700],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  InputDecoration _inputDecoration({required String hint, required IconData icon}) {
    return InputDecoration(
      hintText: hint,
      prefixIcon: Icon(icon),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
      ),
      filled: true,
      fillColor: Colors.white,
    );
  }

  Widget _buildLabel(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
