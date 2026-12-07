import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../core/models/panchayat_model.dart';
import '../../core/models/scheme_entry_model.dart';
import '../../core/models/user_model.dart';
import '../../core/services/excel_service.dart' show openSavedFile;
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

  Future<void> _downloadConsolidatedPdf(List<SchemeEntryModel> entries) async {
    if (_generatingPdf || entries.isEmpty) return;
    setState(() => _generatingPdf = true);
    try {
      final res = await _pdfService.generateAllSchemesTablePdf(
        panchayat: widget.panchayat,
        user: widget.currentUser,
        entries: entries,
        includeOfficeFields: false,
        filePrefix: '${widget.panchayat.code}_${widget.currentUser.userId}',
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: Colors.green.shade700,
          content: Text(res.isWebDownload
              ? '${entries.length} টি Scheme-এর PDF ডাউনলোড হয়েছে: ${res.fileName}'
              : '${entries.length} টি Scheme-এর PDF সেভ হয়েছে: ${res.path}'),
          action: (!res.isWebDownload && res.path != null)
              ? SnackBarAction(
                  label: 'OPEN',
                  textColor: Colors.white,
                  onPressed: () => openSavedFile(res.path!),
                )
              : null,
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

    return StreamBuilder<List<SchemeEntryModel>>(
      stream: _firestoreService.watchSchemeEntries(
        widget.panchayat.id,
        submittedByUid: widget.currentUser.uid,
      ),
      builder: (context, snap) {
        final entries = snap.data ?? [];

        return Scaffold(
          appBar: AppBar(
            title: Text('Scheme Entries (${widget.panchayat.code})'),
            backgroundColor: saffronPrimary,
            foregroundColor: Colors.white,
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: TextButton.icon(
                  style: TextButton.styleFrom(foregroundColor: Colors.white),
                  icon: const Icon(Icons.add),
                  label: const Text('New Entry'),
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => SchemeEntryFormScreen(
                        currentUser: widget.currentUser,
                        panchayat: widget.panchayat,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          body: snap.hasError
              ? Center(child: Text('Error: ${snap.error}'))
              : !snap.hasData
                  ? const Center(child: CircularProgressIndicator())
                  : Column(
                      children: [
                        Expanded(
                          child: entries.isEmpty
                              ? Center(
                                  child: Padding(
                                    padding: const EdgeInsets.all(24),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Text(
                                          'আপনি এখনো কোনো Scheme Entry করেননি।\nনিচের "+ New Scheme Entry" বাটনে ক্লিক করে ফর্ম পূরণ ও ১–৪টি ছবি আপলোড করুন।',
                                          textAlign: TextAlign.center,
                                        ),
                                        const SizedBox(height: 16),
                                        ElevatedButton.icon(
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor: saffronPrimary,
                                            foregroundColor: Colors.white,
                                          ),
                                          icon: const Icon(Icons.add),
                                          label: const Text('New Scheme Entry'),
                                          onPressed: () => Navigator.push(
                                            context,
                                            MaterialPageRoute(
                                              builder: (_) =>
                                                  SchemeEntryFormScreen(
                                                currentUser: widget.currentUser,
                                                panchayat: widget.panchayat,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                )
                              : ListView.builder(
                                  padding: const EdgeInsets.all(12),
                                  itemCount: entries.length,
                                  itemBuilder: (context, index) {
                                    final entry = entries[index];
                                    final isDone =
                                        entry.status == 'office_completed';
                                    final dateStr = entry.createdAt != null
                                        ? DateFormat('dd MMM yyyy')
                                            .format(entry.createdAt!)
                                        : '';

                                    return Card(
                                      margin: const EdgeInsets.only(bottom: 10),
                                      child: ListTile(
                                        leading: CircleAvatar(
                                          backgroundColor:
                                              Colors.orange.shade100,
                                          child: Text(
                                            '${index + 1}',
                                            style: const TextStyle(
                                              fontWeight: FontWeight.bold,
                                              color: saffronPrimary,
                                            ),
                                          ),
                                        ),
                                        title: Text(
                                          entry.schemeName,
                                          style: const TextStyle(
                                              fontWeight: FontWeight.bold),
                                        ),
                                        subtitle: Text(
                                          'Sansad: ${entry.sansadNo.isEmpty ? "-" : entry.sansadNo} • Village: ${entry.locationVillage.isEmpty ? "-" : entry.locationVillage} • Photos: ${entry.photoCount}${dateStr.isEmpty ? "" : " • $dateStr"}',
                                        ),
                                        trailing: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Chip(
                                              visualDensity:
                                                  VisualDensity.compact,
                                              backgroundColor: isDone
                                                  ? Colors.green.shade100
                                                  : Colors.orange.shade100,
                                              label: Text(
                                                isDone ? 'DONE' : 'SUBMITTED',
                                                style: TextStyle(
                                                  fontSize: 10.5,
                                                  fontWeight: FontWeight.bold,
                                                  color: isDone
                                                      ? Colors.green.shade800
                                                      : Colors.orange.shade900,
                                                ),
                                              ),
                                            ),
                                            IconButton(
                                              icon: const Icon(Icons.edit,
                                                  color: Colors.blue),
                                              tooltip: 'Edit',
                                              onPressed: () => Navigator.push(
                                                context,
                                                MaterialPageRoute(
                                                  builder: (_) =>
                                                      SchemeEntryFormScreen(
                                                    currentUser:
                                                        widget.currentUser,
                                                    panchayat: widget.panchayat,
                                                    existingEntry: entry,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    );
                                  },
                                ),
                        ),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: const BoxDecoration(
                            color: Colors.white,
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black12,
                                blurRadius: 4,
                                offset: Offset(0, -2),
                              ),
                            ],
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                flex: 2,
                                child: SizedBox(
                                  height: 50,
                                  child: OutlinedButton.icon(
                                    icon: const Icon(Icons.add),
                                    label: const Text('ADD SCHEME'),
                                    onPressed: () => Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => SchemeEntryFormScreen(
                                          currentUser: widget.currentUser,
                                          panchayat: widget.panchayat,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                flex: 3,
                                child: SizedBox(
                                  height: 50,
                                  child: ElevatedButton.icon(
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: saffronPrimary,
                                      foregroundColor: Colors.white,
                                    ),
                                    icon: const Icon(Icons.picture_as_pdf),
                                    label: Text(
                                      _generatingPdf
                                          ? 'GENERATING PDF...'
                                          : 'DOWNLOAD PDF (${entries.length})',
                                      style: const TextStyle(
                                          fontWeight: FontWeight.bold),
                                    ),
                                    onPressed:
                                        (entries.isEmpty || _generatingPdf)
                                            ? null
                                            : () => _downloadConsolidatedPdf(
                                                entries),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
        );
      },
    );
  }
}
