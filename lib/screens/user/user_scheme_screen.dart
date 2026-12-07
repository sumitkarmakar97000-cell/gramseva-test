import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../core/models/panchayat_model.dart';
import '../../core/models/scheme_entry_model.dart';
import '../../core/models/user_model.dart';
import '../../core/services/firestore_service.dart';
import '../../core/services/pdf_service.dart';
import '../schemes/scheme_entry_form_screen.dart';

class UserSchemeScreen extends StatefulWidget {
  final UserModel currentUser;
  final PanchayatModel panchayat;

  const UserSchemeScreen({
    super.key,
    required this.currentUser,
    required this.panchayat,
  });

  @override
  State<UserSchemeScreen> createState() => _UserSchemeScreenState();
}

class _UserSchemeScreenState extends State<UserSchemeScreen> {
  final FirestoreService _firestoreService = FirestoreService();
  final PdfService _pdfService = PdfService();
  bool _generatingPdf = false;

  Future<void> _downloadPdf(SchemeEntryModel entry) async {
    if (_generatingPdf) return;
    setState(() => _generatingPdf = true);
    try {
      final photos = await _firestoreService.fetchSchemeEntryPhotos(
        widget.panchayat.id,
        entry.id,
      );
      final res = await _pdfService.generateSchemeEntryPdf(
        panchayat: widget.panchayat,
        entry: entry,
        photos: photos,
        includeOfficeFields: false, // Hide Col L & Q-AN for normal users
        filePrefix: '${widget.panchayat.code}_${widget.currentUser.userId}',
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
      if (mounted) setState(() => _generatingPdf = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    const saffronPrimary = Color(0xFFE65100);

    return Scaffold(
      appBar: AppBar(
        title: Text('Scheme Entries (${widget.panchayat.code})'),
        backgroundColor: saffronPrimary,
        foregroundColor: Colors.white,
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: saffronPrimary,
        foregroundColor: Colors.white,
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => SchemeEntryFormScreen(
              currentUser: widget.currentUser,
              panchayat: widget.panchayat,
            ),
          ),
        ),
        icon: const Icon(Icons.add),
        label: const Text('New Scheme Entry'),
      ),
      body: StreamBuilder<List<SchemeEntryModel>>(
        stream: _firestoreService.watchSchemeEntries(
          widget.panchayat.id,
          submittedByUid: widget.currentUser.uid,
        ),
        builder: (context, snap) {
          if (snap.hasError) {
            return Center(child: Text('Error: ${snap.error}'));
          }
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final entries = snap.data!;
          if (entries.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'আপনি এখনো কোনো Scheme Entry করেননি।\nনিচের "+ New Scheme Entry" বাটনে ক্লিক করে ফর্ম পূরণ ও ১–৪টি ছবি আপলোড করুন।',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }

          return ListView.builder(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 84),
            itemCount: entries.length,
            itemBuilder: (context, index) {
              final entry = entries[index];
              final isDone = entry.status == 'office_completed';
              final dateStr = entry.createdAt != null
                  ? DateFormat('dd MMM yyyy').format(entry.createdAt!)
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
                              isDone ? 'OFFICE COMPLETED' : 'SUBMITTED',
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
                      const SizedBox(height: 4),
                      Text(
                        'Sansad: ${entry.sansadNo.isEmpty ? "-" : entry.sansadNo} • Village: ${entry.locationVillage.isEmpty ? "-" : entry.locationVillage} • Photos: ${entry.photoCount}',
                      ),
                      if (dateStr.isNotEmpty)
                        Text(
                          'Date: $dateStr',
                          style: TextStyle(
                              fontSize: 12, color: Colors.grey.shade600),
                        ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          TextButton.icon(
                            icon: const Icon(Icons.edit, size: 18),
                            label: const Text('Edit'),
                            onPressed: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => SchemeEntryFormScreen(
                                  currentUser: widget.currentUser,
                                  panchayat: widget.panchayat,
                                  existingEntry: entry,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: saffronPrimary,
                              foregroundColor: Colors.white,
                            ),
                            icon: const Icon(Icons.picture_as_pdf, size: 18),
                            label: const Text('Download PDF'),
                            onPressed: _generatingPdf
                                ? null
                                : () => _downloadPdf(entry),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
