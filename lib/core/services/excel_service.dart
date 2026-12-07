import 'package:excel/excel.dart';
import 'package:file_picker/file_picker.dart';
import 'package:intl/intl.dart';
import '../models/scheme_entry_model.dart';
import '../models/scheme_model.dart';
import '../models/selection_model.dart';
import 'file_saver_stub.dart'
    if (dart.library.html) 'file_saver_web.dart'
    if (dart.library.io) 'file_saver_io.dart';

export 'file_saver_stub.dart'
    if (dart.library.html) 'file_saver_web.dart'
    if (dart.library.io) 'file_saver_io.dart'
    show SavedFileResult, openSavedFile, shareSavedFile, readFileBytesFromPath;

class ExcelService {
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
}
