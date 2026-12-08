import 'package:excel/excel.dart';
import 'package:file_picker/file_picker.dart';
import 'package:intl/intl.dart';
import '../models/job_card_status_model.dart';
import '../models/payment_monitoring_model.dart';
import '../models/scheme_entry_model.dart';
import '../models/scheme_model.dart';
import '../models/selection_model.dart';
import 'file_saver_stub.dart'
    if (dart.library.html) 'file_saver_web.dart'
    if (dart.library.io) 'file_saver_io.dart';

export 'file_saver_stub.dart'
    if (dart.library.html) 'file_saver_web.dart'
    if (dart.library.io) 'file_saver_io.dart'
    show
        SavedFileResult,
        openSavedFile,
        shareSavedFile,
        readFileBytesFromPath,
        saveFileBytes;

class StatusExcelParseResult {
  final List<JobCardStatusEntry> entries;
  final String fileName;
  final List<String> villages;
  final Map<String, int> statusCounts;
  final int totalHouseholds;
  final bool hasAadhaarSheet;

  const StatusExcelParseResult({
    required this.entries,
    required this.fileName,
    required this.villages,
    required this.statusCounts,
    required this.totalHouseholds,
    required this.hasAadhaarSheet,
  });
}

class ExcelService {
  String _cellText(List<Data?> row, int idx) {
    if (idx < 0 || idx >= row.length) return '';
    return row[idx]?.value?.toString().trim() ?? '';
  }

  String _cleanSerialNumber(String raw) {
    final trimmed = raw.trim();
    if (trimmed.endsWith('.0')) {
      final withoutDot = trimmed.substring(0, trimmed.length - 2);
      if (int.tryParse(withoutDot) != null) return withoutDot;
    }
    return trimmed;
  }

  String _formatIssueDate(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';

    final numeric = double.tryParse(trimmed);
    if (numeric != null && numeric >= 10000 && numeric <= 80000) {
      final dt = DateTime(1899, 12, 30).add(Duration(days: numeric.round()));
      return DateFormat('dd/MM/yyyy').format(dt);
    }

    final parsed = DateTime.tryParse(trimmed);
    if (parsed != null) {
      return DateFormat('dd/MM/yyyy').format(parsed);
    }

    return trimmed;
  }

  Future<StatusExcelParseResult?> pickAndParseJobCardStatusExcel({
    void Function(String status)? onProgress,
  }) async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['xlsx'],
      withData: true,
    );

    if (result == null || result.files.isEmpty) {
      return null;
    }

    final pickedFile = result.files.first;
    final fileName = pickedFile.name;
    onProgress?.call('Excel ফাইল মেমোরিতে লোড হচ্ছে...');
    await Future.delayed(const Duration(milliseconds: 50));

    final bytes =
        pickedFile.bytes ?? await readFileBytesFromPath(pickedFile.path);
    if (bytes == null) {
      throw Exception('Excel ফাইলটি পড়া যায়নি।');
    }

    onProgress?.call('Excel ডেটা ডিকোড হচ্ছে (বড় ফাইলে কয়েক সেকেন্ড লাগতে পারে)...');
    await Future.delayed(const Duration(milliseconds: 50));

    final excel = Excel.decodeBytes(bytes);
    if (excel.tables.isEmpty) {
      throw Exception('Excel ফাইলে কোনো Worksheet পাওয়া যায়নি।');
    }

    // Locate main Status Register sheet and optional Aadhaar/ABPS sheet
    String? statusSheetName;
    String? aadhaarSheetName;

    for (final name in excel.tables.keys) {
      final sheet = excel.tables[name];
      if (sheet == null || sheet.maxRows == 0) continue;
      final scanLimit = sheet.maxRows < 5 ? sheet.maxRows : 5;
      for (int r = 0; r < scanLimit; r++) {
        final rowJoined = sheet.rows[r]
            .map((c) => c?.value?.toString().toLowerCase() ?? '')
            .join(' ');
        if (statusSheetName == null &&
            rowJoined.contains('job card') &&
            (rowJoined.contains('status') ||
                rowJoined.contains('head of household'))) {
          statusSheetName = name;
          break;
        }
        if (aadhaarSheetName == null &&
            rowJoined.contains('job card') &&
            (rowJoined.contains('aadhaar') || rowJoined.contains('abps'))) {
          aadhaarSheetName = name;
          break;
        }
      }
    }

    statusSheetName ??= excel.tables.keys.first;

    // Parse optional Sheet2 (Aadhaar Seeded & ABPS Enabled)
    final Map<String, ({String aadhaar, String abps})> aadhaarMap = {};
    if (aadhaarSheetName != null && aadhaarSheetName != statusSheetName) {
      final sheet2 = excel.tables[aadhaarSheetName];
      if (sheet2 != null) {
        int colJc = 1;
        int colName = 3;
        int colAadhaar = 6;
        int colAbps = 8;
        int headerRow2 = 0;

        final scanLimit = sheet2.maxRows < 5 ? sheet2.maxRows : 5;
        for (int r = 0; r < scanLimit; r++) {
          final row = sheet2.rows[r];
          bool foundJc = false;
          for (int c = 0; c < row.length; c++) {
            final h = _cellText(row, c).toLowerCase();
            if (h.contains('job card')) {
              colJc = c;
              foundJc = true;
            } else if (h.contains('applicant')) {
              colName = c;
            } else if (h.contains('aadhaar')) {
              colAadhaar = c;
            } else if (h.contains('abps')) {
              colAbps = c;
            }
          }
          if (foundJc) {
            headerRow2 = r;
            break;
          }
        }

        for (int r = headerRow2 + 1; r < sheet2.maxRows; r++) {
          final row = sheet2.rows[r];
          final jc = _cellText(row, colJc);
          final name = _cellText(row, colName);
          if (jc.isEmpty || name.isEmpty) continue;
          final aadhaar = _cellText(row, colAadhaar);
          final abps = _cellText(row, colAbps);
          final key = '${jc.toLowerCase()}||${name.toLowerCase()}';
          aadhaarMap[key] = (aadhaar: aadhaar, abps: abps);

          if (r % 1500 == 0) {
            onProgress?.call('Aadhaar/ABPS তথ্য পড়া হচ্ছে ($r/${sheet2.maxRows})...');
            await Future.delayed(Duration.zero);
          }
        }
      }
    }

    final mainSheet = excel.tables[statusSheetName];
    if (mainSheet == null) {
      throw Exception('Status Register sheet পাওয়া যায়নি।');
    }

    // Detect column mapping from header row
    int headerRowIdx = 0;
    int colSNo = 0;
    int colHead = 1;
    int colCaste = 2;
    int colApplicant = 3;
    int colFatherHusband = 4;
    int colGender = 5;
    int colJobCard = 6;
    int colIssueDate = 7;
    int colStatus = 8;

    final headerScanLimit = mainSheet.maxRows < 10 ? mainSheet.maxRows : 10;
    for (int r = 0; r < headerScanLimit; r++) {
      final row = mainSheet.rows[r];
      bool foundJc = false;
      bool foundName = false;
      for (int c = 0; c < row.length; c++) {
        final h = _cellText(row, c).toLowerCase();
        if (h.isEmpty) continue;
        if (h.contains('s.no') || h == 'sl' || h.contains('sl.')) {
          colSNo = c;
        } else if (h.contains('head')) {
          colHead = c;
        } else if (h.contains('caste')) {
          colCaste = c;
        } else if (h.contains('applicant')) {
          colApplicant = c;
          foundName = true;
        } else if (h.contains('father') || h.contains('husband')) {
          colFatherHusband = c;
        } else if (h.contains('gender') || h == 'sex') {
          colGender = c;
        } else if (h.contains('job card')) {
          colJobCard = c;
          foundJc = true;
        } else if (h.contains('issue date') || h.contains('date')) {
          colIssueDate = c;
        } else if (h.contains('status')) {
          colStatus = c;
        }
      }
      if (foundJc && foundName) {
        headerRowIdx = r;
        break;
      }
    }

    final entries = <JobCardStatusEntry>[];
    final villagesSet = <String>{};
    final householdsSet = <String>{};
    final statusCounts = <String, int>{};

    String currentVillage = '';
    String lastJobCard = '';
    String lastHead = '';
    String lastCaste = '';

    for (int r = headerRowIdx + 1; r < mainSheet.maxRows; r++) {
      final row = mainSheet.rows[r];
      if (row.isEmpty) continue;

      final firstCol = _cellText(row, 0);
      final firstColLower = firstCol.toLowerCase();
      if (firstColLower.startsWith('village')) {
        final colonIdx = firstCol.indexOf(':');
        final parsedVillage = colonIdx >= 0
            ? firstCol.substring(colonIdx + 1).trim()
            : firstCol.trim();
        if (parsedVillage.isNotEmpty) {
          currentVillage = parsedVillage;
          villagesSet.add(currentVillage);
        }
        continue;
      }

      final jobCardNumber = _cellText(row, colJobCard);
      final applicantName = _cellText(row, colApplicant);

      if (jobCardNumber.isEmpty || applicantName.isEmpty) continue;
      // Skip column index rows like 1.0 | 2.0 | ... | 9.0 | 10.0 | 11.0
      if (double.tryParse(jobCardNumber) != null ||
          double.tryParse(applicantName) != null) {
        continue;
      }
      if (jobCardNumber.toLowerCase().contains('job card') ||
          applicantName.toLowerCase() == 'name of applicant') {
        continue;
      }

      var head = _cellText(row, colHead);
      var caste = _cellText(row, colCaste);
      final fatherOrHusband = _cellText(row, colFatherHusband);
      final gender = _cellText(row, colGender);
      final sNo = _cleanSerialNumber(_cellText(row, colSNo));
      final issueDate = _formatIssueDate(_cellText(row, colIssueDate));
      final status = _cellText(row, colStatus);

      // Carry forward household head & caste for subsequent members on same job card
      if (jobCardNumber.toLowerCase() == lastJobCard.toLowerCase()) {
        if (head.isEmpty) {
          head = lastHead;
        } else {
          lastHead = head;
        }
        if (caste.isEmpty) {
          caste = lastCaste;
        } else {
          lastCaste = caste;
        }
      } else {
        lastJobCard = jobCardNumber;
        lastHead = head;
        lastCaste = caste;
      }

      final lookupKey =
          '${jobCardNumber.toLowerCase()}||${applicantName.toLowerCase()}';
      final cleanName = applicantName.replaceAll('*', '').trim();
      final fallbackKey =
          '${jobCardNumber.toLowerCase()}||${cleanName.toLowerCase()}';
      final extra = aadhaarMap[lookupKey] ?? aadhaarMap[fallbackKey];

      householdsSet.add(jobCardNumber.toLowerCase());
      final statusKey = status.isEmpty ? 'Unknown' : status;
      statusCounts[statusKey] = (statusCounts[statusKey] ?? 0) + 1;

      entries.add(JobCardStatusEntry(
        sNo: sNo,
        village: currentVillage,
        headOfHousehold: head,
        caste: caste,
        applicantName: applicantName,
        fatherOrHusbandName: fatherOrHusband,
        gender: gender,
        jobCardNumber: jobCardNumber,
        issueDate: issueDate,
        status: status,
        aadhaarSeeded: extra?.aadhaar ?? '',
        abpsEnabled: extra?.abps ?? '',
      ));

      if (r % 1500 == 0) {
        onProgress?.call('রেকর্ড প্রসেস হচ্ছে ($r/${mainSheet.maxRows})...');
        await Future.delayed(Duration.zero);
      }
    }

    return StatusExcelParseResult(
      entries: entries,
      fileName: fileName,
      villages: villagesSet.toList(),
      statusCounts: statusCounts,
      totalHouseholds: householdsSet.length,
      hasAadhaarSheet: aadhaarMap.isNotEmpty,
    );
  }
  Future<List<Map<String, String>>> pickAndParseMasterExcel() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['xlsx'],
      withData: true,
    );

    if (result == null || result.files.isEmpty) {
      return [];
    }

    final pickedFile = result.files.first;
    final bytes =
        pickedFile.bytes ?? await readFileBytesFromPath(pickedFile.path);
    if (bytes == null) {
      throw Exception('Excel ফাইলটি পড়া যায়নি।');
    }

    final excel = Excel.decodeBytes(bytes);
    final Map<String, Map<String, String>> uniqueRecords = {};

    for (final table in excel.tables.keys) {
      final sheet = excel.tables[table];
      if (sheet == null) continue;

      for (int rowIndex = 0; rowIndex < sheet.maxRows; rowIndex++) {
        final row = sheet.rows[rowIndex];
        if (row.length < 2) continue;

        final rawCard = row[0]?.value?.toString().trim() ?? '';
        final rawName = row[1]?.value?.toString().trim() ?? '';
        final rawSansad =
            row.length >= 3 ? (row[2]?.value?.toString().trim() ?? '') : '';

        if (rawCard.isEmpty || rawName.isEmpty) continue;

        if (rowIndex == 0 &&
            (rawCard.toLowerCase().contains('job') ||
                rawCard.toLowerCase().contains('sl') ||
                rawName.toLowerCase() == 'name')) {
          continue;
        }

        final key = '${rawCard.toLowerCase()}||${rawName.toLowerCase()}';
        if (!uniqueRecords.containsKey(key)) {
          uniqueRecords[key] = {
            'jobCardNumber': rawCard,
            'name': rawName,
            'sansad': rawSansad,
          };
        }
      }
      break;
    }

    return uniqueRecords.values.toList();
  }

  Future<SavedFileResult> generateSelectedExcel({
    required String filePrefix,
    required List<SelectionModel> selections,
    String? panchayatName,
    String? batchName,
  }) async {
    final excel = Excel.createExcel();
    final Sheet sheet = excel['Selected_Job_Cards'];
    excel.delete('Sheet1');

    final headerStyle = CellStyle(
      bold: true,
      backgroundColorHex: ExcelColor.fromHexString('#E65100'),
      fontColorHex: ExcelColor.fromHexString('#FFFFFF'),
      horizontalAlign: HorizontalAlign.Center,
    );

    final headers = [
      'SL',
      'User ID',
      'User Name',
      'Job Card Number',
      'Name',
      'Sansad / Booth',
      'Batch',
      'Status',
      if (panchayatName != null && panchayatName.isNotEmpty) 'Gram Panchayat',
    ];

    for (int i = 0; i < headers.length; i++) {
      final cell = sheet
          .cell(CellIndex.indexByColumnRow(columnIndex: i, rowIndex: 0));
      cell.value = TextCellValue(headers[i]);
      cell.cellStyle = headerStyle;
    }

    for (int i = 0; i < selections.length; i++) {
      final item = selections[i];
      final rowIdx = i + 1;

      sheet
          .cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: rowIdx))
          .value = IntCellValue(i + 1);
      sheet
          .cell(CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: rowIdx))
          .value = TextCellValue(item.userId);
      sheet
          .cell(CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: rowIdx))
          .value = TextCellValue(item.userName);
      sheet
          .cell(CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: rowIdx))
          .value = TextCellValue(item.jobCardNumber);
      sheet
          .cell(CellIndex.indexByColumnRow(columnIndex: 4, rowIndex: rowIdx))
          .value = TextCellValue(item.name);
      sheet
          .cell(CellIndex.indexByColumnRow(columnIndex: 5, rowIndex: rowIdx))
          .value = TextCellValue(item.sansad);
      sheet
          .cell(CellIndex.indexByColumnRow(columnIndex: 6, rowIndex: rowIdx))
          .value = TextCellValue(batchName ?? item.batchName);
      sheet
          .cell(CellIndex.indexByColumnRow(columnIndex: 7, rowIndex: rowIdx))
          .value = TextCellValue(item.isSubmitted ? 'Submitted' : 'Selected');

      if (panchayatName != null && panchayatName.isNotEmpty) {
        sheet
            .cell(CellIndex.indexByColumnRow(columnIndex: 8, rowIndex: rowIdx))
            .value = TextCellValue(panchayatName);
      }
    }

    final dateStr = DateFormat('yyyy-MM-dd').format(DateTime.now());
    final cleanPrefix =
        filePrefix.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    final fileName = '${cleanPrefix}_JobCards_$dateStr.xlsx';

    final fileBytes = excel.save();
    if (fileBytes == null) {
      throw Exception('Excel ফাইল তৈরি করতে সমস্যা হয়েছে।');
    }

    return saveFileBytes(
      bytes: fileBytes,
      fileName: fileName,
      mimeType:
          'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    );
  }

  Future<SavedFileResult> generateSchemeApplicationsExcel({
    required String filePrefix,
    required List<SchemeApplicationModel> applications,
    required String panchayatName,
  }) async {
    final excel = Excel.createExcel();
    final Sheet sheet = excel['Scheme_Applications'];
    excel.delete('Sheet1');

    final headerStyle = CellStyle(
      bold: true,
      backgroundColorHex: ExcelColor.fromHexString('#1B8A5A'),
      fontColorHex: ExcelColor.fromHexString('#FFFFFF'),
      horizontalAlign: HorizontalAlign.Center,
    );

    final headers = [
      'SL',
      'Scheme',
      'Applicant Name',
      'Job Card Number',
      'Phone',
      'Sansad / Booth',
      'Status',
      'Remarks',
      'Submitted By',
      'Gram Panchayat',
    ];

    for (int i = 0; i < headers.length; i++) {
      final cell = sheet
          .cell(CellIndex.indexByColumnRow(columnIndex: i, rowIndex: 0));
      cell.value = TextCellValue(headers[i]);
      cell.cellStyle = headerStyle;
    }

    for (int i = 0; i < applications.length; i++) {
      final item = applications[i];
      final rowIdx = i + 1;
      final values = [
        item.schemeTitle,
        item.applicantName,
        item.jobCardNumber,
        item.phone,
        item.sansad,
        item.status.toUpperCase(),
        item.remarks,
        '${item.submittedByName} (${item.submittedByUserId})',
        panchayatName,
      ];

      sheet
          .cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: rowIdx))
          .value = IntCellValue(i + 1);
      for (int c = 0; c < values.length; c++) {
        sheet
            .cell(CellIndex.indexByColumnRow(
                columnIndex: c + 1, rowIndex: rowIdx))
            .value = TextCellValue(values[c]);
      }
    }

    final dateStr = DateFormat('yyyy-MM-dd').format(DateTime.now());
    final cleanPrefix =
        filePrefix.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    final fileName = '${cleanPrefix}_Schemes_$dateStr.xlsx';

    final fileBytes = excel.save();
    if (fileBytes == null) {
      throw Exception('Excel ফাইল তৈরি করতে সমস্যা হয়েছে।');
    }

    return saveFileBytes(
      bytes: fileBytes,
      fileName: fileName,
      mimeType:
          'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    );
  }

  Future<SavedFileResult> generateSchemeEntriesExcel({
    required String filePrefix,
    required List<SchemeEntryModel> entries,
  }) async {
    final excel = Excel.createExcel();
    final Sheet sheet = excel['Scheme_Entries'];
    excel.delete('Sheet1');

    final headerStyle = CellStyle(
      bold: true,
      backgroundColorHex: ExcelColor.fromHexString('#E65100'),
      fontColorHex: ExcelColor.fromHexString('#FFFFFF'),
      horizontalAlign: HorizontalAlign.Center,
    );

    // Exact 54 columns A through BB from the user's VB-G RAM G Excel format
    const headers = [
      'District Name',
      'Block Name',
      'GP Name',
      'Sansad No.',
      'Scheme Serial No.\n(continuous no.)',
      'Scheme Name',
      'Priority Sl. No.',
      'At the Location (Village/Mouza Name)',
      'At flag',
      'from flag',
      'Start Location',
      'to flag',
      'End Location',
      'JL No.',
      'Khatian No.',
      'Plot No.',
      'IBS/Community',
      'JC Flag',
      'IBS Job Card No.',
      'Name Flag',
      'IBS holder Name',
      'Master Category Sl. No.',
      'Master Category (4)',
      'Sub Category (29)',
      'Work (318)',
      'Is Convergence (Y/N)',
      'Convergence Dept.',
      'Convergence Type',
      'Convergence Amount \n(if Financial)',
      'Estimated PD (VB-G RAM G)',
      'Estimated Wage (VB-G RAM G)\n(in Lakh)',
      'Estimated Material Cost (VB-G RAM G)\n(in Lakh)',
      'Total Scheme Cost (VB-G RAM G)\n(in Lakh)',
      'Output to be Generated \n(What Asset will be created)',
      'Worksite Inspected by \n(Name, Designation)',
      'Rough Estimate verified by Block / Dist. Engineer\n(Name, Designation)',
      'Scope of Creation Tangible & Visible Asset (Yes/No)',
      'Scope of Livelyhood Generation/ Rural Asset\n(Approx no. of families to be benefited)',
      'Worksite is Govt. land ? \n(Yes/No)',
      'Whether any litigation with land is there\n(Yes/No)',
      'Lat',
      'Long',
      'Lat',
      'Long',
      'Lat',
      'Long',
      'Lat',
      'Long',
      'Existing Length (M)',
      'Existing Width (M)',
      'Existing Height (M)',
      'Proposed Length (M)',
      'Proposed Width (M)',
      'Proposed Height (M)',
    ];

    for (int i = 0; i < headers.length; i++) {
      final cell = sheet
          .cell(CellIndex.indexByColumnRow(columnIndex: i, rowIndex: 0));
      cell.value = TextCellValue(headers[i]);
      cell.cellStyle = headerStyle;
    }

    for (int r = 0; r < entries.length; r++) {
      final e = entries[r];
      final rowIdx = r + 1;
      final vals = <String>[
        e.districtName,
        e.blockName,
        e.gpName,
        e.sansadNo,
        e.schemeSerialNo,
        e.schemeName,
        e.prioritySlNo,
        e.locationVillage,
        e.atFlag,
        e.fromFlag,
        e.startLocation,
        e.toFlag,
        e.endLocation,
        e.jlNo,
        e.khatianNo,
        e.plotNo,
        e.ibsCommunity,
        e.jcFlag,
        e.ibsJobCardNo,
        e.nameFlag,
        e.ibsHolderName,
        e.masterCategorySlNo,
        e.masterCategory,
        e.subCategory,
        e.workName,
        e.isConvergence,
        e.convergenceDept,
        e.convergenceType,
        e.convergenceAmount,
        e.estimatedPd,
        e.estimatedWage,
        e.estimatedMaterialCost,
        e.totalSchemeCost,
        e.outputGenerated,
        e.inspectedBy,
        e.verifiedBy,
        e.tangibleVisibleAsset,
        e.livelihoodFamilies,
        e.isGovtLand,
        e.anyLitigation,
        e.lat1,
        e.long1,
        e.lat2,
        e.long2,
        e.lat3,
        e.long3,
        e.lat4,
        e.long4,
        e.existingLength,
        e.existingWidth,
        e.existingHeight,
        e.proposedLength,
        e.proposedWidth,
        e.proposedHeight,
      ];

      for (int c = 0; c < vals.length; c++) {
        sheet
            .cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: rowIdx))
            .value = TextCellValue(vals[c]);
      }
    }

    final dateStr = DateFormat('yyyy-MM-dd').format(DateTime.now());
    final cleanPrefix =
        filePrefix.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    final fileName = '${cleanPrefix}_VBG_Schemes_$dateStr.xlsx';

    final fileBytes = excel.save();
    if (fileBytes == null) {
      throw Exception('Excel ফাইল তৈরি করতে সমস্যা হয়েছে।');
    }

    return saveFileBytes(
      bytes: fileBytes,
      fileName: fileName,
      mimeType:
          'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    );
  }

  Future<SavedFileResult> generatePaymentMonitoringExcel({
    required String filePrefix,
    required List<PaymentMonitoringModel> records,
    required String panchayatName,
  }) async {
    final excel = Excel.createExcel();
    final Sheet sheet = excel['Payment_Monitoring'];
    excel.delete('Sheet1');

    final headerStyle = CellStyle(
      bold: true,
      backgroundColorHex: ExcelColor.fromHexString('#0F766E'),
      fontColorHex: ExcelColor.fromHexString('#FFFFFF'),
      horizontalAlign: HorizontalAlign.Center,
    );

    final groups = WagelistGroupSummary.groupRecords(records);

    const headers = [
      'SL',
      'Scheme Code',
      'Wagelist Number',
      'Wagelist Amount',
      'FTO Number',
      'FTO Amount',
      'Wagelist FTO Total',
      'Wagelist Match Status',
      'Date',
      'FTO Sanction Number',
      'FTO Copy',
      'Entered By',
      'Gram Panchayat',
    ];

    for (int i = 0; i < headers.length; i++) {
      final cell = sheet
          .cell(CellIndex.indexByColumnRow(columnIndex: i, rowIndex: 0));
      cell.value = TextCellValue(headers[i]);
      cell.cellStyle = headerStyle;
    }

    for (int i = 0; i < records.length; i++) {
      final r = records[i];
      final g = groups[r.wagelistGroupKey];
      final rowIdx = i + 1;
      sheet
          .cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: rowIdx))
          .value = IntCellValue(i + 1);

      String matchText = '-';
      if (g != null) {
        if (g.hasConflictingWagelistAmounts) {
          matchText = 'Wagelist Amount Conflict';
        } else if (g.canCompare) {
          final suffix = g.ftoCount > 1 ? ' (${g.ftoCount} FTOs)' : '';
          matchText = g.isMatched
              ? 'Matched$suffix'
              : 'Mismatch$suffix (Diff: ${g.difference!.toStringAsFixed(2)})';
        }
      }

      final vals = [
        r.schemeCode,
        r.wagelistNumber,
        r.wagelistAmount,
        r.ftoNumber,
        r.ftoAmount,
        g != null && g.hasAnyFtoAmount
            ? g.ftoTotalAmount.toStringAsFixed(2)
            : '',
        matchText,
        r.ftoDate,
        r.ftoSanctionNumber,
        r.hasFtoCopy
            ? 'Uploaded (${r.ftoFileName.isEmpty ? "File" : r.ftoFileName})'
            : 'No',
        r.createdByName.isEmpty
            ? r.createdByUserId
            : '${r.createdByName} (${r.createdByUserId})',
        panchayatName,
      ];

      for (int c = 0; c < vals.length; c++) {
        sheet
            .cell(CellIndex.indexByColumnRow(
                columnIndex: c + 1, rowIndex: rowIdx))
            .value = TextCellValue(vals[c]);
      }
    }

    // Second sheet: Wagelist-level consolidated summary
    final Sheet summarySheet = excel['Wagelist_Summary'];
    const summaryHeaders = [
      'SL',
      'Scheme Code',
      'Wagelist Number',
      'Wagelist Amount',
      'Total FTOs',
      'FTO Numbers',
      'Total FTO Amount',
      'Match Status',
    ];
    for (int i = 0; i < summaryHeaders.length; i++) {
      final cell = summarySheet
          .cell(CellIndex.indexByColumnRow(columnIndex: i, rowIndex: 0));
      cell.value = TextCellValue(summaryHeaders[i]);
      cell.cellStyle = headerStyle;
    }

    final groupList = groups.values.toList();
    for (int i = 0; i < groupList.length; i++) {
      final g = groupList[i];
      final rowIdx = i + 1;
      summarySheet
          .cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: rowIdx))
          .value = IntCellValue(i + 1);

      String statusText = '-';
      if (g.hasConflictingWagelistAmounts) {
        statusText = 'Wagelist Amount Conflict';
      } else if (g.canCompare) {
        statusText = g.isMatched
            ? 'Matched'
            : 'Mismatch (Diff: ${g.difference!.toStringAsFixed(2)})';
      }

      final vals = [
        g.schemeCode,
        g.wagelistNumber,
        g.wagelistAmount?.toStringAsFixed(2) ?? '',
        '${g.ftoCount}',
        g.rows.map((e) => e.ftoNumber).join(', '),
        g.hasAnyFtoAmount ? g.ftoTotalAmount.toStringAsFixed(2) : '',
        statusText,
      ];
      for (int c = 0; c < vals.length; c++) {
        summarySheet
            .cell(CellIndex.indexByColumnRow(
                columnIndex: c + 1, rowIndex: rowIdx))
            .value = TextCellValue(vals[c]);
      }
    }

    final dateStr = DateFormat('yyyy-MM-dd').format(DateTime.now());
    final cleanPrefix =
        filePrefix.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    final fileName = '${cleanPrefix}_Payment_Monitoring_$dateStr.xlsx';

    final fileBytes = excel.save();
    if (fileBytes == null) {
      throw Exception('Excel ফাইল তৈরি করতে সমস্যা হয়েছে।');
    }

    return saveFileBytes(
      bytes: fileBytes,
      fileName: fileName,
      mimeType:
          'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    );
  }
}
