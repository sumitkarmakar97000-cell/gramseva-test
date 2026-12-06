import 'package:flutter/material.dart';
import '../../core/models/panchayat_model.dart';
import '../../core/models/selection_model.dart';
import '../../core/models/user_model.dart';
import '../../core/services/excel_service.dart';

class ExcelExportScreen extends StatefulWidget {
  final UserModel currentUser;
  final PanchayatModel panchayat;
  final List<SelectionModel> selectedList;

  const ExcelExportScreen({
    super.key,
    required this.currentUser,
    required this.panchayat,
    required this.selectedList,
  });

  @override
  State<ExcelExportScreen> createState() => _ExcelExportScreenState();
}

class _ExcelExportScreenState extends State<ExcelExportScreen> {
  final ExcelService _excelService = ExcelService();
  bool _isGenerating = false;
  SavedFileResult? _savedResult;

  Future<void> _exportNow() async {
    setState(() => _isGenerating = true);
    try {
      final res = await _excelService.generateSelectedExcel(
        filePrefix: '${widget.panchayat.code}_${widget.currentUser.userId}',
        selections: widget.selectedList,
        panchayatName: widget.panchayat.name,
      );

      setState(() {
        _savedResult = res;
        _isGenerating = false;
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            res.isWebDownload
                ? 'Excel ফাইল ডাউনলোড হয়েছে: ${res.fileName}'
                : 'Excel ফাইল সেভ হয়েছে:\n${res.path}',
          ),
          backgroundColor: Colors.green.shade700,
        ),
      );
    } catch (e) {
      setState(() => _isGenerating = false);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('My Selected Excel Export'),
        backgroundColor: Colors.green.shade800,
        foregroundColor: Colors.white,
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Card(
              color: Colors.green.shade50,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    Text(
                      'Total Selected Records: ${widget.selectedList.length}',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: Colors.green.shade900,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text('${widget.panchayat.name} (${widget.panchayat.code})'),
                    Text(
                        'User: ${widget.currentUser.userName} (${widget.currentUser.userId})'),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            const Text('Selected Data Preview:',
                style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Expanded(
              child: Container(
                decoration:
                    BoxDecoration(border: Border.all(color: Colors.grey.shade300)),
                child: ListView.separated(
                  itemCount: widget.selectedList.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final item = widget.selectedList[index];
                    return ListTile(
                      dense: true,
                      leading: Text('${index + 1}'),
                      title: Text(item.jobCardNumber,
                          style: const TextStyle(fontWeight: FontWeight.bold)),
                      subtitle: Text(item.name),
                    );
                  },
                ),
              ),
            ),
            const SizedBox(height: 16),
            if (_savedResult != null &&
                !_savedResult!.isWebDownload &&
                _savedResult!.path != null) ...[
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.open_in_new),
                      label: const Text('OPEN EXCEL'),
                      onPressed: () => openSavedFile(_savedResult!.path!),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.share),
                      label: const Text('SHARE'),
                      onPressed: () => shareSavedFile(_savedResult!.path!),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
            ],
            SizedBox(
              height: 52,
              child: ElevatedButton.icon(
                icon: const Icon(Icons.file_download),
                label: _isGenerating
                    ? const CircularProgressIndicator(color: Colors.white)
                    : const Text('GENERATE & DOWNLOAD .XLSX',
                        style: TextStyle(fontWeight: FontWeight.bold)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.green.shade700,
                  foregroundColor: Colors.white,
                ),
                onPressed: _isGenerating ? null : _exportNow,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
