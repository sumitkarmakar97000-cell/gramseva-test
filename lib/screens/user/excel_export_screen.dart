import 'package:flutter/material.dart';
import '../../core/models/panchayat_model.dart';
import '../../core/models/selection_model.dart';
import '../../core/models/user_model.dart';
import '../../core/services/excel_service.dart';
import '../../core/services/pdf_service.dart';

class ExcelExportScreen extends StatefulWidget {
  final UserModel currentUser;
  final PanchayatModel panchayat;
  final String batchName;
  final List<SelectionModel> selectedList;

  const ExcelExportScreen({
    super.key,
    required this.currentUser,
    required this.panchayat,
    required this.batchName,
    required this.selectedList,
  });

  @override
  State<ExcelExportScreen> createState() => _ExcelExportScreenState();
}

class _ExcelExportScreenState extends State<ExcelExportScreen> {
  final ExcelService _excelService = ExcelService();
  final PdfService _pdfService = PdfService();
  bool _isGenerating = false;
  SavedFileResult? _savedResult;

  Future<void> _exportNow({required bool asPdf}) async {
    setState(() => _isGenerating = true);
    try {
      final res = asPdf
          ? await _pdfService.generateWorkDemandPdf(
              panchayat: widget.panchayat,
              batchName: widget.batchName,
              generatedBy:
                  '${widget.currentUser.userName} (${widget.currentUser.userId})',
              selections: widget.selectedList,
              filePrefix:
                  '${widget.panchayat.code}_${widget.currentUser.userId}',
            )
          : await _excelService.generateSelectedExcel(
              filePrefix:
                  '${widget.panchayat.code}_${widget.currentUser.userId}',
              selections: widget.selectedList,
              panchayatName: widget.panchayat.name,
              batchName: widget.batchName,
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
                ? '${asPdf ? "PDF" : "Excel"} ফাইল ডাউনলোড হয়েছে: ${res.fileName}'
                : '${asPdf ? "PDF" : "Excel"} ফাইল সেভ হয়েছে:\n${res.path}',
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
        title: const Text('Export Selected Report'),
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
                    Text('Batch: ${widget.batchName}'),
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
                      subtitle: Text(item.sansad.isEmpty
                          ? item.name
                          : '${item.name} • ${item.sansad}'),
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
                      label: const Text('OPEN FILE'),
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
            Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 52,
                    child: ElevatedButton.icon(
                      icon: const Icon(Icons.table_view),
                      label: _isGenerating
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                  color: Colors.white, strokeWidth: 2),
                            )
                          : const Text('DOWNLOAD .XLSX',
                              style: TextStyle(fontWeight: FontWeight.bold)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.green.shade700,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: _isGenerating
                          ? null
                          : () => _exportNow(asPdf: false),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: SizedBox(
                    height: 52,
                    child: ElevatedButton.icon(
                      icon: const Icon(Icons.picture_as_pdf),
                      label: _isGenerating
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                  color: Colors.white, strokeWidth: 2),
                            )
                          : const Text('OFFICIAL PDF',
                              style: TextStyle(fontWeight: FontWeight.bold)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFE65100),
                        foregroundColor: Colors.white,
                      ),
                      onPressed:
                          _isGenerating ? null : () => _exportNow(asPdf: true),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
