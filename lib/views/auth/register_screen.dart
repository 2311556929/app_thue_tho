// lib/views/auth/register_screen.dart
//
// NÂNG CẤP: trước đây kiểm tra dữ liệu bằng if/else thủ công (chỉ báo
// lỗi CHUNG "Vui lòng nhập đầy đủ thông tin"), không có xác nhận mật
// khẩu, không kiểm tra định dạng email/SĐT, không có bước đồng ý điều
// khoản — trải nghiệm đăng ký khá sơ sài so với 1 app thương mại. Giờ:
//   - Dùng Form + validator riêng cho từng trường, báo lỗi ngay tại
//     field bị sai thay vì 1 SnackBar chung chung.
//   - Thêm trường "Xác nhận mật khẩu" để tránh gõ nhầm.
//   - Kiểm tra định dạng email và số điện thoại Việt Nam cơ bản.
//   - Thêm checkbox "Đồng ý điều khoản dịch vụ" bắt buộc trước khi
//     đăng ký — chuẩn hoá luồng đăng ký giống các app thương mại.
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:appthuetho/controllers/auth_controller.dart';
import 'package:appthuetho/services/contact_service.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final TextEditingController nameController = TextEditingController();
  final TextEditingController emailController = TextEditingController();
  final TextEditingController passwordController = TextEditingController();
  final TextEditingController confirmPasswordController = TextEditingController();
  final TextEditingController phoneController = TextEditingController();

  String selectedRole = 'customer';
  bool _isObscure = true;
  bool _isConfirmObscure = true;
  bool _agreedToTerms = false;
  bool _showTermsError = false;

  static final RegExp _emailRegex = RegExp(r'^[\w\.\-]+@[\w\-]+\.[a-zA-Z]{2,}$');

  @override
  void dispose() {
    nameController.dispose();
    emailController.dispose();
    passwordController.dispose();
    confirmPasswordController.dispose();
    phoneController.dispose();
    super.dispose();
  }

  // Hàm tiện ích tạo TextField đẹp mắt, giờ dùng TextFormField để có validator
  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    TextInputType keyboardType = TextInputType.text,
    bool isPassword = false,
    VoidCallback? toggleObscure,
    bool obscureValue = false,
    String? Function(String?)? validator,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.grey.shade100,
        borderRadius: BorderRadius.circular(16),
      ),
      child: TextFormField(
        controller: controller,
        keyboardType: keyboardType,
        obscureText: isPassword ? obscureValue : false,
        style: const TextStyle(fontSize: 16),
        validator: validator,
        decoration: InputDecoration(
          labelText: label,
          labelStyle: TextStyle(color: Colors.grey.shade600),
          prefixIcon: Icon(icon, color: Colors.blueAccent),
          suffixIcon: isPassword
              ? IconButton(
            icon: Icon(
              obscureValue ? Icons.visibility_off : Icons.visibility,
              color: Colors.grey.shade600,
            ),
            onPressed: toggleObscure,
          )
              : null,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide.none,
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: Colors.blueAccent, width: 1.5),
          ),
          errorBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: Colors.redAccent, width: 1.2),
          ),
          contentPadding: const EdgeInsets.symmetric(vertical: 18, horizontal: 20),
        ),
      ),
    );
  }

  // Hàm tiện ích tạo Card chọn vai trò (Role)
  Widget _buildRoleCard(String title, String value, IconData icon) {
    bool isSelected = selectedRole == value;
    return GestureDetector(
      onTap: () => setState(() => selectedRole = value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          color: isSelected ? Colors.blueAccent.withOpacity(0.1) : Colors.transparent,
          border: Border.all(
            color: isSelected ? Colors.blueAccent : Colors.grey.shade300,
            width: isSelected ? 2 : 1,
          ),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          children: [
            Icon(icon, size: 32, color: isSelected ? Colors.blueAccent : Colors.grey.shade500),
            const SizedBox(height: 8),
            Text(
              title,
              style: TextStyle(
                fontSize: 16,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                color: isSelected ? Colors.blueAccent : Colors.grey.shade700,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _handleSubmit(AuthController authController) async {
    FocusScope.of(context).unfocus();

    final formValid = _formKey.currentState?.validate() ?? false;
    setState(() => _showTermsError = !_agreedToTerms);

    if (!formValid || !_agreedToTerms) {
      if (!_agreedToTerms) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Vui lòng đồng ý với điều khoản dịch vụ để tiếp tục'),
            backgroundColor: Colors.orangeAccent,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
        );
      }
      return;
    }

    await authController.registerWithEmail(
      emailController.text.trim(),
      passwordController.text.trim(),
      nameController.text.trim(),
      phoneController.text.trim(),
      selectedRole,
      context,
    );
  }

  @override
  Widget build(BuildContext context) {
    final authController = Provider.of<AuthController>(context);

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.black87),
        centerTitle: true,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header
                const Text(
                  'Tạo tài khoản',
                  style: TextStyle(
                    fontSize: 32,
                    fontWeight: FontWeight.bold,
                    color: Colors.black87,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Vui lòng điền thông tin bên dưới để bắt đầu sử dụng dịch vụ của chúng tôi.',
                  style: TextStyle(fontSize: 15, color: Colors.grey.shade600, height: 1.5),
                ),
                const SizedBox(height: 32),

                // Form Inputs
                _buildTextField(
                  controller: nameController,
                  label: 'Họ và tên',
                  icon: Icons.person_outline,
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) return 'Vui lòng nhập họ và tên';
                    if (value.trim().length < 2) return 'Họ tên quá ngắn';
                    return null;
                  },
                ),
                const SizedBox(height: 16),

                _buildTextField(
                  controller: phoneController,
                  label: 'Số điện thoại',
                  icon: Icons.phone_outlined,
                  keyboardType: TextInputType.phone,
                  // Cùng quy tắc với Firestore Rules của user_private (chuẩn hóa về 0xxxxxxxxx).
                  validator: (value) => ContactService.validatePhone(value),
                ),
                const SizedBox(height: 16),

                _buildTextField(
                  controller: emailController,
                  label: 'Email',
                  icon: Icons.email_outlined,
                  keyboardType: TextInputType.emailAddress,
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) return 'Vui lòng nhập email';
                    if (!_emailRegex.hasMatch(value.trim())) return 'Email không hợp lệ';
                    return null;
                  },
                ),
                const SizedBox(height: 16),

                _buildTextField(
                  controller: passwordController,
                  label: 'Mật khẩu',
                  icon: Icons.lock_outline,
                  isPassword: true,
                  obscureValue: _isObscure,
                  toggleObscure: () => setState(() => _isObscure = !_isObscure),
                  validator: (value) {
                    if (value == null || value.isEmpty) return 'Vui lòng nhập mật khẩu';
                    if (value.length < 6) return 'Mật khẩu phải có ít nhất 6 ký tự';
                    return null;
                  },
                ),
                const SizedBox(height: 16),

                _buildTextField(
                  controller: confirmPasswordController,
                  label: 'Xác nhận mật khẩu',
                  icon: Icons.lock_outline,
                  isPassword: true,
                  obscureValue: _isConfirmObscure,
                  toggleObscure: () => setState(() => _isConfirmObscure = !_isConfirmObscure),
                  validator: (value) {
                    if (value == null || value.isEmpty) return 'Vui lòng xác nhận mật khẩu';
                    if (value != passwordController.text) return 'Mật khẩu xác nhận không khớp';
                    return null;
                  },
                ),
                const SizedBox(height: 24),

                // Phân quyền (Role Selection)
                Text(
                  'Bạn là:',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.grey.shade800),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(child: _buildRoleCard('Khách hàng', 'customer', Icons.supervised_user_circle_outlined)),
                    const SizedBox(width: 16),
                    Expanded(child: _buildRoleCard('Thợ', 'provider', Icons.handyman_outlined)),
                  ],
                ),
                const SizedBox(height: 24),

                // Điều khoản dịch vụ
                InkWell(
                  onTap: () => setState(() {
                    _agreedToTerms = !_agreedToTerms;
                    if (_agreedToTerms) _showTermsError = false;
                  }),
                  borderRadius: BorderRadius.circular(8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Checkbox(
                        value: _agreedToTerms,
                        activeColor: Colors.blueAccent,
                        onChanged: (value) => setState(() {
                          _agreedToTerms = value ?? false;
                          if (_agreedToTerms) _showTermsError = false;
                        }),
                      ),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(top: 14),
                          child: RichText(
                            text: TextSpan(
                              text: 'Tôi đã đọc và đồng ý với ',
                              style: TextStyle(color: Colors.grey.shade700, fontSize: 13.5),
                              children: const [
                                TextSpan(
                                  text: 'Điều khoản dịch vụ',
                                  style: TextStyle(color: Colors.blueAccent, fontWeight: FontWeight.bold),
                                ),
                                TextSpan(text: ' và '),
                                TextSpan(
                                  text: 'Chính sách bảo mật',
                                  style: TextStyle(color: Colors.blueAccent, fontWeight: FontWeight.bold),
                                ),
                                TextSpan(text: ' của chúng tôi.'),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (_showTermsError)
                  Padding(
                    padding: const EdgeInsets.only(left: 12, top: 4),
                    child: Text(
                      'Bạn cần đồng ý điều khoản để tiếp tục',
                      style: TextStyle(color: Colors.redAccent.shade200, fontSize: 12),
                    ),
                  ),
                const SizedBox(height: 24),

                // Submit Button
                SizedBox(
                  width: double.infinity,
                  height: 56,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.blueAccent,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                      elevation: 2,
                    ),
                    onPressed: authController.isLoading ? null : () => _handleSubmit(authController),
                    child: authController.isLoading
                        ? const SizedBox(
                      height: 24,
                      width: 24,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2.5,
                      ),
                    )
                        : const Text(
                      'ĐĂNG KÝ',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                        letterSpacing: 1.2,
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 24),

                // Nút Chuyển Hướng Đăng Nhập
                Center(
                  child: TextButton(
                    onPressed: () => Navigator.pop(context),
                    style: TextButton.styleFrom(
                      foregroundColor: Colors.grey.shade700,
                    ),
                    child: RichText(
                      text: const TextSpan(
                        text: 'Đã có tài khoản? ',
                        style: TextStyle(color: Colors.black54, fontSize: 15),
                        children: [
                          TextSpan(
                            text: 'Đăng nhập',
                            style: TextStyle(
                              color: Colors.blueAccent,
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
