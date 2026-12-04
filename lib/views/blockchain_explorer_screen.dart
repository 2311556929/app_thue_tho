// lib/views/blockchain_explorer_screen.dart
//
// FILE MỚI — mô phỏng blockchain cho ví tiền (dùng chung khách/thợ).
// Hiển thị trực quan chuỗi hash các giao dịch ví (mỗi "khối" chứa hash
// của khối liền trước — sửa 1 giao dịch cũ sẽ làm lệch toàn bộ hash
// phía sau), kèm nút "Niêm phong" (chốt mốc) và "Xác thực" (so sánh
// hiện tại với mốc đã chốt để phát hiện thay đổi trái phép).
//
// Đây là minh hoạ kỹ thuật hash-chaining của blockchain áp dụng lên sổ
// cái đã có, KHÔNG phải một blockchain phi tập trung thật.
import 'package:flutter/material.dart';
import 'package:appthuetho/widgets/fit_text.dart';
import '../services/wallet_service.dart';
import '../utils/formatters.dart';

class BlockchainExplorerScreen extends StatefulWidget {
  const BlockchainExplorerScreen({super.key});

  @override
  State<BlockchainExplorerScreen> createState() => _BlockchainExplorerScreenState();
}

class _BlockchainExplorerScreenState extends State<BlockchainExplorerScreen> {
  final WalletService _walletService = WalletService();
  BlockchainResult? _result;
  bool _isLoading = true;
  bool _isBusy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _isLoading = true);
    final result = await _walletService.getBlockchain();
    if (!mounted) return;
    setState(() {
      _result = result;
      _isLoading = false;
    });
  }

  Future<void> _handleSeal() async {
    setState(() => _isBusy = true);
    final result = await _walletService.sealBlockchain();
    if (!mounted) return;
    setState(() => _isBusy = false);
    if (result['success'] == true) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('✓ Đã niêm phong chuỗi hiện tại'), backgroundColor: Colors.green),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(result['message'] ?? 'Niêm phong thất bại')),
      );
    }
  }

  Future<void> _handleVerify() async {
    setState(() => _isBusy = true);
    final result = await _walletService.verifyBlockchain();
    if (!mounted) return;
    setState(() => _isBusy = false);

    if (result == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Không thể xác thực lúc này, vui lòng thử lại')),
      );
      return;
    }

    final hasSeal = result['hasSeal'] == true;
    final valid = result['valid'] as bool?;
    final message = result['message'] as String? ?? '';

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true, // nội dung dài vẫn cuộn được trên màn hình thấp
        title: Row(
          children: [
            Icon(
              !hasSeal
                  ? Icons.help_outline
                  : (valid == true ? Icons.verified_rounded : Icons.error_outline_rounded),
              color: !hasSeal ? Colors.grey : (valid == true ? Colors.green : Colors.red),
            ),
            const SizedBox(width: 8),
            Expanded(child: Text(!hasSeal ? 'Chưa niêm phong' : (valid == true ? 'Hợp lệ' : 'Phát hiện bất thường'))),
          ],
        ),
        content: Text(message, style: const TextStyle(fontSize: 13.5, height: 1.5)),
        actions: [
          ElevatedButton(onPressed: () => Navigator.pop(context), child: const Text('Đã hiểu')),
        ],
      ),
    );
  }

  String _shortHash(String hash) {
    if (hash.length <= 16) return hash;
    return '${hash.substring(0, 8)}...${hash.substring(hash.length - 8)}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey[50],
      appBar: AppBar(
        title: const Text('Blockchain Ví tiền'),
        backgroundColor: const Color(0xFF00AEEF),
        foregroundColor: Colors.white,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.black87,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.link_rounded, color: Colors.greenAccent, size: 20),
                              const SizedBox(width: 8),
                              const Expanded(
                                child: Text(
                                  'Chuỗi hash giao dịch',
                                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Mỗi giao dịch được băm nối với giao dịch liền trước (SHA-256). '
                            'Nếu 1 giao dịch cũ bị sửa, toàn bộ hash phía sau sẽ lệch — dùng để phát hiện gian lận.',
                            style: TextStyle(color: Colors.grey[400], fontSize: 11.5, height: 1.4),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'Tổng số khối: ${_result?.count ?? 0}',
                            style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600),
                          ),
                          if (_result != null && _result!.finalHash.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              'Hash cuối chuỗi: ${_shortHash(_result!.finalHash)}',
                              style: TextStyle(color: Colors.greenAccent[100], fontSize: 11, fontFamily: 'monospace'),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _isBusy ? null : _handleSeal,
                            icon: const Icon(Icons.lock_outline, size: 18),
                            label: const FitText('Niêm phong'),
                            style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 12)),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: _isBusy ? null : _handleVerify,
                            icon: const Icon(Icons.fact_check_outlined, size: 18),
                            label: const FitText('Xác thực'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF00AEEF),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 12),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    const Text('Danh sách khối (mới nhất trước)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                    const SizedBox(height: 10),
                    if (_result == null || _result!.chain.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 32),
                        child: Center(child: Text('Chưa có giao dịch nào', style: TextStyle(color: Colors.grey[500]))),
                      )
                    else
                      ..._result!.chain.reversed.map(_buildBlockTile),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildBlockTile(BlockchainBlock block) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey[200]!),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  block.description.isNotEmpty ? block.description : block.type,
                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Text(formatVnd(block.amount), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
            ],
          ),
          const SizedBox(height: 8),
          _hashRow('Hash trước', block.prevHash),
          const SizedBox(height: 2),
          _hashRow('Hash khối này', block.hash),
        ],
      ),
    );
  }

  Widget _hashRow(String label, String hash) {
    return Row(
      children: [
        SizedBox(
          width: 90,
          child: Text(label, style: TextStyle(fontSize: 10.5, color: Colors.grey[500])),
        ),
        Expanded(
          child: Text(
            _shortHash(hash),
            style: const TextStyle(fontSize: 10.5, fontFamily: 'monospace'),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}
