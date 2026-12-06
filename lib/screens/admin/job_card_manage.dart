import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../../core/models/job_card_model.dart';
import '../../core/models/panchayat_model.dart';
import '../../core/services/firestore_service.dart';

class JobCardManageScreen extends StatefulWidget {
  final PanchayatModel panchayat;
  const JobCardManageScreen({super.key, required this.panchayat});

  @override
  State<JobCardManageScreen> createState() => _JobCardManageScreenState();
}

class _JobCardManageScreenState extends State<JobCardManageScreen> {
  final FirestoreService _firestoreService = FirestoreService();
  String _searchQuery = '';

  void _showAddOrEditDialog({JobCardModel? existingCard}) {
    final isEdit = existingCard != null;
    final cardCtrl =
        TextEditingController(text: existingCard?.jobCardNumber ?? '');
    final nameCtrl = TextEditingController(text: existingCard?.name ?? '');

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title:
            Text(isEdit ? 'Job Card আপডেট করুন' : 'নতুন Job Card যোগ করুন'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: cardCtrl,
              enabled: !isEdit,
              decoration: const InputDecoration(labelText: 'Job Card Number'),
            ),
            TextField(
              controller: nameCtrl,
              decoration:
                  const InputDecoration(labelText: 'Name (বাংলা বা ইংরেজি)'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('বাতিল'),
          ),
          ElevatedButton(
            onPressed: () async {
              if (cardCtrl.text.trim().isEmpty ||
                  nameCtrl.text.trim().isEmpty) {
                return;
              }
              try {
                await _firestoreService.saveSingleJobCard(
                  widget.panchayat.id,
                  cardCtrl.text,
                  nameCtrl.text,
                  isEdit: isEdit,
                  existingDocId: existingCard?.id,
                );
                if (!ctx.mounted) return;
                Navigator.pop(ctx);
              } catch (e) {
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(e.toString().replaceAll('Exception: ', '')),
                  ),
                );
              }
            },
            child: const Text('সেভ করুন'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const saffronPrimary = Color(0xFFE65100);

    return Scaffold(
      appBar: AppBar(
        title: Text('Job Cards (${widget.panchayat.code})'),
        backgroundColor: saffronPrimary,
        foregroundColor: Colors.white,
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _showAddOrEditDialog(),
        backgroundColor: saffronPrimary,
        foregroundColor: Colors.white,
        child: const Icon(Icons.add),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              decoration: const InputDecoration(
                hintText: 'Job Card Number অথবা Name দিয়ে খুঁজুন...',
                prefixIcon: Icon(Icons.search),
                border: OutlineInputBorder(),
              ),
              onChanged: (val) =>
                  setState(() => _searchQuery = val.trim().toLowerCase()),
            ),
          ),
          Expanded(
            child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: _firestoreService.watchJobCards(widget.panchayat.id),
              builder: (context, snapshot) {
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }

                final cards = snapshot.data!.docs
                    .map((doc) => JobCardModel.fromMap(doc.data(), doc.id))
                    .where((c) =>
                        c.jobCardNumber.toLowerCase().contains(_searchQuery) ||
                        c.name.toLowerCase().contains(_searchQuery))
                    .toList();

                if (cards.isEmpty) {
                  return const Center(
                    child: Text('কোনো Job Card পাওয়া যায়নি।'),
                  );
                }

                return ListView.builder(
                  itemCount: cards.length,
                  itemBuilder: (context, index) {
                    final card = cards[index];
                    return ListTile(
                      leading: CircleAvatar(child: Text('${index + 1}')),
                      title: Text(card.jobCardNumber,
                          style: const TextStyle(fontWeight: FontWeight.bold)),
                      subtitle: Text(card.name),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            icon: const Icon(Icons.edit, color: Colors.blue),
                            onPressed: () =>
                                _showAddOrEditDialog(existingCard: card),
                          ),
                          IconButton(
                            icon: const Icon(Icons.delete, color: Colors.red),
                            onPressed: () => _firestoreService.deleteJobCard(
                              widget.panchayat.id,
                              card.id,
                            ),
                          ),
                        ],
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
  }
}
