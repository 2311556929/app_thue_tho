import 'dart:io';
import 'package:flutter/material.dart';
import 'package:appthuetho/widgets/fit_text.dart';
import 'package:image_picker/image_picker.dart';
import 'package:geolocator/geolocator.dart';
import 'package:intl/intl.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import '../../controllers/auth_controller.dart';
import '../../models/job_model.dart';
import '../../models/diagnostic_models.dart';
import '../../models/technician_profile.dart';
import '../../services/contact_service.dart';
import '../../services/job_service.dart';
import '../../controllers/nameplate_scan_controller.dart';
import '../../services/home_asset_service.dart';
import '../../services/nameplate_scan_service.dart';
import '../shared/nameplate/nameplate_capture_screen.dart';
import '../shared/nameplate/nameplate_cards.dart';
import '../../utils/formatters.dart';
import '../../utils/image_upload_helper.dart';
import 'location_picker_screen.dart';
import 'searching_technician_screen.dart';
import 'package:geocoding/geocoding.dart';
import '../../services/ai_service_updated.dart';

// --- DATA MODEL CHO AI GỢI Ý GIÁ ---
class ApplianceIssue {
  final String issueName;
  final String price;
  ApplianceIssue(this.issueName, this.price);
}

class Appliance {
  final String name;
  final List<ApplianceIssue> issues;
  Appliance(this.name, this.issues);
}

class SuggestionItem {
  final String title;
  final String price;
  SuggestionItem(this.title, this.price);
}

class PostJobScreen extends StatefulWidget {
  final String? selectedService;
  final bool isScheduling;
  // ── Luồng "Chẩn đoán 3 lớp" (Bước 3 — Xác nhận & đặt lịch) ──
  // Khi các trường này khác null, màn hình được mở TỪ DiagnosisResultScreen
  // (đã đi qua Bước 1 chọn triệu chứng + Bước 2 xem chẩn đoán), nên sẽ
  // khóa dịch vụ theo thiết bị đã chọn, ẩn phần "AI gợi ý theo mô tả tự do"
  // (đã có chẩn đoán chính xác hơn từ rule engine), và hiển thị tóm tắt
  // chẩn đoán + phí kiểm tra tận nơi phía trên form liên hệ/địa chỉ.
  final String? diagnosticDeviceType;
  final String? diagnosticDeviceBrand;
  final List<String>? diagnosticSymptomCodes;
  final List<String>? diagnosticMediaUrls;
  final String? diagnosticNotes;
  final DiagnosisResult? diagnosisResult;
  // Trụ cột 3.1 (phần 2): đơn đặt TỪ 1 thiết bị trong Tủ đồ Gia đình.
  final String? assetId;
  // Đặt lại thợ cũ / thợ thân thiết: đơn được mời RIÊNG thợ này trước (server kiểm tra lại điều kiện).
  final TechnicianProfile? preferredTechnician;

  const PostJobScreen({
    super.key,
    this.selectedService,
    this.isScheduling = false,
    this.diagnosticDeviceType,
    this.diagnosticDeviceBrand,
    this.diagnosticSymptomCodes,
    this.diagnosticMediaUrls,
    this.diagnosticNotes,
    this.diagnosisResult,
    this.assetId,
    this.preferredTechnician,
  });

  @override
  State<PostJobScreen> createState() => _PostJobScreenState();
}

class _PostJobScreenState extends State<PostJobScreen> {
  final _formKey = GlobalKey<FormState>();
  final JobService _jobService = JobService();
  final TextEditingController _descriptionController = TextEditingController();
  final TextEditingController _addressController = TextEditingController();
  final TextEditingController _phoneController = TextEditingController();

  String? _selectedService;
  File? _selectedImage;
  // Thông số tem (Phase 7): khách chủ động quét / nhập tay, hoặc lấy từ thiết bị trong Tủ đồ.
  // Ảnh sự cố KHÔNG còn tự gửi đi đọc tem.
  NameplateScanOutcome? _nameplate;
  bool _nameplateFromAsset = false;

  List<SuggestionItem> _suggestedIssues = [];
  bool _isAnalyzing = false;
  bool _isTypingOrAnalyzing = false;
  String? _currentEstimatedPrice;

  bool _isLoading = false; // Thêm biến loading này để kiểm soát trạng thái đăng đơn
  // Hình thức thanh toán (đơn giá cố định): WALLET = giữ tiền an toàn trong escrow đến khi nghiệm thu;
  // CASH = trả tiền mặt cho thợ. Đơn chẩn đoán chọn hình thức ở bước duyệt báo giá.
  String _paymentMethod = 'WALLET';
  bool get _isDiagnosticOrder => widget.diagnosticSymptomCodes?.isNotEmpty ?? false;
  bool _isLoadingLocation = false;
  bool _isLocaleReady = false;

  double? _latitude;
  double? _longitude;
  DateTime? _scheduledDateTime;

  final List<Appliance> _appliancesData = [
    Appliance('Sửa điện', [
      ApplianceIssue('Chập điện, nhảy aptomat', '150k - 300k'),
      ApplianceIssue('Sửa/thay ổ cắm, công tắc', '100k - 200k'),
      ApplianceIssue('Mất điện cục bộ', '200k - 400k'),
    ]),
    Appliance('Sửa nước', [
      ApplianceIssue('Rò rỉ ống nước', '150k - 350k'),
      ApplianceIssue('Hư vòi nước, bồn cầu', '100k - 250k'),
      ApplianceIssue('Thông tắc nghẹt', '250k - 500k'),
    ]),
    Appliance('Sửa điều hòa', [
      ApplianceIssue('Máy không lạnh / Yếu lạnh', '250k - 400k'),
      ApplianceIssue('Chảy nước cục lạnh', '200k - 300k'),
      ApplianceIssue('Nạp gas bổ sung', '250k - 500k'),
      ApplianceIssue('Cục nóng kêu to', '350k - 700k'),
    ]),
    Appliance('Vệ sinh máy lạnh', [
      ApplianceIssue('Vệ sinh máy lạnh treo tường', '150k - 200k'),
      ApplianceIssue('Vệ sinh máy lạnh âm trần', '300k - 450k'),
    ]),
    Appliance('Sửa tủ lạnh', [
      ApplianceIssue('Ngăn mát không lạnh', '250k - 450k'),
      ApplianceIssue('Tủ đóng tuyết dày', '200k - 350k'),
      ApplianceIssue('Kêu to, rung lắc mạnh', '150k - 300k'),
      ApplianceIssue('Hết gas / Thủng dàn', '400k - 800k'),
    ]),
    Appliance('Sửa máy giặt', [
      ApplianceIssue('Không cấp nước / Nước tràn', '200k - 350k'),
      ApplianceIssue('Không xả nước / Không vắt', '250k - 450k'),
      ApplianceIssue('Kêu to, đập thùng', '300k - 500k'),
      ApplianceIssue('Mất nguồn, liệt phím', '350k - 600k'),
    ]),
    Appliance('Sửa TV', [
      ApplianceIssue('Mất nguồn, không lên hình', '300k - 500k'),
      ApplianceIssue('Có tiếng không có hình', '400k - 800k'),
      ApplianceIssue('Nhòe màu, sọc màn hình', 'Thợ kiểm tra báo giá'),
    ]),
    Appliance('Lò vi sóng', [
      ApplianceIssue('Không nóng', '250k - 450k'),
      ApplianceIssue('Đĩa không quay', '150k - 250k'),
      ApplianceIssue('Đánh lửa bên trong', '200k - 350k'),
    ]),
  ];

  List<String> _services = [];

  @override
  void initState() {
    super.initState();
    final user = context.read<AuthController>().currentUser;
    if (user != null) {
      _phoneController.text = user.phone;
    }
    _services = _appliancesData.map((e) => e.name).toList();
    _services.add('Thợ khác');
    // Đặt lại thợ cũ: chỉ cho chọn dịch vụ thợ đó nhận (server cũng chặn nếu sai).
    final preferredServices = widget.preferredTechnician?.serviceTypes ?? const <String>[];
    if (preferredServices.isNotEmpty) {
      final filtered = _services.where(preferredServices.contains).toList();
      _services = filtered.isNotEmpty ? filtered : List<String>.from(preferredServices);
    }
    _loadAssetNameplate();

    if (_isDiagnosticFlow) {
      // Đến từ luồng "Chẩn đoán 3 lớp": khóa dịch vụ theo thiết bị đã
      // chọn ở Bước 1, và tự điền mô tả từ các triệu chứng đã chọn để
      // khách không phải gõ lại (vẫn có thể bổ sung thêm bên dưới).
      _selectedService = widget.diagnosticDeviceType;
      final notes = widget.diagnosticNotes?.trim() ?? '';
      _descriptionController.text = notes.isNotEmpty
          ? notes
          : 'Đã chọn triệu chứng qua checklist chẩn đoán ở bước trước.';
    } else if (widget.selectedService != null && _services.contains(widget.selectedService)) {
      _selectedService = widget.selectedService;
    } else if (widget.selectedService != null) {
      _selectedService = 'Thợ khác';
    }

    _getCurrentLocation();
    _descriptionController.addListener(_onDescriptionChanged);
    initializeDateFormatting('vi', null).then((_) {
      if (mounted) setState(() => _isLocaleReady = true);
    });
  }

  bool get _isDiagnosticFlow => widget.diagnosticDeviceType != null;

  @override
  void dispose() {
    _descriptionController.removeListener(_onDescriptionChanged);
    _descriptionController.dispose();
    _addressController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  void _onDescriptionChanged() {
    String text = _descriptionController.text.toLowerCase();
    if (text.isEmpty) {
      setState(() {
        _suggestedIssues = [];
        _isTypingOrAnalyzing = false;
        _currentEstimatedPrice = null;
      });
      return;
    }
    List<SuggestionItem> matches = [];
    for (var app in _appliancesData) {
      for (var issue in app.issues) {
        if (issue.issueName.toLowerCase().contains(text) || text.contains(issue.issueName.toLowerCase())) {
          matches.add(SuggestionItem("${app.name} - ${issue.issueName}", issue.price));
        }
      }
    }
    setState(() {
      _suggestedIssues = matches;
      _isTypingOrAnalyzing = true;
    });
  }

  Future<void> _getCurrentLocation() async {
    setState(() => _isLoadingLocation = true);
    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) throw 'Vui lòng bật GPS/Định vị trên điện thoại';
      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) throw 'Chưa cấp quyền truy cập vị trí';
      }
      Position position = await Geolocator.getCurrentPosition(desiredAccuracy: LocationAccuracy.high);
      List<Placemark> placemarks = await placemarkFromCoordinates(position.latitude, position.longitude);
      setState(() {
        _latitude = position.latitude;
        _longitude = position.longitude;
        if (placemarks.isNotEmpty) {
          Placemark place = placemarks.first;
          List<String> addressParts = [];
          if (place.street != null && place.street!.isNotEmpty) addressParts.add(place.street!);
          if (place.subLocality != null && place.subLocality!.isNotEmpty) addressParts.add(place.subLocality!);
          if (place.subAdministrativeArea != null && place.subAdministrativeArea!.isNotEmpty) addressParts.add(place.subAdministrativeArea!);
          if (place.administrativeArea != null && place.administrativeArea!.isNotEmpty) addressParts.add(place.administrativeArea!);
          _addressController.text = addressParts.join(', ');
        }
      });
    } catch (e) {
      // ĐÃ SỬA: trước đây lỗi (mất quyền, tắt GPS...) bị NUỐT ÂM THẦM và
      // tự gán cứng 1 toạ độ mặc định ở trung tâm TP.HCM — khách không hề
      // biết vị trí đơn của mình bị SAI, dẫn tới việc khớp thợ gần đó
      // hoàn toàn vô nghĩa (thợ có thể cách xa thật hàng chục km). Giờ
      // báo lỗi rõ ràng và mời khách tự chọn vị trí trên bản đồ thay vì
      // âm thầm dùng toạ độ giả.
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Không thể lấy vị trí GPS: $e. Vui lòng chọn vị trí trên bản đồ.')),
        );
      }
    } finally {
      setState(() => _isLoadingLocation = false);
    }
  }

  // ĐÃ THÊM: cho khách chủ động chọn/điều chỉnh vị trí chính xác trên bản
  // đồ (kéo ghim), thay vì chỉ phụ thuộc hoàn toàn vào độ chính xác GPS.
  Future<void> _openLocationPicker() async {
    final initialLat = _latitude ?? 10.7769;
    final initialLng = _longitude ?? 106.7009;

    final result = await Navigator.push<PickedLocation>(
      context,
      MaterialPageRoute(
        builder: (_) => LocationPickerScreen(initialLatitude: initialLat, initialLongitude: initialLng),
      ),
    );

    if (result != null && mounted) {
      setState(() {
        _latitude = result.latitude;
        _longitude = result.longitude;
        _addressController.text = result.address;
      });
    }
  }

  Future<void> _pickImage(ImageSource source) async {
    final picker = ImagePicker();
    // Nén ảnh ngay khi chọn (chất lượng 70%, rộng tối đa 1280px) để đảm
    // bảo luôn nằm trong giới hạn dung lượng khi upload (xem
    // image_upload_helper.dart), đồng thời gửi/tải ảnh nhanh hơn.
    final XFile? image = await picker.pickImage(
      source: source,
      imageQuality: 70,
      maxWidth: 1280,
    );
    if (image != null) {
      setState(() {
        _selectedImage = File(image.path);
        _isTypingOrAnalyzing = false;
      });
      await _analyzeImage();
    }
  }

  /// Thiết bị từ Tủ đồ đã có thông số tem → mang sang đơn (best-effort, lỗi thì bỏ qua).
  Future<void> _loadAssetNameplate() async {
    final assetId = widget.assetId;
    if (assetId == null) return;
    try {
      final asset = await HomeAssetService().getAsset(assetId);
      final fields = NameplateFields.fromAsset(asset);
      if (!mounted || _nameplate != null || fields.detailRows.isEmpty) return;
      setState(() {
        _nameplate = NameplateScanOutcome(
          scanId: asset['nameplateScanId'] as String?,
          fields: fields,
          imageUrl: asset['nameplateImageUrl'] as String?,
          manual: asset['nameplateScanId'] == null,
        );
        _nameplateFromAsset = true;
      });
    } catch (e) {
      debugPrint('Không tải được thông số thiết bị từ Tủ đồ: $e');
    }
  }

  /// Thông số khách tự nhập (không có lượt quét để gắn đơn) được ghi kèm mô tả gửi thợ.
  String _descriptionWithNameplate() {
    final text = _descriptionController.text.trim();
    final n = _nameplate;
    if (n == null || n.scanId != null || n.fields.descriptionLine.isEmpty) return text;
    return '$text\n[Thông số thiết bị] ${n.fields.descriptionLine}';
  }

  Future<void> _openNameplateScan() async {
    final outcome = await NameplateCaptureScreen.open(context, purpose: NameplatePurpose.customerJob);
    if (outcome == null || !mounted) return;
    setState(() {
      _nameplate = outcome;
      _nameplateFromAsset = false;
    });
  }

  Future<void> _analyzeImage() async {
    if (_selectedImage == null) return;
    setState(() => _isAnalyzing = true);
    try {
      List<String> aiTextSuggestions = await AiService.analyzeAppliance(_selectedImage!);
      List<SuggestionItem> processedItems = [];
      for (String sugg in aiTextSuggestions) {
        String matchPrice = 'Thương lượng với thợ';
        for (var app in _appliancesData) {
          for (var issue in app.issues) {
            if (sugg.toLowerCase().contains(issue.issueName.toLowerCase())) {
              matchPrice = issue.price;
            }
          }
        }
        processedItems.add(SuggestionItem(sugg, matchPrice));
      }
      setState(() {
        _suggestedIssues = processedItems;
        _isTypingOrAnalyzing = true;
      });
    } finally {
      setState(() => _isAnalyzing = false);
    }
  }

  Future<void> _pickSchedule() async {
    final now = DateTime.now();
    final pickedDate = await showDatePicker(context: context, initialDate: now.add(const Duration(days: 1)), firstDate: now, lastDate: now.add(const Duration(days: 365)));
    if (pickedDate == null) return;
    final pickedTime = await showTimePicker(context: context, initialTime: TimeOfDay.now());
    if (pickedTime == null) return;
    setState(() {
      _scheduledDateTime = DateTime(pickedDate.year, pickedDate.month, pickedDate.day, pickedTime.hour, pickedTime.minute);
    });
  }

  Future<void> _submitJob() async {
    if (!_formKey.currentState!.validate()) return;

    if (_latitude == null || _longitude == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Vui lòng cung cấp vị trí để tìm thợ gần nhất')),
      );
      return;
    }

    if (widget.isScheduling && _scheduledDateTime == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Vui lòng chọn thời gian hẹn cho lịch sửa chữa')),
      );
      return;
    }

    final user = context.read<AuthController>().currentUser;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Vui lòng đăng nhập')),
      );
      return;
    }

    setState(() => _isLoading = true);

    try {
      // [6B] Số liên hệ lưu ở user_private (thợ nhận đơn hỏi server mới thấy). Khách đổi số ở đây thì lưu lại
      // để thợ gọi đúng số này — trước đây ô này được nhập nhưng không gửi đi đâu cả.
      final typedPhone = ContactService.normalizePhone(_phoneController.text);
      if (typedPhone != null && typedPhone != ContactService.normalizePhone(user.phone)) {
        await ContactService().saveMyPhone(typedPhone);
        if (!mounted) return;
        final auth = context.read<AuthController>();
        if (auth.currentUser != null) auth.currentUser = auth.currentUser!.copyWith(phone: typedPhone);
      }

      // Ảnh được upload thật lên Firebase Storage và lấy về download URL
      // (thay vì ảnh giả cứng như trước đây).
      String? imageUrl;
      if (_selectedImage != null) {
        try {
          final result = await ImageUploadHelper.upload(
            file: _selectedImage!,
            folder: 'job_images',
            subId: user.id,
          );
          imageUrl = result.url;
        } catch (e) {
          // Nếu upload lỗi (mất mạng, Storage rules chặn...) thì vẫn cho
          // đăng đơn bình thường, chỉ là không có ảnh đính kèm.
          debugPrint('Lỗi upload ảnh: $e');
          imageUrl = null;
        }
      } else if (_isDiagnosticFlow && (widget.diagnosticMediaUrls?.isNotEmpty ?? false)) {
        // Chưa chọn ảnh mới ở màn hình này -> dùng lại ảnh minh chứng đã
        // chụp ở Bước 1 (chọn triệu chứng) để không bắt khách chụp 2 lần.
        imageUrl = widget.diagnosticMediaUrls!.first;
      }

      // ĐÃ SỬA: trước đây hàm này ghi THẲNG vào Firestore và tự đi tìm thợ
      // gần nhất ở client — hoàn toàn bỏ qua backend, nên các nâng cấp
      // quan trọng (đặt cọc 10% cho lịch hẹn, phụ phí +10%, hoa hồng khi
      // hoàn thành...) sẽ KHÔNG BAO GIỜ được áp dụng dù backend đã hỗ
      // trợ. Giờ gọi qua JobService (POST /api/jobs) để backend là nơi
      // DUY NHẤT quyết định giá, cọc, và khớp đơn.
      final draftJob = Job(
        id: '',
        customerId: user.id,
        serviceType: _selectedService ?? 'Thợ khác',
        description: _descriptionWithNameplate(),
        imagePath: imageUrl,
        latitude: _latitude!,
        longitude: _longitude!,
        customerName: user.name,
        customerAddress: _addressController.text.trim(),
        createdAt: DateTime.now(),
        scheduledTime: _scheduledDateTime,
      );

      final result = await _jobService.createJobAndGetSuggestions(
        draftJob,
        jobType: widget.isScheduling ? 'scheduled' : 'immediate',
        deviceType: widget.diagnosticDeviceType,
        deviceBrand: widget.diagnosticDeviceBrand,
        symptomCodes: widget.diagnosticSymptomCodes,
        mediaUrls: widget.diagnosticMediaUrls,
        assetId: widget.assetId,
        // Đơn chẩn đoán: chỉ giữ phí kiểm tra bằng ví; hình thức thanh toán chính chọn khi duyệt báo giá.
        paymentMethod: _isDiagnosticOrder ? 'WALLET' : _paymentMethod,
        preferredTechnicianId: widget.preferredTechnician?.id,
      );

      setState(() => _isLoading = false);
      if (!mounted) return;

      if (result['success'] != true) {
        if (result['insufficientDeposit'] == true) {
          final hint = !_isDiagnosticOrder && _paymentMethod == 'WALLET'
              ? '\n\nBạn có thể nạp thêm tiền vào ví hoặc chọn "Tiền mặt".'
              : '';
          await _showInsufficientDepositDialog('${result['message'] ?? 'Số dư ví không đủ'}$hint');
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(result['message'] ?? 'Không thể tạo đơn, vui lòng thử lại')),
          );
        }
        return;
      }

      final jobId = result['jobId'] as String;
      // Gắn tem đã xác nhận vào đơn vừa tạo (thợ xem trước, đối chiếu khi đến nhà).
      // Lỗi gắn không chặn đơn: thợ vẫn quét lại tại chỗ.
      final scanIdToAttach = _nameplate?.scanId;
      if (scanIdToAttach != null) {
        try {
          await NameplateScanService().attach(scanId: scanIdToAttach, jobId: jobId);
        } catch (e) {
          debugPrint('Không gắn được kết quả quét tem vào đơn: $e');
        }
      }
      final suggestedTechnicians = List<Map<String, dynamic>>.from(result['suggestedTechnicians'] ?? []);

      if (suggestedTechnicians.isNotEmpty) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (_) => SearchingTechnicianScreen(
              jobId: jobId,
              suggestedTechnicians: suggestedTechnicians,
            ),
          ),
        );
      } else {
        // HIỂN THỊ THÔNG BÁO KHI KHÔNG CÓ THỢ NHƯNG ĐƠN VẪN ĐƯỢC TẠO
        final depositAmount = (result['depositAmount'] ?? 0).toDouble();
        showDialog(
          context: context,
          barrierDismissible: false,
          builder: (context) => AlertDialog(
            scrollable: true, // nội dung dài vẫn cuộn được trên màn hình thấp
            title: const Text('✓ Đã tạo đơn thành công'),
            content: Text(
              'Hiện chưa có thợ gần bạn.\n\n'
              'Đơn của bạn đã được lưu và sẽ được thợ nhận khi họ online.\n\n'
              '${widget.isScheduling && depositAmount > 0 ? 'Bạn đã được giữ cọc ${formatVnd(depositAmount)} cho lịch hẹn này. Số tiền sẽ được hoàn lại đầy đủ nếu hệ thống không tìm được thợ nhận.\n\n' : ''}'
              'Chúng tôi sẽ thông báo cho bạn ngay khi có thợ nhận đơn!',
            ),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            actions: [
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF00AEEF)),
                onPressed: () => Navigator.of(context).popUntil((route) => route.isFirst),
                child: const Text('Về trang chủ'),
              ),
            ],
          ),
        );
      }
    } catch (e) {
      setState(() => _isLoading = false);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Lỗi: $e')));
    }
  }

  /// Banner "Đặt lại thợ cũ": nói rõ thợ được ưu tiên bao lâu và ưu đãi đang áp dụng.
  Widget _buildPreferredTechBanner(TechnicianProfile tech) {
    final loyal = tech.level == LoyaltyLevel.loyal;
    final color = loyal ? const Color(0xFFE11D48) : const Color(0xFF0EA5E9);
    const policy = LoyaltyPolicy();
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(loyal ? Icons.favorite_rounded : Icons.history_rounded, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Đặt lại ${loyal ? 'thợ thân thiết' : 'thợ cũ'}: ${tech.name}',
                  style: TextStyle(fontWeight: FontWeight.w700, color: color, fontSize: 14),
                ),
                const SizedBox(height: 4),
                Text(
                  'Đơn được gửi riêng cho thợ này trong khoảng ${policy.preferredWindowLabel}. '
                  'Nếu thợ bận hoặc từ chối, hệ thống tự tìm thợ khác gần bạn — bạn không cần đặt lại.'
                  '${loyal ? '\nƯu đãi thân thiết: bảo hành tối thiểu ${policy.loyalMinWarrantyDays} ngày.' : ''}',
                  style: TextStyle(fontSize: 12.5, color: Colors.grey.shade700, height: 1.4),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showInsufficientDepositDialog(String? message) {
    return showDialog(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true, // nội dung dài vẫn cuộn được trên màn hình thấp
        title: const Text('💰 Số dư ví không đủ'),
        content: Text(
          message ??
              'Đặt lịch hẹn cần đặt cọc 10% giá trị đơn. Vui lòng nạp thêm tiền vào ví trước khi đặt lịch.',
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Để sau'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF00AEEF)),
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Đã hiểu'),
          ),
        ],
      ),
    );
  }

  // --- WIDGET TIỆN ÍCH CHO GIAO DIỆN MỚI ---
  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.bold,
          color: Color(0xFF1F2937), // Dark grey
        ),
      ),
    );
  }

  Widget _buildCardContainer({required Widget child}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            spreadRadius: 0,
            blurRadius: 20,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: child,
    );
  }

  InputDecoration _buildInputDecoration({required String hintText, IconData? prefixIcon}) {
    return InputDecoration(
      hintText: hintText,
      hintStyle: TextStyle(color: Colors.grey.shade400, fontSize: 14),
      prefixIcon: prefixIcon != null ? Icon(prefixIcon, color: Colors.grey.shade600, size: 20) : null,
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: Colors.grey.shade200),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: Colors.grey.shade200),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: Color(0xFF00AEEF), width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: Colors.red, width: 1),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Định nghĩa màu chủ đạo
    const Color primaryColor = Color(0xFF00AEEF);
    const Color backgroundColor = Color(0xFFF9FAFB);

    return Scaffold(
      backgroundColor: backgroundColor,
      appBar: AppBar(
        title: Text(
          widget.isScheduling ? 'Đặt lịch hẹn' : 'Đặt dịch vụ mới',
          style: const TextStyle(fontWeight: FontWeight.w600, color: Colors.white, fontSize: 18),
        ),
        centerTitle: true,
        backgroundColor: primaryColor,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios, color: Colors.white, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: Form(
        key: _formKey,
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // --- SECTION 1: DỊCH VỤ & THỜI GIAN ---
              if (widget.preferredTechnician != null) ...[
                _buildPreferredTechBanner(widget.preferredTechnician!),
                const SizedBox(height: 16),
              ],
              _buildSectionHeader(widget.isScheduling ? '1. Dịch vụ & Lịch hẹn' : '1. Chọn loại dịch vụ'),
              if (_isDiagnosticFlow) _buildDiagnosisSummaryCard(),
              if (_isDiagnosticFlow) const SizedBox(height: 12),
              _buildCardContainer(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Bạn cần sửa thiết bị gì? *', style: TextStyle(fontSize: 14, color: Colors.grey, fontWeight: FontWeight.w500)),
                    const SizedBox(height: 8),
                    DropdownButtonFormField<String>(
                      value: _selectedService,
                      style: const TextStyle(color: Colors.black87, fontSize: 15),
                      decoration: _buildInputDecoration(hintText: 'Chọn một loại dịch vụ'),
                      items: _services.map((service) => DropdownMenuItem(value: service, child: Text(service))).toList(),
                      onChanged: _isDiagnosticFlow ? null : (value) => setState(() => _selectedService = value),
                      validator: (value) => value == null ? 'Vui lòng chọn một loại dịch vụ' : null,
                      icon: const Icon(Icons.keyboard_arrow_down, color: Colors.grey),
                    ),
                    if (_isDiagnosticFlow) ...[
                      const SizedBox(height: 6),
                      Text('Đã xác định từ checklist triệu chứng ở bước trước', style: TextStyle(fontSize: 11.5, color: Colors.grey.shade500)),
                    ],

                    if (widget.isScheduling) ...[
                      const SizedBox(height: 16),
                      const Text('Thời gian bạn rảnh? *', style: TextStyle(fontSize: 14, color: Colors.grey, fontWeight: FontWeight.w500)),
                      const SizedBox(height: 8),
                      GestureDetector(
                        onTap: _pickSchedule,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                          decoration: BoxDecoration(
                            border: Border.all(color: Colors.grey.shade200),
                            borderRadius: BorderRadius.circular(16),
                            color: Colors.white,
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.calendar_month, color: primaryColor, size: 20),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  _scheduledDateTime == null
                                      ? 'Chọn ngày và giờ hẹn cụ thể'
                                      : (_isLocaleReady ? DateFormat('EEEE, dd/MM/yyyy - HH:mm', 'vi').format(_scheduledDateTime!) : 'Đang tải lịch...'),
                                  style: TextStyle(color: _scheduledDateTime == null ? Colors.grey.shade400 : Colors.black87, fontSize: 15),
                                ),
                              ),
                              Icon(Icons.access_time_filled, color: Colors.grey.shade400, size: 20),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),

              if (widget.isScheduling)
                Padding(
                  padding: const EdgeInsets.only(top: 12, bottom: 12),
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF7ED),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: Colors.orange.shade200),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.shield_outlined, color: Colors.orange.shade700, size: 22),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Chính sách đặt lịch hẹn',
                                style: TextStyle(color: Colors.orange.shade900, fontWeight: FontWeight.bold, fontSize: 14),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                '• Giá dịch vụ đặt lịch cao hơn 10% so với đặt đơn thường (thợ ưu tiên giữ đúng khung giờ cho bạn).\n'
                                '• Bạn cần đặt cọc 10% giá trị đơn ngay khi tạo lịch hẹn; thợ nhận lịch cũng phải cọc 10% tương tự.\n'
                                '• Nếu 2 bên hẹn thành công, cả 2 khoản cọc được hoàn lại đầy đủ vào ví.\n'
                                '• Nếu một bên hủy sau khi đã chốt kèo, bên đó mất cọc — số tiền sẽ chuyển cho bên còn lại.',
                                style: TextStyle(color: Colors.orange.shade800, fontSize: 12.5, height: 1.5),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 12),

              // --- SECTION 2: MÔ TẢ & HÌNH ẢNH ---
              _buildSectionHeader('2. Tình trạng & Hình ảnh'),
              _buildCardContainer(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Mô tả chi tiết tình trạng *', style: TextStyle(fontSize: 14, color: Colors.grey, fontWeight: FontWeight.w500)),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: _descriptionController,
                      maxLines: 4,
                      style: const TextStyle(fontSize: 15, height: 1.4),
                      decoration: _buildInputDecoration(hintText: 'Mô tả vấn đề thiết bị của bạn đang gặp phải, các dấu hiệu lỗi...'),
                      validator: (value) => (value == null || value.trim().isEmpty) ? 'Vui lòng nhập mô tả tình trạng chi tiết' : null,
                    ),

                    const SizedBox(height: 16),
                    NameplateAttachCard(
                      outcome: _nameplate,
                      sourceLabel: _nameplateFromAsset ? 'Từ Tủ đồ' : null,
                      onScan: _openNameplateScan,
                      onRemove: () => setState(() {
                        _nameplate = null;
                        _nameplateFromAsset = false;
                      }),
                    ),
                    const SizedBox(height: 12),
                    // Vùng picker hình ảnh được nâng cấp
                    if (_selectedImage == null)
                      GestureDetector(
                        onTap: () {
                          // Hiển thịBottomSheet để chọn nguồn ảnh
                          showModalBottomSheet(
                            context: context,
                            shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
                            builder: (builder) {
                              return Padding(
                                padding: const EdgeInsets.all(20),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Text('Chọn nguồn ảnh thiết bị', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                                    const SizedBox(height: 20),
                                    Row(
                                      children: [
                                        Expanded(child: _buildImageSourceButton(Icons.camera_alt, 'Chụp ảnh mới', primaryColor, () {
                                          Navigator.pop(context);
                                          _pickImage(ImageSource.camera);
                                        })),
                                        const SizedBox(width: 16),
                                        Expanded(child: _buildImageSourceButton(Icons.photo_library, 'Chọn từ thư viện', primaryColor, () {
                                          Navigator.pop(context);
                                          _pickImage(ImageSource.gallery);
                                        })),
                                      ],
                                    ),
                                    const SizedBox(height: 10),
                                  ],
                                ),
                              );
                            },
                          );
                        },
                        child: Container(
                          width: double.infinity,
                          height: 140,
                          decoration: BoxDecoration(
                            color: const Color(0xFFF0F9FF), // Rất nhẹ xanh
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: primaryColor.withOpacity(0.3), style: BorderStyle.solid, width: 1.5),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.add_a_photo_outlined, color: primaryColor, size: 40),
                              const SizedBox(height: 12),
                              const Text('Thêm hình ảnh thiết bị lỗi', style: TextStyle(color: primaryColor, fontWeight: FontWeight.w600, fontSize: 15)),
                              const SizedBox(height: 4),
                              Text('(Giúp thợ đoán bệnh & AI báo giá chính xác)', textAlign: TextAlign.center, style: TextStyle(color: Colors.grey.shade600, fontSize: 12)),
                            ],
                          ),
                        ),
                      )
                    else
                      Stack(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(16),
                            child: Image.file(_selectedImage!, height: 180, width: double.infinity, fit: BoxFit.cover),
                          ),
                          Positioned(
                            top: 10, right: 10,
                            child: GestureDetector(
                              onTap: () => setState(() { _selectedImage = null; _suggestedIssues = []; _currentEstimatedPrice = null; }),
                              child: Container(
                                padding: const EdgeInsets.all(6),
                                decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
                                child: const Icon(Icons.close, color: Colors.white, size: 20),
                              ),
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              // --- SECTION: AI ANALYSIS ---
              if (_isAnalyzing && !_isDiagnosticFlow)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  margin: const EdgeInsets.only(bottom: 24),
                  decoration: BoxDecoration(color: const Color(0xFFE0F2FE), borderRadius: BorderRadius.circular(12)),
                  child: Row(
                    children: const [
                      SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2.5, color: primaryColor)),
                      SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Công nghệ AI đang phân tích lỗi & gợi ý giá...',
                          style: TextStyle(color: Color(0xFF0369A1), fontStyle: FontStyle.italic, fontWeight: FontWeight.w500),
                        ),
                      ),
                    ],
                  ),
                ),

              if (!_isAnalyzing && _isTypingOrAnalyzing && !_isDiagnosticFlow)
                Padding(
                  padding: const EdgeInsets.only(bottom: 24),
                  child: _suggestedIssues.isNotEmpty
                      ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: const [
                          Icon(Icons.auto_awesome, color: Colors.green, size: 18),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text('AI gợi ý vấn đề & mức giá tham khảo:', style: TextStyle(color: Colors.green, fontWeight: FontWeight.bold, fontSize: 15)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 10.0,
                        runSpacing: 8.0,
                        children: _suggestedIssues.map((item) => GestureDetector(
                          onTap: () {
                            _descriptionController.text = item.title;
                            _descriptionController.selection = TextSelection.fromPosition(TextPosition(offset: _descriptionController.text.length));
                            setState(() => _currentEstimatedPrice = item.price);
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                            decoration: BoxDecoration(
                              color: const Color(0xFFECFDF5),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: Colors.green.shade200),
                            ),
                            child: Text(
                              '${item.title} (${item.price})',
                              style: TextStyle(color: Colors.green.shade900, fontWeight: FontWeight.w500, fontSize: 13),
                            ),
                          ),
                        )).toList(),
                      ),
                    ],
                  )
                      : Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(color: const Color(0xFFF0F9FF), borderRadius: BorderRadius.circular(16), border: Border.all(color: Colors.blue.shade200)),
                    child: const Text("💡 Tip: Nhập mô tả chi tiết hơn hoặc chụp ảnh lỗi để nhận gợi ý giá từ AI chính xác nhất nhé!", style: TextStyle(color: Color(0xFF0369A1), fontSize: 14, height: 1.4)),
                  ),
                ),

              if (_currentEstimatedPrice != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 24.0),
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF7ED),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: Colors.orange.shade200),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.info_outline, color: Colors.orange.shade700, size: 22),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Giá AI tham khảo: $_currentEstimatedPrice', style: TextStyle(color: Colors.orange.shade900, fontWeight: FontWeight.bold, fontSize: 15)),
                              const SizedBox(height: 4),
                              Text('(Giá cuối cùng thợ sẽ chốt sau khi kiểm tra trực tiếp)', style: TextStyle(color: Colors.orange.shade800, fontSize: 12, height: 1.3)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

              // --- SECTION 3: LIÊN HỆ & ĐỊA CHỈ ---
              _buildSectionHeader('3. Liên hệ & Địa chỉ'),
              _buildCardContainer(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Số điện thoại liên hệ *', style: TextStyle(fontSize: 14, color: Colors.grey, fontWeight: FontWeight.w500)),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: _phoneController,
                      keyboardType: TextInputType.phone,
                      style: const TextStyle(fontSize: 15),
                      decoration: _buildInputDecoration(hintText: 'Ví dụ: 0912xxxxxx', prefixIcon: Icons.phone_enabled_outlined),
                      validator: (value) => ContactService.validatePhone(value),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        'Chỉ thợ nhận đơn mới thấy số này, và chỉ trong lúc đơn đang thực hiện.',
                        style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                      ),
                    ),

                    const SizedBox(height: 16),
                    const Text('Địa chỉ thiết bị *', style: TextStyle(fontSize: 14, color: Colors.grey, fontWeight: FontWeight.w500)),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: _addressController,
                      style: const TextStyle(fontSize: 15),
                      decoration: _buildInputDecoration(
                        hintText: 'Nhập địa chỉ của bạn hoặc dùng GPS',
                        prefixIcon: Icons.home_work_outlined,
                      ).copyWith(
                        suffixIcon: _isLoadingLocation
                            ? const Padding(padding: EdgeInsets.all(14), child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: primaryColor)))
                            : IconButton(icon: const Icon(Icons.my_location, color: primaryColor, size: 20), onPressed: _getCurrentLocation),
                      ),
                      validator: (value) => (value == null || value.trim().isEmpty) ? 'Vui lòng nhập địa chỉ của thiết bị' : null,
                    ),
                    const SizedBox(height: 8),
                    // ĐÃ THÊM: cho khách tự xác nhận/điều chỉnh vị trí trên
                    // bản đồ — đặc biệt hữu ích khi GPS không chính xác.
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: _openLocationPicker,
                        icon: const Icon(Icons.map_outlined, size: 18, color: primaryColor),
                        label: const Text('Chọn vị trí chính xác trên bản đồ', style: TextStyle(color: primaryColor, fontWeight: FontWeight.w600)),
                        style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(0, 0)),
                      ),
                    ),
                  ],
                ),
              ),

              if (!_isDiagnosticOrder) ...[
                const SizedBox(height: 24),
                _buildSectionHeader('Hình thức thanh toán'),
                _buildCardContainer(
                  child: Column(
                    children: [
                      RadioListTile<String>(
                        value: 'WALLET',
                        groupValue: _paymentMethod,
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Ví ứng dụng (khuyên dùng)'),
                        subtitle: const Text('Tiền được giữ an toàn, chỉ chuyển cho thợ sau khi bạn nghiệm thu bằng mã'),
                        onChanged: _isLoading ? null : (v) => setState(() => _paymentMethod = v!),
                      ),
                      RadioListTile<String>(
                        value: 'CASH',
                        groupValue: _paymentMethod,
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Tiền mặt'),
                        subtitle: const Text('Trả trực tiếp cho thợ khi xong việc'),
                        onChanged: _isLoading ? null : (v) => setState(() => _paymentMethod = v!),
                      ),
                    ],
                  ),
                ),
              ],

              const SizedBox(height: 40),

              // --- NÚT BẤM CHỐT - ĐƯỢC NÂNG CẤP CHUYÊN NGHIỆP ---
              SizedBox(
                width: double.infinity,
                height: 56,
                child: ElevatedButton(
                  onPressed: _isLoading ? null : _submitJob,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: primaryColor,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)), // Bo tròn cực đại
                    elevation: 5,
                    shadowColor: primaryColor.withOpacity(0.4),
                  ),
                  child: _isLoading
                      ? const CircularProgressIndicator(color: Colors.white)
                      : FitText(
                    widget.isScheduling ? 'XÁC NHẬN ĐẶT LỊCH NGAY' : 'TÌM THỢ ĐẾN NGAY',
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold, letterSpacing: 0.8),
                  ),
                ),
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDiagnosisSummaryCard() {
    final diag = widget.diagnosisResult;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF7ED),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.orange.shade200),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.fact_check_outlined, color: Colors.orange.shade700, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Đã chẩn đoán sơ bộ', style: TextStyle(color: Colors.orange.shade900, fontWeight: FontWeight.bold, fontSize: 14)),
                const SizedBox(height: 6),
                if (diag != null)
                  Text(
                    'Khoảng giá dự kiến: ${formatVnd(diag.priceMin)} - ${formatVnd(diag.priceMax)}\n'
                    'Phí kiểm tra tận nơi: ${formatVnd(diag.inspectionFee)} (khấu trừ vào đơn nếu bạn duyệt sửa)',
                    style: TextStyle(color: Colors.orange.shade800, fontSize: 12.5, height: 1.5),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // Widget tiện ích cho nút chọn nguồn ảnh trong BottomSheet
  Widget _buildImageSourceButton(IconData icon, String label, Color color, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 100,
        decoration: BoxDecoration(
          color: color.withOpacity(0.08),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: color.withOpacity(0.2)),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: color, size: 32),
            const SizedBox(height: 10),
            Text(label, style: TextStyle(color: color, fontWeight: FontWeight.w600, fontSize: 14), textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}