import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../core/models/activity_log_model.dart';
import '../../core/models/panchayat_model.dart';
import '../../core/services/firestore_service.dart';

class ActivityLogScreen extends StatelessWidget {
  final PanchayatModel panchayat;
  const ActivityLogScreen({super.key, required this.panchayat});

  @override
  Widget build(BuildContext context) {
    final firestoreService = FirestoreService();
    const saffronPrimary = Color(0xFFE65100);

    return Scaffold(
      appBar: AppBar(
        title: Text('Activity Log (${panchayat.code})'),
        backgroundColor: saffronPrimary,
        foregroundColor: Colors.white,
      ),
      body: StreamBuilder<List<ActivityLogModel>>(
        stream: firestoreService.watchActivityLogs(panchayat.id),
        builder: (context, snap) {
          if (snap.hasError) {
            return Center(child: Text('Error: ${snap.error}'));
          }
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final logs = snap.data!;
          if (logs.isEmpty) {
            return const Center(
              child: Text('এখনো কোনো Activity Log রেকর্ড হয়নি।'),
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.all(12),
            itemCount: logs.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (context, index) {
              final log = logs[index];
              final timeStr = log.createdAt != null
                  ? DateFormat('dd MMM yyyy, hh:mm a').format(log.createdAt!)
                  : 'Just now';

              return ListTile(
                leading: const CircleAvatar(
                  backgroundColor: Color(0xFFFFF3E0),
                  child: Icon(Icons.history, color: saffronPrimary),
                ),
                title: Text(
                  log.action,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (log.details.isNotEmpty) Text(log.details),
                    Text(
                      '${log.actorName} (${log.actorUserId}) • $timeStr',
                      style:
                          TextStyle(fontSize: 11.5, color: Colors.grey.shade600),
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}
