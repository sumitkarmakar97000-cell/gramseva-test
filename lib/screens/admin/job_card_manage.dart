import 'package:flutter/material.dart';
import '../../core/models/job_card_model.dart';
import '../../core/models/panchayat_model.dart';
import '../../core/models/user_model.dart';
import '../../core/services/firestore_service.dart';

class JobCardManageScreen extends StatefulWidget {
  final PanchayatModel panchayat;
  final UserModel adminUser;

  const JobCardManageScreen({
    super.key,
    required this.panchayat,
    required this.adminUser,
  });

  @override
  State<JobCardManageScreen> createState() => _JobCardManageScreenState();
}

class _JobCardManageScreenState extends State<JobCardManageScreen> {
  final FirestoreService _firestoreService = FirestoreService();
  List<JobCardModel> _cards = [];
  bool _loading = true;
  String _searchQuery = '';
  String _selectedSansad = 'All';

  @override
  void initState() {
    super.initState();
    _loadCards();
  }

  Future<void> _loadCards({bool forceRefresh = false}) async {
    setState(() => _loading = true);
    try {
      final list = await _firestoreService.fetchJobCardsCached(
        widget.panchayat,
        forceRefresh: forceRefresh,
      );
      list.sort((a, b) => a.jobCardNumber.compareTo(b.jobCardNumber));
      if (mounted) {
        setState(() {
          _cards = list;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e')),
        );
      }
    }
  }

  void _showAddOrEditDialog({JobCardModel? existingCard}) {
    final isEdit = existingCard != null;
    final cardCtrl =
        TextEditingController(text: existingCard?.jobCardNumber ?? '');
    final nameCtrl = TextEditingController(text: existingCard?.name ?? '');
    final sansadCtrl = TextEditingController(text: existingCard?.sansad ?? '');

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
            TextField(
              controller: sansadCtrl,
              decoration: const InputDecoration(
                labelText: 'Sansad / Booth / Village (Optional)',
              ),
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
                  sansad: sansadCtrl.text,
                  isEdit: isEdit,
                  existingDocId: existingCard?.id,
                  actor: widget.adminUser,
                );
                if (!ctx.mounted) return;
                Navigator.pop(ctx);
                await _loadCards(forceRefresh: true);
              } catch (e) {
                if (!mounted) return;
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

    final sansads = <String>{
      'All',
      for (final c in _cards)
        if (c.sansad.isNotEmpty) c.sansad,
    }.toList()
      ..sort();

    final filtered = _cards.where((c) {
      if (_selectedSansad != 'All' && c.sansad != _selectedSansad) {
        return false;
      }
      if (_searchQuery.isNotEmpty) {
        return c.jobCardNumber.toLowerCase().contains(_searchQuery) ||
            c.name.toLowerCase().contains(_searchQuery) ||
            c.sansad.toLowerCase().contains(_searchQuery);
      }
      return true;
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: Text('Job Cards (${widget.panchayat.code})'),
        backgroundColor: saffronPrimary,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () => _loadCards(forceRefresh: true),
          ),
        ],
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
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
            child: TextField(
              decoration: const InputDecoration(
                hintText: 'Job Card Number, Name অথবা Sansad দিয়ে খুঁজুন...',
                prefixIcon: Icon(Icons.search),
                border: OutlineInputBorder(),
              ),
              onChanged: (val) =>
                  setState(() => _searchQuery = val.trim().toLowerCase()),
            ),
          ),
          if (sansads.length > 1)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: DropdownButtonFormField<String>(
                initialValue:
                    sansads.contains(_selectedSansad) ? _selectedSansad : 'All',
                decoration: const InputDecoration(
                  labelText: 'Filter by Sansad / Booth',
                  border: OutlineInputBorder(),
                  contentPadding:
                      EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                ),
                items: sansads
                    .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _selectedSansad = v);
                },
              ),
            ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : filtered.isEmpty
                    ? const Center(child: Text('কোনো Job Card পাওয়া যায়নি।'))
                    : ListView.builder(
                        itemCount: filtered.length,
                        itemBuilder: (context, index) {
                          final card = filtered[index];
                          return ListTile(
                            leading: CircleAvatar(child: Text('${index + 1}')),
                            title: Text(card.jobCardNumber,
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold)),
                            subtitle: Text(
                              card.sansad.isEmpty
                                  ? card.name
                                  : '${card.name} • ${card.sansad}',
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  icon: const Icon(Icons.edit,
                                      color: Colors.blue),
                                  onPressed: () =>
                                      _showAddOrEditDialog(existingCard: card),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.delete,
                                      color: Colors.red),
                                  onPressed: () async {
                                    await _firestoreService.deleteJobCard(
                                      widget.panchayat.id,
                                      card.id,
                                      actor: widget.adminUser,
                                    );
                                    await _loadCards(forceRefresh: true);
                                  },
                                ),
                              ],
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}
