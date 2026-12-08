import 'dart:convert';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:intl/intl.dart';
import '../../core/models/panchayat_model.dart';
import '../../core/models/payment_monitoring_model.dart';
import '../../core/models/user_model.dart';
import '../../core/services/excel_service.dart';
import '../../core/services/firestore_service.dart';

class PaymentMonitoringScreen extends StatefulWidget {
  final PanchayatModel panchayat;
  final UserModel currentUser;
  final bool readOnly;

  const PaymentMonitoringScreen({
    super.key,
    required this.panchayat,
    required this.currentUser,
    this.readOnly = false,
  });

  @override
  State<PaymentMonitoringScreen> createState() =>
      _PaymentMonitoringScreenState();
}

class _PaymentMonitoringScreenState extends State<PaymentMonitoringScreen> {
  final FirestoreService _firestoreService = FirestoreService();
  final ExcelService _excelService = ExcelService();

  final _schemeCodeCtrl = TextEditingController();
  final _wagelistCtrl = TextEditingController();
  final _wagelistAmountCtrl = TextEditingController();
  final _ftoNumberCtrl = TextEditingController();
  final _ftoAmountCtrl = TextEditingController();
  final _dateCtrl = TextEditingController();
  final _sanctionNumberCtrl = TextEditingController();
  final _searchCtrl = TextEditingController();
  final _tableScrollCtrl = ScrollController();

  String _searchQuery = '';
  String? _editingId;
  bool _editingHadFtoCopy = false;
  bool _removeExistingFtoCopy = false;

  String _pickedFtoFileName = '';
  String _pickedFtoMimeType = '';
  String? _pickedFtoBase64;

  bool _saving = false;
  bool _exporting = false;
  String? _downloadingRecordId;

  bool get _canDelete =>
      widget.currentUser.isGpAdmin ||
      widget.currentUser.isPradhan ||
      widget.currentUser.isSuperAdmin;

  @override
  void initState() {
    super.initState();
    _dateCtrl.text = DateFormat('dd/MM/yyyy').format(DateTime.now());
  }

  @override
  void dispose() {
    _schemeCodeCtrl.dispose();
    _wagelistCtrl.dispose();
    _wagelistAmountCtrl.dispose();
    _ftoNumberCtrl.dispose();
    _ftoAmountCtrl.dispose();
    _dateCtrl.dispose();
    _sanctionNumberCtrl.dispose();
    _searchCtrl.dispose();
    _tableScrollCtrl.dispose();
    super.dispose();
  }

  void _resetForm() {
    _schemeCodeCtrl.clear();
    _wagelistCtrl.clear();
    _wagelistAmountCtrl.clear();
    _ftoNumberCtrl.clear();
    _ftoAmountCtrl.clear();
    _dateCtrl.text = DateFormat('dd/MM/yyyy').format(DateTime.now());
    _sanctionNumberCtrl.clear();
    setState(() {
      _editingId = null;
      _editingHadFtoCopy = false;
      _removeExistingFtoCopy = false;
      _pickedFtoFileName = '';
      _pickedFtoMimeType = '';
      _pickedFtoBase64 = null;
    });
  }

  void _startEdit(PaymentMonitoringModel record) {
    _schemeCodeCtrl.text = record.schemeCode;
    _wagelistCtrl.text = record.wagelistNumber;
    _wagelistAmountCtrl.text = record.wagelistAmount;
    _ftoNumberCtrl.text = record.ftoNumber;
    _ftoAmountCtrl.text = record.ftoAmount;
    _dateCtrl.text = record.ftoDate.isEmpty
        ? DateFormat('dd/MM/yyyy').format(DateTime.now())
        : record.ftoDate;
    _sanctionNumberCtrl.text = record.ftoSanctionNumber;

    setState(() {
      _editingId = record.id;
      _editingHadFtoCopy = record.hasFtoCopy;
      _removeExistingFtoCopy = false;
      _pickedFtoFileName = record.hasFtoCopy ? record.ftoFileName : '';
      _pickedFtoMimeType = record.hasFtoCopy ? record.ftoMimeType : '';
      _pickedFtoBase64 = null;
    });
  }

  Future<void> _pickDate() async {
    DateTime initial = DateTime.now();
    try {
      if (_dateCtrl.text.trim().isNotEmpty) {
        initial = DateFormat('dd/MM/yyyy').parseStrict(_dateCtrl.text.trim());
      }
    } catch (_) {}

    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2015),
      lastDate: DateTime(2035),
    );
    if (picked != null && mounted) {
      setState(() {
        _dateCtrl.text = DateFormat('dd/MM/yyyy').format(picked);
      });
    }
  }

  Future<void> _pickFtoCopy() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png'],
        withData: true,
      );
      if (result == null || result.files.isEmpty) return;

      final file = result.files.first;
      final Uint8List? rawBytes =
          file.bytes ?? await readFileBytesFromPath(file.path);
      if (rawBytes == null) {
        throw Exception('ফাইলটি পড়া যায়নি।');
      }

      final ext = (file.extension ?? '').toLowerCase();
      var finalBytes = rawBytes;
      var finalName = file.name;
      var mimeType = ext == 'pdf'
          ? 'application/pdf'
          : ext == 'png'
              ? 'image/png'
              : 'image/jpeg';

      if (ext != 'pdf' && rawBytes.lengthInBytes > 550 * 1024) {
        final decoded = img.decodeImage(rawBytes);
        if (decoded != null) {
          final resized = decoded.width > 1400
              ? img.copyResize(decoded, width: 1400)
              : decoded;
          finalBytes = Uint8List.fromList(img.encodeJpg(resized, quality: 78));
          mimeType = 'image/jpeg';
          if (!finalName.toLowerCase().endsWith('.jpg') &&
              !finalName.toLowerCase().endsWith('.jpeg')) {
            finalName = '$finalName.jpg';
          }
        }
      }

      const maxBytes = 700 * 1024;
      if (finalBytes.lengthInBytes > maxBytes) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            backgroundColor: Colors.red,
            content: Text(
                'FTO Copy ফাইল সর্বোচ্চ 700 KB হতে পারবে (কম্প্রেস করে আপলোড করুন)।'),
          ),
        );
        return;
      }

      if (!mounted) return;
      setState(() {
        _pickedFtoFileName = finalName;
        _pickedFtoMimeType = mimeType;
        _pickedFtoBase64 = base64Encode(finalBytes);
        _removeExistingFtoCopy = false;
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(backgroundColor: Colors.red, content: Text('Error: $e')),
      );
    }
  }

  Future<void> _saveRecord() async {
    final schemeCode = _schemeCodeCtrl.text.trim();
    final wagelistNo = _wagelistCtrl.text.trim();
    final wagelistAmt = _wagelistAmountCtrl.text.trim();
    final ftoNo = _ftoNumberCtrl.text.trim();
    final ftoAmt = _ftoAmountCtrl.text.trim();
    final ftoDate = _dateCtrl.text.trim();
    final sanctionNo = _sanctionNumberCtrl.text.trim();

    if (schemeCode.isEmpty ||
        wagelistNo.isEmpty ||
        ftoNo.isEmpty ||
        ftoDate.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: Colors.orange,
          content: Text(
              'দয়া করে Scheme Code, Wagelist Number, FTO Number এবং Date দিন।'),
        ),
      );
      return;
    }

    setState(() => _saving = true);
    try {
      final hasNewFile =
          _pickedFtoBase64 != null && _pickedFtoBase64!.isNotEmpty;
      final keepOldFile =
          _editingId != null && _editingHadFtoCopy && !_removeExistingFtoCopy;
      final hasFtoCopy = hasNewFile || keepOldFile;

      final record = PaymentMonitoringModel(
        id: _editingId ?? '',
        schemeCode: schemeCode,
        wagelistNumber: wagelistNo,
        wagelistAmount: wagelistAmt,
        ftoNumber: ftoNo,
        ftoAmount: ftoAmt,
        ftoDate: ftoDate,
        ftoSanctionNumber: sanctionNo,
        hasFtoCopy: hasFtoCopy,
        ftoFileName: hasFtoCopy ? _pickedFtoFileName : '',
        ftoMimeType: hasFtoCopy ? _pickedFtoMimeType : '',
        createdByUid: widget.currentUser.uid,
        createdByUserId: widget.currentUser.userId,
        createdByName: widget.currentUser.userName,
      );

      final isEdit = _editingId != null;
      await _firestoreService.savePaymentMonitoringRecord(
        gpId: widget.panchayat.id,
        record: record,
        actor: widget.currentUser,
        ftoBase64Data: _pickedFtoBase64,
        removeExistingFtoCopy: _removeExistingFtoCopy,
      );

      if (!mounted) return;
      _resetForm();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: Colors.green.shade700,
          content: Text(isEdit
              ? 'Payment রেকর্ড সফলভাবে আপডেট হয়েছে!'
              : 'Payment রেকর্ড লিস্টে যোগ হয়েছে!'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(backgroundColor: Colors.red, content: Text('Save ব্যর্থ: $e')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _downloadExcel(List<PaymentMonitoringModel> records) async {
    if (records.isEmpty || _exporting) return;
    setState(() => _exporting = true);
    try {
      final res = await _excelService.generatePaymentMonitoringExcel(
        filePrefix: widget.panchayat.code,
        records: records,
        panchayatName: widget.panchayat.name,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: Colors.green.shade700,
          content: Text(res.isWebDownload
              ? '${records.length} টি Payment রেকর্ডের Excel ডাউনলোড হয়েছে!'
              : 'Excel সেভ হয়েছে: ${res.path}'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(backgroundColor: Colors.red, content: Text('Excel Error: $e')),
      );
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _downloadFtoCopy(PaymentMonitoringModel record) async {
    if (_downloadingRecordId != null) return;
    setState(() => _downloadingRecordId = record.id);
    try {
      final file = await _firestoreService.fetchPaymentFtoCopy(
        widget.panchayat.id,
        record.id,
      );
      if (file == null) {
        throw Exception('FTO Copy ফাইল পাওয়া যায়নি।');
      }

      final bytes = base64Decode(file.base64Data);
      final cleanName = file.fileName.isNotEmpty
          ? file.fileName
          : '${record.ftoNumber.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_')}_FTO';

      final res = await saveFileBytes(
        bytes: bytes,
        fileName: cleanName,
        mimeType: file.mimeType,
      );

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: Colors.green.shade700,
          content: Text(res.isWebDownload
              ? 'FTO Copy ডাউনলোড হয়েছে: $cleanName'
              : 'FTO Copy সেভ হয়েছে: ${res.path}'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            backgroundColor: Colors.red,
            content: Text('FTO Download Error: $e')),
      );
    } finally {
      if (mounted) setState(() => _downloadingRecordId = null);
    }
  }

  Future<void> _confirmDelete(PaymentMonitoringModel record) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('রেকর্ড ডিলিট করবেন?'),
        content: Text(
          'Scheme: ${record.schemeCode}\nWagelist: ${record.wagelistNumber}\nFTO: ${record.ftoNumber}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('বাতিল'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red.shade700,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('ডিলিট করুন'),
          ),
        ],
      ),
    );
    if (ok != true) return;

    try {
      await _firestoreService.deletePaymentMonitoringRecord(
        widget.panchayat.id,
        record.id,
        widget.currentUser,
      );
      if (_editingId == record.id) {
        _resetForm();
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Payment রেকর্ড ডিলিট হয়েছে।')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(backgroundColor: Colors.red, content: Text('Delete Error: $e')),
      );
    }
  }

  String _fmtCurrency(double amount) {
    final fmt = NumberFormat('#,##,##0.##');
    return '₹${fmt.format(amount)}';
  }

  Widget _buildMatchBadge(PaymentMonitoringModel item) {
    if (!item.hasBothAmounts) {
      return const Text('-');
    }
    if (item.isAmountMatched) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: Colors.green.shade100,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          'Matched ✓',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.bold,
            color: Colors.green.shade900,
          ),
        ),
      );
    }
    final diff = item.amountDifference!;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: Colors.red.shade100,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        'Mismatch (${diff >= 0 ? '+' : ''}${diff.toStringAsFixed(0)})',
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.bold,
          color: Colors.red.shade900,
        ),
      ),
    );
  }

  Widget _buildEntryFormCard(BuildContext context) {
    const tealPrimary = Color(0xFF0F766E);
    final hasFileSelected = _pickedFtoBase64 != null ||
        (_editingId != null && _editingHadFtoCopy && !_removeExistingFtoCopy);

    final wAmt = PaymentMonitoringModel.parseAmount(_wagelistAmountCtrl.text);
    final fAmt = PaymentMonitoringModel.parseAmount(_ftoAmountCtrl.text);
    final bool showLiveCompare = wAmt != null && fAmt != null;
    final double liveDiff = showLiveCompare ? (wAmt - fAmt) : 0;
    final bool liveMatched = showLiveCompare && liveDiff.abs() < 0.01;

    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color:
              _editingId != null ? Colors.orange.shade400 : Colors.teal.shade200,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  _editingId != null
                      ? Icons.edit_note
                      : Icons.payments_outlined,
                  color:
                      _editingId != null ? Colors.orange.shade800 : tealPrimary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _editingId != null
                        ? 'Payment রেকর্ড এডিট করুন'
                        : 'নতুন VB-G RAM-G Payment / FTO এন্ট্রি',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                if (_editingId != null)
                  TextButton(
                    onPressed: _saving ? null : _resetForm,
                    child: const Text('Cancel Edit'),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            LayoutBuilder(
              builder: (context, constraints) {
                final twoCols = constraints.maxWidth >= 680;
                final fieldWidth = twoCols
                    ? (constraints.maxWidth - 12) / 2
                    : constraints.maxWidth;

                return Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    SizedBox(
                      width: fieldWidth,
                      child: TextField(
                        controller: _schemeCodeCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Scheme Code *',
                          hintText: 'যেমন: WB-09-012-006/2026-01',
                          prefixIcon: Icon(Icons.qr_code),
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                    SizedBox(
                      width: fieldWidth,
                      child: TextField(
                        controller: _dateCtrl,
                        readOnly: true,
                        onTap: _pickDate,
                        decoration: InputDecoration(
                          labelText: 'Date *',
                          prefixIcon: const Icon(Icons.calendar_today),
                          border: const OutlineInputBorder(),
                          isDense: true,
                          suffixIcon: IconButton(
                            icon: const Icon(Icons.edit_calendar),
                            onPressed: _pickDate,
                          ),
                        ),
                      ),
                    ),
                    SizedBox(
                      width: fieldWidth,
                      child: TextField(
                        controller: _wagelistCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Wagelist Number *',
                          hintText: 'যেমন: WL-123456',
                          prefixIcon: Icon(Icons.receipt_long),
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                    SizedBox(
                      width: fieldWidth,
                      child: TextField(
                        controller: _wagelistAmountCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        inputFormatters: [
                          FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                        ],
                        onChanged: (_) => setState(() {}),
                        decoration: const InputDecoration(
                          labelText: 'Wagelist Amount (₹)',
                          hintText: 'যেমন: 45000',
                          prefixIcon: Icon(Icons.currency_rupee),
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                    SizedBox(
                      width: fieldWidth,
                      child: TextField(
                        controller: _ftoNumberCtrl,
                        decoration: const InputDecoration(
                          labelText: 'FTO Number *',
                          hintText: 'যেমন: WB09012_FTO_001',
                          prefixIcon: Icon(Icons.confirmation_number_outlined),
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                    SizedBox(
                      width: fieldWidth,
                      child: TextField(
                        controller: _ftoAmountCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        inputFormatters: [
                          FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                        ],
                        onChanged: (_) => setState(() {}),
                        decoration: const InputDecoration(
                          labelText: 'FTO Amount (₹)',
                          hintText: 'যেমন: 45000',
                          prefixIcon: Icon(Icons.currency_rupee),
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                    SizedBox(
                      width: fieldWidth,
                      child: TextField(
                        controller: _sanctionNumberCtrl,
                        decoration: const InputDecoration(
                          labelText: 'FTO Sanction Number',
                          hintText: 'যেমন: SANC-2026-045',
                          prefixIcon: Icon(Icons.verified_outlined),
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                    SizedBox(
                      width: fieldWidth,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: Colors.grey.shade50,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.grey.shade400),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                icon: const Icon(Icons.upload_file, size: 18),
                                label: Text(
                                  hasFileSelected
                                      ? 'Change FTO Copy'
                                      : 'Upload FTO Copy (Optional)',
                                  overflow: TextOverflow.ellipsis,
                                ),
                                onPressed: _saving ? null : _pickFtoCopy,
                              ),
                            ),
                            if (hasFileSelected) ...[
                              const SizedBox(width: 8),
                              Flexible(
                                child: Chip(
                                  visualDensity: VisualDensity.compact,
                                  label: Text(
                                    _pickedFtoFileName.isEmpty
                                        ? 'FTO Copy'
                                        : _pickedFtoFileName,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 11.5),
                                  ),
                                  onDeleted: _saving
                                      ? null
                                      : () {
                                          setState(() {
                                            _pickedFtoBase64 = null;
                                            _pickedFtoFileName = '';
                                            _pickedFtoMimeType = '';
                                            if (_editingId != null &&
                                                _editingHadFtoCopy) {
                                              _removeExistingFtoCopy = true;
                                            }
                                          });
                                        },
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
            if (showLiveCompare) ...[
              const SizedBox(height: 12),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color:
                      liveMatched ? Colors.green.shade50 : Colors.red.shade50,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: liveMatched
                        ? Colors.green.shade300
                        : Colors.red.shade300,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      liveMatched
                          ? Icons.check_circle
                          : Icons.warning_amber_rounded,
                      size: 18,
                      color: liveMatched
                          ? Colors.green.shade800
                          : Colors.red.shade800,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        liveMatched
                            ? 'Wagelist Amount (${_fmtCurrency(wAmt)}) এবং FTO Amount (${_fmtCurrency(fAmt)}) সম্পূর্ণ মিলেছে ✓'
                            : 'সতর্কতা: Wagelist (${_fmtCurrency(wAmt)}) ও FTO (${_fmtCurrency(fAmt)}) মিলছে না! পার্থক্য: ${_fmtCurrency(liveDiff.abs())}',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: liveMatched
                              ? Colors.green.shade900
                              : Colors.red.shade900,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              height: 46,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor:
                      _editingId != null ? Colors.orange.shade800 : tealPrimary,
                  foregroundColor: Colors.white,
                ),
                icon: _saving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white),
                      )
                    : Icon(_editingId != null ? Icons.save : Icons.add_circle),
                label: Text(
                  _saving
                      ? 'SAVING...'
                      : _editingId != null
                          ? 'UPDATE PAYMENT RECORD'
                          : 'SUBMIT & ADD TO LIST',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                onPressed: _saving ? null : _saveRecord,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const tealPrimary = Color(0xFF0F766E);

    return Scaffold(
      backgroundColor: const Color(0xFFF4F7F8),
      appBar: AppBar(
        backgroundColor: tealPrimary,
        foregroundColor: Colors.white,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'VB-G RAM-G Payment Monitoring System',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            Text(
              '${widget.panchayat.name} (${widget.panchayat.code})',
              style: const TextStyle(fontSize: 12),
            ),
          ],
        ),
      ),
      body: StreamBuilder<List<PaymentMonitoringModel>>(
        stream: _firestoreService.watchPaymentMonitoring(widget.panchayat.id),
        builder: (context, snap) {
          final allRecords = snap.data ?? const <PaymentMonitoringModel>[];
          final lowerQ = _searchQuery.toLowerCase();
          final filtered = lowerQ.isEmpty
              ? allRecords
              : allRecords.where((r) => r.matchesQuery(lowerQ)).toList();

          double totalWagelist = 0;
          double totalFto = 0;
          int matchedCount = 0;
          int mismatchCount = 0;
          for (final r in filtered) {
            totalWagelist += r.wagelistAmountValue ?? 0;
            totalFto += r.ftoAmountValue ?? 0;
            if (r.hasBothAmounts) {
              if (r.isAmountMatched) {
                matchedCount++;
              } else {
                mismatchCount++;
              }
            }
          }

          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1280),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (!widget.readOnly) ...[
                      _buildEntryFormCard(context),
                      const SizedBox(height: 16),
                    ],

                    // Row-wise List Card
                    Card(
                      elevation: 1.5,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Wrap(
                              spacing: 10,
                              runSpacing: 10,
                              alignment: WrapAlignment.spaceBetween,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  'Payment & FTO List (${filtered.length} টি)',
                                  style: const TextStyle(
                                    fontSize: 16.5,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                ElevatedButton.icon(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.green.shade700,
                                    foregroundColor: Colors.white,
                                  ),
                                  icon: const Icon(Icons.table_view, size: 18),
                                  label: Text(_exporting
                                      ? 'Generating...'
                                      : 'Download Excel (.xlsx)'),
                                  onPressed: (filtered.isEmpty || _exporting)
                                      ? null
                                      : () => _downloadExcel(filtered),
                                ),
                              ],
                            ),
                            if (filtered.isNotEmpty) ...[
                              const SizedBox(height: 10),
                              Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                children: [
                                  Chip(
                                    visualDensity: VisualDensity.compact,
                                    backgroundColor: Colors.blue.shade50,
                                    label: Text(
                                      'Total Wagelist: ${_fmtCurrency(totalWagelist)}',
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 12,
                                        color: Colors.blue.shade900,
                                      ),
                                    ),
                                  ),
                                  Chip(
                                    visualDensity: VisualDensity.compact,
                                    backgroundColor: Colors.teal.shade50,
                                    label: Text(
                                      'Total FTO: ${_fmtCurrency(totalFto)}',
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 12,
                                        color: Colors.teal.shade900,
                                      ),
                                    ),
                                  ),
                                  if (matchedCount > 0)
                                    Chip(
                                      visualDensity: VisualDensity.compact,
                                      backgroundColor: Colors.green.shade100,
                                      label: Text(
                                        'Matched: $matchedCount',
                                        style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 12,
                                          color: Colors.green.shade900,
                                        ),
                                      ),
                                    ),
                                  if (mismatchCount > 0)
                                    Chip(
                                      visualDensity: VisualDensity.compact,
                                      backgroundColor: Colors.red.shade100,
                                      label: Text(
                                        'Mismatch: $mismatchCount',
                                        style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 12,
                                          color: Colors.red.shade900,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ],
                            const SizedBox(height: 12),
                            TextField(
                              controller: _searchCtrl,
                              decoration: InputDecoration(
                                prefixIcon: const Icon(Icons.search),
                                hintText:
                                    'Scheme Code, Wagelist, FTO, Amount, Sanction বা Date খুঁজুন...',
                                filled: true,
                                fillColor: const Color(0xFFF9FAFB),
                                isDense: true,
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                suffixIcon: _searchQuery.isNotEmpty
                                    ? IconButton(
                                        icon: const Icon(Icons.clear),
                                        onPressed: () {
                                          _searchCtrl.clear();
                                          setState(() => _searchQuery = '');
                                        },
                                      )
                                    : null,
                              ),
                              onChanged: (v) =>
                                  setState(() => _searchQuery = v.trim()),
                            ),
                            const SizedBox(height: 12),
                            if (snap.hasError)
                              Padding(
                                padding: const EdgeInsets.all(16),
                                child: Text(
                                  'Error: ${snap.error}',
                                  style: const TextStyle(color: Colors.red),
                                ),
                              )
                            else if (!snap.hasData)
                              const Padding(
                                padding: EdgeInsets.all(24),
                                child:
                                    Center(child: CircularProgressIndicator()),
                              )
                            else if (filtered.isEmpty)
                              Padding(
                                padding: const EdgeInsets.all(24),
                                child: Center(
                                  child: Text(
                                    _searchQuery.isEmpty
                                        ? 'এখনো কোনো Payment / FTO এন্ট্রি যোগ করা হয়নি।'
                                        : '"$_searchQuery"-এর সাথে কোনো রেকর্ড মেলেনি।',
                                    style:
                                        TextStyle(color: Colors.grey.shade700),
                                  ),
                                ),
                              )
                            else
                              LayoutBuilder(
                                builder: (context, constraints) {
                                  if (constraints.maxWidth < 760) {
                                    return ListView.separated(
                                      shrinkWrap: true,
                                      physics:
                                          const NeverScrollableScrollPhysics(),
                                      itemCount: filtered.length,
                                      separatorBuilder: (_, __) =>
                                          const SizedBox(height: 10),
                                      itemBuilder: (context, index) {
                                        final item = filtered[index];
                                        final isDownloading =
                                            _downloadingRecordId == item.id;
                                        return Container(
                                          padding: const EdgeInsets.all(12),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFFAFAFA),
                                            borderRadius:
                                                BorderRadius.circular(12),
                                            border: Border.all(
                                                color: Colors.grey.shade300),
                                          ),
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Row(
                                                children: [
                                                  CircleAvatar(
                                                    radius: 13,
                                                    backgroundColor:
                                                        Colors.teal.shade50,
                                                    child: Text(
                                                      '${index + 1}',
                                                      style: const TextStyle(
                                                        fontSize: 11,
                                                        fontWeight:
                                                            FontWeight.bold,
                                                        color: tealPrimary,
                                                      ),
                                                    ),
                                                  ),
                                                  const SizedBox(width: 8),
                                                  Expanded(
                                                    child: SelectableText(
                                                      item.schemeCode,
                                                      style: const TextStyle(
                                                        fontWeight:
                                                            FontWeight.bold,
                                                        fontSize: 14,
                                                      ),
                                                    ),
                                                  ),
                                                  _buildMatchBadge(item),
                                                ],
                                              ),
                                              const SizedBox(height: 6),
                                              Text(
                                                'Wagelist: ${item.wagelistNumber}'
                                                '${item.wagelistAmount.isNotEmpty ? ' (₹${item.wagelistAmount})' : ''}',
                                                style: const TextStyle(
                                                    fontSize: 12.5),
                                              ),
                                              Text(
                                                'FTO: ${item.ftoNumber}'
                                                '${item.ftoAmount.isNotEmpty ? ' (₹${item.ftoAmount})' : ''}',
                                                style: const TextStyle(
                                                    fontSize: 12.5),
                                              ),
                                              Text(
                                                'Date: ${item.ftoDate}'
                                                '${item.ftoSanctionNumber.isNotEmpty ? ' • Sanction: ${item.ftoSanctionNumber}' : ''}',
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  color: Colors.grey.shade700,
                                                ),
                                              ),
                                              if (item.hasFtoCopy ||
                                                  !widget.readOnly ||
                                                  _canDelete) ...[
                                                const SizedBox(height: 8),
                                                Wrap(
                                                  spacing: 8,
                                                  runSpacing: 6,
                                                  children: [
                                                    if (item.hasFtoCopy)
                                                      OutlinedButton.icon(
                                                        icon: isDownloading
                                                            ? const SizedBox(
                                                                width: 14,
                                                                height: 14,
                                                                child:
                                                                    CircularProgressIndicator(
                                                                        strokeWidth:
                                                                            2),
                                                              )
                                                            : const Icon(
                                                                Icons.download,
                                                                size: 16),
                                                        label: Text(
                                                          item.ftoFileName
                                                                  .isEmpty
                                                              ? 'FTO Copy'
                                                              : item.ftoFileName,
                                                          style:
                                                              const TextStyle(
                                                                  fontSize: 12),
                                                        ),
                                                        onPressed: isDownloading
                                                            ? null
                                                            : () =>
                                                                _downloadFtoCopy(
                                                                    item),
                                                      ),
                                                    if (!widget.readOnly)
                                                      OutlinedButton.icon(
                                                        icon: const Icon(
                                                            Icons.edit,
                                                            size: 16),
                                                        label:
                                                            const Text('Edit'),
                                                        onPressed: () =>
                                                            _startEdit(item),
                                                      ),
                                                    if (_canDelete)
                                                      OutlinedButton.icon(
                                                        style: OutlinedButton
                                                            .styleFrom(
                                                          foregroundColor:
                                                              Colors.red
                                                                  .shade700,
                                                          side: BorderSide(
                                                              color: Colors.red
                                                                  .shade300),
                                                        ),
                                                        icon: const Icon(
                                                            Icons
                                                                .delete_outline,
                                                            size: 16),
                                                        label: const Text(
                                                            'Delete'),
                                                        onPressed: () =>
                                                            _confirmDelete(
                                                                item),
                                                      ),
                                                  ],
                                                ),
                                              ],
                                            ],
                                          ),
                                        );
                                      },
                                    );
                                  }

                                  return Scrollbar(
                                    controller: _tableScrollCtrl,
                                    thumbVisibility: true,
                                    child: SingleChildScrollView(
                                      controller: _tableScrollCtrl,
                                      scrollDirection: Axis.horizontal,
                                      padding:
                                          const EdgeInsets.only(bottom: 10),
                                      child: ConstrainedBox(
                                        constraints: BoxConstraints(
                                            minWidth: constraints.maxWidth),
                                        child: DataTable(
                                          columnSpacing: 16,
                                          horizontalMargin: 12,
                                          headingRowColor:
                                              WidgetStateProperty.all(
                                            Colors.teal.shade50,
                                          ),
                                          border: TableBorder.all(
                                            color: Colors.grey.shade300,
                                            borderRadius:
                                                BorderRadius.circular(8),
                                          ),
                                          columns: [
                                            const DataColumn(label: Text('SL')),
                                            const DataColumn(
                                                label: Text('Scheme Code')),
                                            const DataColumn(
                                                label: Text('Wagelist No.')),
                                            const DataColumn(
                                                label: Text('Wagelist Amt')),
                                            const DataColumn(
                                                label: Text('FTO Number')),
                                            const DataColumn(
                                                label: Text('FTO Amt')),
                                            const DataColumn(
                                                label: Text('Match')),
                                            const DataColumn(
                                                label: Text('Date')),
                                            const DataColumn(
                                                label: Text('Sanction No.')),
                                            const DataColumn(
                                                label: Text('FTO Copy')),
                                            if (!widget.readOnly || _canDelete)
                                              const DataColumn(
                                                  label: Text('Actions')),
                                          ],
                                          rows: List.generate(filtered.length,
                                              (index) {
                                            final item = filtered[index];
                                            final isDownloading =
                                                _downloadingRecordId == item.id;
                                            return DataRow(
                                              cells: [
                                                DataCell(Text('${index + 1}')),
                                                DataCell(SelectableText(
                                                  item.schemeCode,
                                                  style: const TextStyle(
                                                      fontWeight:
                                                          FontWeight.w600),
                                                )),
                                                DataCell(SelectableText(
                                                    item.wagelistNumber)),
                                                DataCell(Text(
                                                  item.wagelistAmount.isEmpty
                                                      ? '-'
                                                      : '₹${item.wagelistAmount}',
                                                  style: const TextStyle(
                                                      fontWeight:
                                                          FontWeight.w600),
                                                )),
                                                DataCell(SelectableText(
                                                    item.ftoNumber)),
                                                DataCell(Text(
                                                  item.ftoAmount.isEmpty
                                                      ? '-'
                                                      : '₹${item.ftoAmount}',
                                                  style: const TextStyle(
                                                      fontWeight:
                                                          FontWeight.w600),
                                                )),
                                                DataCell(
                                                    _buildMatchBadge(item)),
                                                DataCell(Text(item.ftoDate)),
                                                DataCell(SelectableText(
                                                  item.ftoSanctionNumber.isEmpty
                                                      ? '-'
                                                      : item.ftoSanctionNumber,
                                                )),
                                                DataCell(
                                                  item.hasFtoCopy
                                                      ? OutlinedButton.icon(
                                                          icon: isDownloading
                                                              ? const SizedBox(
                                                                  width: 14,
                                                                  height: 14,
                                                                  child:
                                                                      CircularProgressIndicator(
                                                                          strokeWidth:
                                                                              2),
                                                                )
                                                              : const Icon(
                                                                  Icons
                                                                      .download,
                                                                  size: 16),
                                                          label: Text(
                                                            item.ftoFileName
                                                                    .isEmpty
                                                                ? 'Download'
                                                                : item
                                                                    .ftoFileName,
                                                            overflow:
                                                                TextOverflow
                                                                    .ellipsis,
                                                            style:
                                                                const TextStyle(
                                                                    fontSize:
                                                                        12),
                                                          ),
                                                          onPressed:
                                                              isDownloading
                                                                  ? null
                                                                  : () =>
                                                                      _downloadFtoCopy(
                                                                          item),
                                                        )
                                                      : const Text('-'),
                                                ),
                                                if (!widget.readOnly ||
                                                    _canDelete)
                                                  DataCell(
                                                    Row(
                                                      mainAxisSize:
                                                          MainAxisSize.min,
                                                      children: [
                                                        if (!widget.readOnly)
                                                          IconButton(
                                                            tooltip: 'Edit',
                                                            icon: const Icon(
                                                                Icons.edit,
                                                                size: 18,
                                                                color: Colors
                                                                    .blue),
                                                            onPressed: () =>
                                                                _startEdit(
                                                                    item),
                                                          ),
                                                        if (_canDelete)
                                                          TextButton.icon(
                                                            style: TextButton
                                                                .styleFrom(
                                                              foregroundColor:
                                                                  Colors.red
                                                                      .shade700,
                                                            ),
                                                            icon: const Icon(
                                                                Icons
                                                                    .delete_outline,
                                                                size: 18),
                                                            label: const Text(
                                                                'Delete'),
                                                            onPressed: () =>
                                                                _confirmDelete(
                                                                    item),
                                                          ),
                                                      ],
                                                    ),
                                                  ),
                                              ],
                                            );
                                          }),
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
