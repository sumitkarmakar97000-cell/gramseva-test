import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../core/models/panchayat_model.dart';
import '../../core/models/scheme_entry_model.dart';
import '../../core/models/user_model.dart';
import '../../core/services/excel_service.dart';
import '../../core/services/firestore_service.dart';
import '../../core/services/pdf_service.dart';
import '../schemes/scheme_entry_form_screen.dart';

class AdminSchemesScreen extends StatefulWidget {
  final PanchayatModel panchayat;
  final UserModel adminUser;
  final bool readOnly;

  const AdminSchemesScreen({
    super.key,
    required this.panchayat,
    required this.adminUser,
    this.readOnly = false,
  });

  @override
  State<AdminSchemesScreen> createState() => _AdminSchemesScreenState();
}

class _AdminSchemesScreenState extends State<AdminSchemesScreen> {
  final FirestoreService _firestoreService = FirestoreService();
  final ExcelService _excelService = ExcelService();
  final PdfService _pdfService = PdfService();
  String _statusFilter = 'all';
  bool _exporting = false;

  Future<void> _exportExcel(List<SchemeEntryModel> list) async {
    if (list.isEmpty || _exporting) return;
    setState(() => _exporting = true);
    try {
      final res = await _excelService.generateSchemeEntriesExcel(
        filePrefix: widget.panchayat.code,
        entries: list,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: Colors.green.shade700,
          content: Text(res.isWebDownload
              ? '${list.length} টি Scheme-এর Excel (A–BB) ডাউনলোড হয়েছে!'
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

  Future<void> _exportAllPdf(List<SchemeEntryModel> list) async {
    if (list.isEmpty || _exporting) return;
    setState(() => _exporting = true);
    try {
      final res = await _pdfService.generateAllSchemesTablePdf(
        panchayat: widget.panchayat,
        user: widget.adminUser,
        entries: list,
        includeOfficeFields: true,
        filePrefix: '${widget.panchayat.code}_OFFICE',
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: Colors.green.shade700,
          content: Text(res.isWebDownload
              ? '${list.length} টি Scheme-এর Table PDF ডাউনলোড হয়েছে!'
              : 'PDF সেভ হয়েছে: ${res.path}'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(backgroundColor: Colors.red, content: Text('PDF Error: $e')),
      );
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _exportPdf(SchemeEntryModel entry) async {
    if (_exporting) return;
    setState(() => _exporting = true);
    try {
      final photos = await _firestoreService.fetchSchemeEntryPhotos(
        widget.panchayat.id,
        entry.id,
      );
      final res = await _pdfService.generateSchemeEntryPdf(
        panchayat: widget.panchayat,
        entry: entry,
        photos: photos,
        includeOfficeFields: true,
        filePrefix: '${widget.panchayat.code}_OFFICE',
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: Colors.green.shade700,
          content: Text(res.isWebDownload
              ? 'Scheme PDF ডাউনলোড হয়েছে: ${res.fileName}'
              : 'Scheme PDF সেভ হয়েছে: ${res.path}'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(backgroundColor: Colors.red, content: Text('PDF Error: $e')),
      );
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _confirmDeleteScheme(SchemeEntryModel entry) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Scheme Entry ডিলিট করবেন?'),
        content: Text(
          '"${entry.schemeName}"\n(Submitted by: ${entry.submittedByName})\n\nএটি স্থায়ীভাবে মুছে যাবে।',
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
      await _firestoreService.deleteSchemeEntry(
        widget.panchayat.id,
        entry.id,
        widget.adminUser,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Scheme Entry ডিলিট হয়েছে।')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(backgroundColor: Colors.red, content: Text('Delete Error: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    const saffronPrimary = Color(0xFFE65100);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.readOnly
              ? 'GP Schemes Overview (${widget.panchayat.code})'
              : 'Office Scheme Portal (${widget.panchayat.code})',
        ),
        backgroundColor: saffronPrimary,
        foregroundColor: Colors.white,
      ),
      floatingActionButton: widget.readOnly
          ? null
          : FloatingActionButton.extended(
              backgroundColor: saffronPrimary,
              foregroundColor: Colors.white,
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => SchemeEntryFormScreen(
                    currentUser: widget.adminUser,
                    panchayat: widget.panchayat,
                  ),
                ),
              ),
              icon: const Icon(Icons.add),
              label: const Text('New Scheme Entry'),
            ),
      body: StreamBuilder<List<SchemeEntryModel>>(
        stream: _firestoreService.watchSchemeEntries(widget.panchayat.id),
        builder: (context, snap) {
          if (snap.hasError) {
            return Center(child: Text('Error: ${snap.error}'));
          }
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final allEntries = snap.data!;
          final filtered = _statusFilter == 'all'
              ? allEntries
              : allEntries.where((e) => e.status == _statusFilter).toList();

          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Expanded(
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          ChoiceChip(
                            label: Text('All (${allEntries.length})'),
                            selected: _statusFilter == 'all',
                            onSelected: (_) =>
                                setState(() => _statusFilter = 'all'),
                          ),
                          ChoiceChip(
                            label: const Text('Pending Q–AN'),
                            selected: _statusFilter == 'submitted_by_user',
                            onSelected: (_) => setState(
                                () => _statusFilter = 'submitted_by_user'),
                          ),
                          ChoiceChip(
                            label: const Text('Office Completed'),
                            selected: _statusFilter == 'office_completed',
                            onSelected: (_) => setState(
                                () => _statusFilter = 'office_completed'),
                          ),
                        ],
                      ),
                    ),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.green.shade700,
                        foregroundColor: Colors.white,
                      ),
                      icon: const Icon(Icons.table_view, size: 18),
                      label: const Text('All Excel'),
                      onPressed: (filtered.isEmpty || _exporting)
                          ? null
                          : () => _exportExcel(filtered),
                    ),
                    const SizedBox(width: 6),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.picture_as_pdf, size: 18),
                      label: const Text('All PDF'),
                      onPressed: (filtered.isEmpty || _exporting)
                          ? null
                          : () => _exportAllPdf(filtered),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: filtered.isEmpty
                    ? const Center(
                        child: Text(
                          'এখনো কোনো Scheme Entry পাওয়া যায়নি।\nUser-রা ফর্ম জমা দিলে এখানে দেখাবে এবং Office Staff Q–AN পূরণ করে Excel জেনারেট করতে পারবে।',
                          textAlign: TextAlign.center,
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(12, 0, 12, 84),
                        itemCount: filtered.length,
                        itemBuilder: (context, index) {
                          final entry = filtered[index];
                          final isDone = entry.status == 'office_completed';
                          final dateStr = entry.createdAt != null
                              ? DateFormat('dd MMM yyyy')
                                  .format(entry.createdAt!)
                              : '';

                          return Card(
                            margin: const EdgeInsets.only(bottom: 10),
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          entry.schemeName,
                                          style: const TextStyle(
                                            fontSize: 16,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                      Chip(
                                        backgroundColor: isDone
                                            ? Colors.green.shade100
                                            : Colors.orange.shade100,
                                        label: Text(
                                          isDone
                                              ? 'OFFICE COMPLETED'
                                              : 'PENDING Q–AN',
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold,
                                            color: isDone
                                                ? Colors.green.shade800
                                                : Colors.orange.shade900,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  Text(
                                    'Sansad: ${entry.sansadNo.isEmpty ? "-" : entry.sansadNo} • Village: ${entry.locationVillage.isEmpty ? "-" : entry.locationVillage} • Photos: ${entry.photoCount}',
                                  ),
                                  if (entry.workName.isNotEmpty)
                                    Text(
                                      'Work: ${entry.workName} (${entry.ibsCommunity})',
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w500),
                                    ),
                                  Text(
                                    'Submitted by: ${entry.submittedByName} (${entry.submittedByUserId})${dateStr.isEmpty ? "" : " • $dateStr"}',
                                    style: TextStyle(
                                        fontSize: 12,
                                        color: Colors.grey.shade700),
                                  ),
                                  const SizedBox(height: 8),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 6,
                                    children: [
                                      if (!widget.readOnly)
                                        ElevatedButton.icon(
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor: saffronPrimary,
                                            foregroundColor: Colors.white,
                                          ),
                                          icon: const Icon(Icons.edit_note,
                                              size: 18),
                                          label: Text(isDone
                                              ? 'Edit Q–AN'
                                              : 'Fill Q–AN (Office)'),
                                          onPressed: () => Navigator.push(
                                            context,
                                            MaterialPageRoute(
                                              builder: (_) =>
                                                  SchemeEntryFormScreen(
                                                currentUser: widget.adminUser,
                                                panchayat: widget.panchayat,
                                                existingEntry: entry,
                                              ),
                                            ),
                                          ),
                                        ),
                                      OutlinedButton.icon(
                                        icon: const Icon(Icons.table_view,
                                            size: 18),
                                        label: const Text('Excel'),
                                        onPressed: _exporting
                                            ? null
                                            : () => _exportExcel([entry]),
                                      ),
                                      OutlinedButton.icon(
                                        icon: const Icon(Icons.picture_as_pdf,
                                            size: 18),
                                        label: const Text('PDF'),
                                        onPressed: _exporting
                                            ? null
                                            : () => _exportPdf(entry),
                                      ),
                                      if (!widget.readOnly &&
                                          widget.adminUser.isGpAdmin)
                                        OutlinedButton.icon(
                                          style: OutlinedButton.styleFrom(
                                            foregroundColor: Colors.red.shade700,
                                            side: BorderSide(
                                                color: Colors.red.shade300),
                                          ),
                                          icon: const Icon(Icons.delete_outline,
                                              size: 18),
                                          label: const Text('Delete'),
                                          onPressed: () =>
                                              _confirmDeleteScheme(entry),
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}
