import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../core/models/panchayat_model.dart';
import '../../core/models/scheme_model.dart';
import '../../core/models/user_model.dart';
import '../../core/services/firestore_service.dart';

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

  void _showApplyDialog(List<SchemeModel> activeSchemes) {
    if (activeSchemes.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
              'এই Panchayat-এ এখনো কোনো সক্রিয় Scheme চালু করা হয়নি। GP Admin-কে Scheme যোগ করতে বলুন।'),
        ),
      );
      return;
    }

    SchemeModel selectedScheme = activeSchemes.first;
    final nameCtrl = TextEditingController();
    final cardCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final sansadCtrl = TextEditingController();
    final remarksCtrl = TextEditingController();
    bool submitting = false;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('সরকারি প্রকল্পের আবেদন'),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<SchemeModel>(
                    initialValue: selectedScheme,
                    decoration: const InputDecoration(
                      labelText: 'Scheme নির্বাচন করুন',
                    ),
                    items: activeSchemes
                        .map((s) => DropdownMenuItem(
                              value: s,
                              child: Text(s.title),
                            ))
                        .toList(),
                    onChanged: (val) {
                      if (val != null) {
                        setDialogState(() => selectedScheme = val);
                      }
                    },
                  ),
                  TextField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(
                        labelText: 'Applicant Name (আবেদনকারীর নাম) *'),
                  ),
                  TextField(
                    controller: cardCtrl,
                    decoration: const InputDecoration(
                        labelText: 'Job Card Number (Optional)'),
                  ),
                  TextField(
                    controller: phoneCtrl,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(
                        labelText: 'Mobile Number (Optional)'),
                  ),
                  TextField(
                    controller: sansadCtrl,
                    decoration: const InputDecoration(
                        labelText: 'Sansad / Booth / Para (Optional)'),
                  ),
                  TextField(
                    controller: remarksCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(
                        labelText: 'Remarks / বিবরণ (Optional)'),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: submitting ? null : () => Navigator.pop(ctx),
              child: const Text('বাতিল'),
            ),
            ElevatedButton(
              onPressed: submitting
                  ? null
                  : () async {
                      if (nameCtrl.text.trim().isEmpty) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                              content: Text('দয়া করে আবেদনকারীর নাম দিন।')),
                        );
                        return;
                      }
                      setDialogState(() => submitting = true);
                      try {
                        await _firestoreService.submitSchemeApplication(
                          widget.panchayat.id,
                          SchemeApplicationModel(
                            id: '',
                            schemeId: selectedScheme.id,
                            schemeTitle: selectedScheme.title,
                            applicantName: nameCtrl.text,
                            jobCardNumber: cardCtrl.text,
                            phone: phoneCtrl.text,
                            sansad: sansadCtrl.text,
                            remarks: remarksCtrl.text,
                            status: 'pending',
                            submittedByUid: widget.currentUser.uid,
                            submittedByUserId: widget.currentUser.userId,
                            submittedByName: widget.currentUser.userName,
                          ),
                          widget.currentUser,
                        );
                        if (!ctx.mounted) return;
                        Navigator.pop(ctx);
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            backgroundColor: Colors.green,
                            content:
                                Text('প্রকল্পের আবেদন সফলভাবে জমা হয়েছে!'),
                          ),
                        );
                      } catch (e) {
                        setDialogState(() => submitting = false);
                        if (!mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Error: $e')),
                        );
                      }
                    },
              child: submitting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('জমা দিন'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const saffronPrimary = Color(0xFFE65100);

    return StreamBuilder<List<SchemeModel>>(
      stream: _firestoreService.watchSchemes(
        widget.panchayat.id,
        activeOnly: true,
      ),
      builder: (context, schemeSnap) {
        final activeSchemes = schemeSnap.data ?? [];

        return Scaffold(
          appBar: AppBar(
            title: Text('Scheme Applications (${widget.panchayat.code})'),
            backgroundColor: saffronPrimary,
            foregroundColor: Colors.white,
          ),
          floatingActionButton: FloatingActionButton.extended(
            backgroundColor: saffronPrimary,
            foregroundColor: Colors.white,
            onPressed: () => _showApplyDialog(activeSchemes),
            icon: const Icon(Icons.note_add),
            label: const Text('New Application'),
          ),
          body: Column(
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                color: Colors.orange.shade50,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Available Schemes (${activeSchemes.length})',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      activeSchemes.isEmpty
                          ? 'এখনো কোনো Active Scheme নেই।'
                          : activeSchemes.map((s) => s.title).join(' • '),
                      style: TextStyle(fontSize: 12.5, color: Colors.grey.shade800),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: StreamBuilder<List<SchemeApplicationModel>>(
                  stream: _firestoreService.watchSchemeApplications(
                    widget.panchayat.id,
                    submittedByUid: widget.currentUser.uid,
                  ),
                  builder: (context, appSnap) {
                    if (appSnap.hasError) {
                      return Center(child: Text('Error: ${appSnap.error}'));
                    }
                    if (!appSnap.hasData) {
                      return const Center(child: CircularProgressIndicator());
                    }

                    final apps = appSnap.data!;
                    if (apps.isEmpty) {
                      return const Center(
                        child: Text(
                          'আপনি এখনো কোনো Scheme Application জমা দেননি।\nনিচের "+ New Application" বাটনে ক্লিক করে আবেদন করুন।',
                          textAlign: TextAlign.center,
                        ),
                      );
                    }

                    return ListView.builder(
                      padding: const EdgeInsets.fromLTRB(12, 12, 12, 84),
                      itemCount: apps.length,
                      itemBuilder: (context, index) {
                        final app = apps[index];
                        final statusColor = app.status == 'approved'
                            ? Colors.green.shade700
                            : app.status == 'rejected'
                                ? Colors.red.shade700
                                : Colors.orange.shade800;
                        final dateStr = app.createdAt != null
                            ? DateFormat('dd MMM yyyy').format(app.createdAt!)
                            : '';

                        return Card(
                          margin: const EdgeInsets.only(bottom: 10),
                          child: ListTile(
                            title: Text(
                              app.applicantName,
                              style:
                                  const TextStyle(fontWeight: FontWeight.bold),
                            ),
                            subtitle: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(app.schemeTitle),
                                if (app.jobCardNumber.isNotEmpty)
                                  Text('Job Card: ${app.jobCardNumber}'),
                                if (dateStr.isNotEmpty)
                                  Text(
                                    'Date: $dateStr',
                                    style: TextStyle(
                                        fontSize: 11.5,
                                        color: Colors.grey.shade600),
                                  ),
                              ],
                            ),
                            trailing: Chip(
                              backgroundColor:
                                  statusColor.withValues(alpha: 0.15),
                              label: Text(
                                app.status.toUpperCase(),
                                style: TextStyle(
                                  color: statusColor,
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
