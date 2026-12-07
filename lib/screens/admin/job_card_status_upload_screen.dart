import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../core/models/job_card_status_model.dart';
import '../../core/models/panchayat_model.dart';
import '../../core/models/user_model.dart';
import '../../core/services/excel_service.dart';
import '../../core/services/firestore_service.dart';

class JobCardStatusUploadScreen extends StatefulWidget {
  final PanchayatModel panchayat;
  final UserModel adminUser;

  const JobCardStatusUploadScreen({
    super.key,
    required this.panchayat,
    required this.adminUser,
  });

  @override
  State<JobCardStatusUploadScreen> createState() =>
      _JobCardStatusUploadScreenState();
}

class _JobCardStatusUploadScreenState extends State<JobCardStatusUploadScreen> {
  final ExcelService _excelService = ExcelService();
  final FirestoreService _firestoreService = FirestoreService();

  JobCardStatusMeta? _currentMeta;
  bool _loadingMeta = true;
  bool _isParsing = false;
  bool _isUploading = false;
  double _uploadProgress = 0.0;
  String _statusMessage = '';
  StatusExcelParseResult? _parsedResult;

  @override
  void initState() {
    super.initState();
    _loadCurrentMeta();
  }

  Future<void> _loadCurrentMeta() async {
    setState(() => _loadingMeta = true);
    try {
      final meta = await _firestoreService
          .fetchJobCardStatusMeta(widget.panchayat.id);
      if (!mounted) return;
      setState(() {
        _currentMeta = meta;
        _loadingMeta = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingMeta = false;
        _statusMessage = _formatFriendlyError(e);
      });
    }
  }

  String _formatFriendlyError(Object e) {
    final msg = e.toString();
    if (msg.contains('permission-denied') ||
        msg.contains('Missing or insufficient permissions')) {
      return 'Permission Denied: Firebase Console-এ `firestore.rules` আপডেট করে Publish করুন (job_card_status_chunks)।';
    }
    return 'Error: $msg';
  }

  Future<void> _pickAndParseExcel() async {
    setState(() {
      _isParsing = true;
      _parsedResult = null;
      _statusMessage = 'Excel ফাইল নির্বাচন করুন...';
    });

    try {
      final parsed = await _excelService.pickAndParseJobCardStatusExcel(
        onProgress: (msg) {
          if (mounted) {
            setState(() => _statusMessage = msg);
          }
        },
      );

      if (!mounted) return;
      if (parsed == null) {
        setState(() {
          _isParsing = false;
          _statusMessage = '';
        });
        return;
      }

      setState(() {
        _isParsing = false;
        _parsedResult = parsed;
        _statusMessage = parsed.entries.isEmpty
            ? 'কোনো বৈধ ৯-কলাম Job Card Status ডেটা পাওয়া যায়নি। কলামের নাম ও ফরম্যাট পরীক্ষা করুন।'
            : 'মোট ${parsed.entries.length} টি আবেদনকারী (${parsed.totalHouseholds} টি Job Card) পাওয়া গেছে! নিচের UPLOAD বাটনে ক্লিক করে সেভ করুন।';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isParsing = false;
        _statusMessage = _formatFriendlyError(e);
      });
    }
  }

  Future<void> _uploadToDatabase() async {
    final parsed = _parsedResult;
    if (parsed == null || parsed.entries.isEmpty) return;

    setState(() {
      _isUploading = true;
      _uploadProgress = 0.0;
      _statusMessage = 'আপলোড শুরু হচ্ছে...';
    });

    try {
      final newMeta = await _firestoreService.uploadJobCardStatusRegister(
        gpId: widget.panchayat.id,
        parsed: parsed,
        actor: widget.adminUser,
        onProgress: (prog, label) {
          if (mounted) {
            setState(() {
              _uploadProgress = prog;
              _statusMessage = label;
            });
          }
        },
      );

      if (!mounted) return;
      setState(() {
        _isUploading = false;
        _parsedResult = null;
        _currentMeta = newMeta;
        _statusMessage =
            'সফলভাবে আপলোড হয়েছে (${widget.panchayat.name})!\n'
            'মোট রেকর্ড: ${newMeta.totalRecords} টি • পরিবার/Job Card: ${newMeta.totalHouseholds} টি'
            '${newMeta.villages.isNotEmpty ? ' • গ্রাম/সংসদ: ${newMeta.villages.length} টি' : ''}';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isUploading = false;
        _statusMessage = _formatFriendlyError(e);
      });
    }
  }

  Future<void> _clearExistingData() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Job Card Status ডেটা মুছবেন?'),
        content: Text(
          '${widget.panchayat.name}-এর বর্তমান ${_currentMeta?.totalRecords ?? 0} টি Status Register রেকর্ড মুছে যাবে। (Master Job Card তালিকা অক্ষত থাকবে।)',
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
            child: const Text('মুছে ফেলুন'),
          ),
        ],
      ),
    );
    if (ok != true) return;

    setState(() {
      _isUploading = true;
      _uploadProgress = 0.3;
      _statusMessage = 'পুরনো Status Register মুছে ফেলা হচ্ছে...';
    });

    try {
      await _firestoreService.clearJobCardStatusRegister(
        widget.panchayat.id,
        actor: widget.adminUser,
      );
      if (!mounted) return;
      setState(() {
        _isUploading = false;
        _currentMeta = null;
        _statusMessage = 'পুরনো Job Card Status ডেটা সফলভাবে মুছে ফেলা হয়েছে।';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isUploading = false;
        _statusMessage = _formatFriendlyError(e);
      });
    }
  }

  Color _statusChipColor(String status) {
    final lower = status.toLowerCase();
    if (lower.contains('done') || lower == 'active') {
      return Colors.green.shade100;
    }
    if (lower.contains('pending')) return Colors.amber.shade100;
    if (lower.contains('deleted')) return Colors.red.shade100;
    return Colors.blueGrey.shade100;
  }

  Color _statusTextColor(String status) {
    final lower = status.toLowerCase();
    if (lower.contains('done') || lower == 'active') {
      return Colors.green.shade900;
    }
    if (lower.contains('pending')) return Colors.orange.shade900;
    if (lower.contains('deleted')) return Colors.red.shade900;
    return Colors.blueGrey.shade900;
  }

  @override
  Widget build(BuildContext context) {
    const skyBlue = Color(0xFF0284C7);
    final meta = _currentMeta;
    final parsed = _parsedResult;
    final busy = _isParsing || _isUploading;

    return Scaffold(
      backgroundColor: const Color(0xFFF6F8FB),
      appBar: AppBar(
        title: Text('Job Card Status Excel (${widget.panchayat.code})'),
        backgroundColor: skyBlue,
        foregroundColor: Colors.white,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 920),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Current uploaded summary card
                if (_loadingMeta)
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(16),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                          SizedBox(width: 12),
                          Text('বর্তমান স্ট্যাটাস ডেটা পরীক্ষা হচ্ছে...'),
                        ],
                      ),
                    ),
                  )
                else if (meta != null && meta.totalRecords > 0)
                  Card(
                    elevation: 1,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: BorderSide(color: Colors.blue.shade200),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.cloud_done,
                                  color: Colors.green.shade700),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'বর্তমান আপলোডকৃত Status Register (v${meta.version})',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 15,
                                  ),
                                ),
                              ),
                              TextButton.icon(
                                onPressed: busy ? null : _clearExistingData,
                                icon: Icon(Icons.delete_outline,
                                    color: Colors.red.shade700, size: 18),
                                label: Text(
                                  'Delete',
                                  style: TextStyle(color: Colors.red.shade700),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'ফাইল: ${meta.fileName} • মোট ${meta.totalRecords} জন (${meta.totalHouseholds} টি Job Card)'
                            '${meta.villages.isNotEmpty ? ' • ${meta.villages.length} টি গ্রাম' : ''}',
                            style: TextStyle(
                                color: Colors.grey.shade800, fontSize: 13),
                          ),
                          if (meta.uploadedAt != null)
                            Text(
                              'আপলোড: ${DateFormat('dd MMM yyyy, hh:mm a').format(meta.uploadedAt!)} (${meta.uploadedBy})',
                              style: TextStyle(
                                  color: Colors.grey.shade600, fontSize: 12),
                            ),
                          if (meta.statusCounts.isNotEmpty) ...[
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: meta.statusCounts.entries
                                  .map(
                                    (e) => Chip(
                                      visualDensity: VisualDensity.compact,
                                      backgroundColor: _statusChipColor(e.key),
                                      label: Text(
                                        '${e.key}: ${e.value}',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: _statusTextColor(e.key),
                                        ),
                                      ),
                                    ),
                                  )
                                  .toList(),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),

                const SizedBox(height: 12),

                // Format Instructions Card
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.blue.shade50,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Colors.blue.shade200),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${widget.panchayat.name} — ৯-কলাম Status Excel নির্দেশিকা:',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14.5,
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        '• কলামগুলো: S.No. | Head of HouseHold | Caste | Name of Applicant | Father/Husband Name | Gender | Job card number | Job-card issue date | Status',
                        style: TextStyle(fontSize: 13),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        '• "Villages : ..." সেকশন, পরিবারের বাকি সদস্যদের ফাঁকা Head/Caste, এবং Excel তারিখ অটোমেটিক প্রসেস হবে।',
                        style: TextStyle(fontSize: 13),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        '• দ্বিতীয় শিট (Aadhaar Seeded / ABPS Enabled) থাকলে সেটিও অটোমেটিক যুক্ত হবে।',
                        style: TextStyle(fontSize: 13),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        '• নতুন ফাইল আপলোড করলে পুরনো Status ডেটা অটোমেটিক Replace হবে (Apply for Work-এর Master List আলাদা থাকবে)।',
                        style: TextStyle(fontSize: 13),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 16),

                ElevatedButton.icon(
                  icon: const Icon(Icons.folder_open),
                  label: Text(
                    _isParsing
                        ? 'ফাইল পড়া হচ্ছে...'
                        : 'SELECT 9-COL STATUS EXCEL (.xlsx)',
                  ),
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 15),
                    backgroundColor: skyBlue,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: busy ? null : _pickAndParseExcel,
                ),

                if (_isParsing || _isUploading) ...[
                  const SizedBox(height: 14),
                  LinearProgressIndicator(
                    value: _isUploading ? _uploadProgress : null,
                    minHeight: 10,
                  ),
                  if (_isUploading) ...[
                    const SizedBox(height: 6),
                    Text(
                      '${(_uploadProgress * 100).toStringAsFixed(0)}% সম্পন্ন হয়েছে...',
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ],
                ],

                if (_statusMessage.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Card(
                    color: _statusMessage.startsWith('Error') ||
                            _statusMessage.startsWith('Permission')
                        ? Colors.red.shade50
                        : Colors.amber.shade50,
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Text(
                        _statusMessage,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                ],

                if (parsed != null && parsed.entries.isNotEmpty && !_isUploading) ...[
                  const SizedBox(height: 14),
                  Card(
                    elevation: 1,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: BorderSide(color: Colors.green.shade300),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'প্রিভিউ: ${parsed.fileName}',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'মোট আবেদনকারী: ${parsed.entries.length} • মোট Job Card: ${parsed.totalHouseholds}'
                            '${parsed.villages.isNotEmpty ? ' • গ্রাম: ${parsed.villages.length} টি' : ''}'
                            '${parsed.hasAadhaarSheet ? ' • Aadhaar/ABPS শিট পাওয়া গেছে ✓' : ''}',
                            style: TextStyle(
                              fontSize: 13,
                              color: Colors.grey.shade800,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: parsed.statusCounts.entries
                                .map(
                                  (e) => Chip(
                                    visualDensity: VisualDensity.compact,
                                    backgroundColor: _statusChipColor(e.key),
                                    label: Text(
                                      '${e.key}: ${e.value}',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: _statusTextColor(e.key),
                                      ),
                                    ),
                                  ),
                                )
                                .toList(),
                          ),
                          const Divider(height: 22),
                          const Text(
                            'নমুনা রেকর্ড (প্রথম ২৫টি):',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                            ),
                          ),
                          const SizedBox(height: 6),
                          ListView.separated(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            itemCount: parsed.entries.length > 25
                                ? 25
                                : parsed.entries.length,
                            separatorBuilder: (_, __) =>
                                const Divider(height: 1),
                            itemBuilder: (context, index) {
                              final item = parsed.entries[index];
                              return ListTile(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                leading: Text(
                                  item.sNo.isNotEmpty
                                      ? item.sNo
                                      : '${index + 1}',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.bold),
                                ),
                                title: Text(
                                  '${item.applicantName} (${item.gender.isEmpty ? '-' : item.gender})',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w600),
                                ),
                                subtitle: Text(
                                  '${item.jobCardNumber}'
                                  '${item.village.isNotEmpty ? ' • ${item.village}' : ''}'
                                  '${item.headOfHousehold.isNotEmpty ? ' • Head: ${item.headOfHousehold}' : ''}'
                                  '${item.issueDate.isNotEmpty ? ' • Date: ${item.issueDate}' : ''}',
                                  style: const TextStyle(fontSize: 12),
                                ),
                                trailing: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: _statusChipColor(item.status),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    item.status.isEmpty ? '-' : item.status,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: _statusTextColor(item.status),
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
                  const SizedBox(height: 14),
                  ElevatedButton.icon(
                    icon: const Icon(Icons.cloud_upload),
                    label: Text(
                      'UPLOAD & REPLACE ${parsed.entries.length} STATUS RECORDS',
                    ),
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      backgroundColor: Colors.green.shade700,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: _uploadToDatabase,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
