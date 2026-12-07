import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/services.dart' show FontLoader, rootBundle;
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import '../models/panchayat_model.dart';
import '../models/scheme_entry_model.dart';
import '../models/selection_model.dart';
import '../models/user_model.dart';
import 'file_saver_stub.dart'
    if (dart.library.html) 'file_saver_web.dart'
    if (dart.library.io) 'file_saver_io.dart';

class PdfService {
  static bool _fontsLoaded = false;

  Future<void> _ensureFontsLoaded() async {
    if (_fontsLoaded) return;
    try {
      final bengaliLoader = FontLoader('NotoBengali');
      bengaliLoader
          .addFont(rootBundle.load('assets/fonts/NotoSansBengali-Regular.ttf'));
      await bengaliLoader.load();

      final latinLoader = FontLoader('NotoLatin');
      latinLoader.addFont(rootBundle.load('assets/fonts/Latin-Regular.ttf'));
      await latinLoader.load();

      _fontsLoaded = true;
    } catch (_) {
      // Fallback to platform fonts if custom asset font fails
    }
  }

  ui.Paragraph _buildParagraph(
    String text, {
    required double maxWidth,
    double fontSize = 20,
    bool bold = false,
    ui.Color color = const ui.Color(0xFF111111),
    ui.TextAlign align = ui.TextAlign.left,
    int? maxLines,
  }) {
    final builder = ui.ParagraphBuilder(
      ui.ParagraphStyle(
        textAlign: align,
        fontFamily: 'NotoBengali',
        fontSize: fontSize,
        fontWeight: bold ? ui.FontWeight.bold : ui.FontWeight.normal,
        maxLines: maxLines,
        ellipsis: maxLines != null ? '...' : null,
      ),
    );
    builder.pushStyle(
      ui.TextStyle(
        color: color,
        fontSize: fontSize,
        fontWeight: bold ? ui.FontWeight.bold : ui.FontWeight.normal,
        fontFamily: 'NotoBengali',
        fontFamilyFallback: const ['NotoLatin'],
      ),
    );
    builder.addText(text);
    final p = builder.build();
    p.layout(ui.ParagraphConstraints(width: maxWidth));
    return p;
  }

  String _formatGpLabel(String rawName) {
    final trimmed = rawName.trim();
    if (trimmed.isEmpty) return '______________________________ গ্রাম পঞ্চায়েত';
    final lower = trimmed.toLowerCase();
    if (lower.contains('gram panchayat') ||
        lower.contains('গ্রাম পঞ্চায়েত') ||
        lower.contains('panchayat')) {
      return trimmed;
    }
    return '$trimmed গ্রাম পঞ্চায়েত';
  }

  Future<SavedFileResult> generateWorkDemandPdf({
    required PanchayatModel panchayat,
    required String batchName,
    required String generatedBy,
    required List<SelectionModel> selections,
    required String filePrefix,
    String workName = '',
    String workLocation = '',
    String expectedStartDate = '',
    String supervisorName = '',
    String supervisorMobile = '',
    String supervisorAddress = '',
  }) async {
    await _ensureFontsLoaded();

    // Logical layout 1240 x 1754 rendered at 2x scale => 2480 x 3508 px (300 DPI)
    const double scale = 2.0;
    const int pageW = 1240;
    const int pageH = 1754;
    const int imgW = 2480;
    const int imgH = 3508;
    const double margin = 64;
    const double contentW = pageW - margin * 2;

    final pdf = pw.Document();
    final todayStr = DateFormat('dd/MM/yyyy').format(DateTime.now());
    final gpLabel = _formatGpLabel(panchayat.name);
    final blockLabel = panchayat.block.trim().isEmpty
        ? '____________________________'
        : panchayat.block.trim();
    final districtLabel = panchayat.district.trim().isEmpty
        ? '____________________________'
        : panchayat.district.trim();
    final supName = supervisorName.trim().isEmpty
        ? generatedBy
        : supervisorName.trim();

    int rowCursor = 0;
    int pageNum = 0;
    final totalRows = selections.length;

    while (rowCursor < totalRows || pageNum == 0) {
      final isFirstPage = pageNum == 0;
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(
        recorder,
        ui.Rect.fromLTWH(0, 0, imgW.toDouble(), imgH.toDouble()),
      );

      // White page background
      canvas.drawRect(
        ui.Rect.fromLTWH(0, 0, imgW.toDouble(), imgH.toDouble()),
        ui.Paint()..color = const ui.Color(0xFFFFFFFF),
      );
      canvas.scale(scale, scale);

      double y = margin;

      double drawText(
        String text, {
        double x = margin,
        double width = contentW,
        double fontSize = 20,
        bool bold = false,
        ui.Color color = const ui.Color(0xFF111111),
        ui.TextAlign align = ui.TextAlign.left,
        double gapAfter = 8,
      }) {
        final p = _buildParagraph(
          text,
          maxWidth: width,
          fontSize: fontSize,
          bold: bold,
          color: color,
          align: align,
        );
        canvas.drawParagraph(p, ui.Offset(x, y));
        y += p.height + gapAfter;
        return p.height;
      }

      if (isFirstPage) {
        drawText(
          'বিকশিত ভারত—রোজগার ও আজীবিকা মিশন (গ্রামীণ): VB-G RAM G',
          fontSize: 23,
          bold: true,
          align: ui.TextAlign.center,
          color: const ui.Color(0xFF8D2300),
          gapAfter: 4,
        );
        drawText(
          'কাজের চাহিদা জানানোর আবেদনপত্র (Form 4A)',
          fontSize: 21,
          bold: true,
          align: ui.TextAlign.center,
          gapAfter: 16,
        );

        drawText(
          'প্রাপক: প্রধান, $gpLabel',
          fontSize: 19,
          bold: true,
          gapAfter: 6,
        );
        drawText(
          'ব্লক: $blockLabel        জেলা: $districtLabel',
          fontSize: 19,
          bold: true,
          gapAfter: 12,
        );
        drawText(
          'বিষয়: VB-G RAM G প্রকল্পের অধীনে নিম্নলিখিত $totalRows জন শ্রমিকের কাজের চাহিদা নিবেদন।',
          fontSize: 19,
          bold: true,
          gapAfter: 8,
        );
        drawText(
          'কাজের বিবরণ/প্রস্তাবিত কাজের নাম: ${workName.trim().isEmpty ? batchName : workName.trim()}',
          fontSize: 18,
          gapAfter: 6,
        );
        drawText(
          'কাজের স্থান/গ্রাম: ${workLocation.trim().isEmpty ? "_______________________________________" : workLocation.trim()}    চাহিদাকৃত কাজ শুরুর সম্ভাব্য তারিখ: ${expectedStartDate.trim().isEmpty ? "______________" : expectedStartDate.trim()}',
          fontSize: 18,
          gapAfter: 12,
        );
        drawText(
          'মহাশয়/মহাশয়া,\nআমি নিম্নস্বাক্ষরকারী সুপারভাইজার, উপরোক্ত কাজের জন্য নীচে উল্লিখিত শ্রমিকদের কাজের চাহিদা তাঁদের সম্মতিক্রমে গ্রাম পঞ্চায়েতের নিকট পেশ করছি। প্রত্যেক শ্রমিকের বিবরণ ও স্বাক্ষর/টিপসই নীচে দেওয়া হল।',
          fontSize: 17.5,
          gapAfter: 14,
        );
      } else {
        drawText(
          'VB-G RAM G কাজের চাহিদার আবেদনপত্র (Form 4A) — $gpLabel (পৃষ্ঠা ${pageNum + 1})',
          fontSize: 17,
          bold: true,
          color: const ui.Color(0xFF444444),
          gapAfter: 12,
        );
      }

      // Table Geometry (4 columns: SL No, Job Card No, Name, Signature)
      final colWidths = <double>[95, 345, 390, contentW - (95 + 345 + 390)];
      const double headerH = 54;
      const double rowH = 44;

      // Reserve bottom space for footer declaration if remaining rows fit on this page
      const double footerReserve = 340;
      final availableForRowsWithFooter =
          (pageH - margin - footerReserve) - (y + headerH);
      final availableForRowsWithoutFooter =
          (pageH - margin - 50) - (y + headerH);

      final maxRowsWithFooter = (availableForRowsWithFooter / rowH).floor();
      final maxRowsWithoutFooter =
          (availableForRowsWithoutFooter / rowH).floor();

      final remainingRows = totalRows - rowCursor;
      final bool fitFooterOnThisPage = remainingRows <= maxRowsWithFooter;
      final int rowsThisPage = fitFooterOnThisPage
          ? remainingRows
          : (maxRowsWithoutFooter > 0 ? maxRowsWithoutFooter : 1);

      final borderPaint = ui.Paint()
        ..color = const ui.Color(0xFF333333)
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = 1.4;
      final headerFill = ui.Paint()..color = const ui.Color(0xFFFFF3E0);

      // Draw Table Header
      canvas.drawRect(
        ui.Rect.fromLTWH(margin, y, contentW, headerH),
        headerFill,
      );
      canvas.drawRect(
        ui.Rect.fromLTWH(margin, y, contentW, headerH),
        borderPaint,
      );

      final headers = [
        'ক্রমিক নং',
        'গ্রামীণ রোজগার গ্যারান্টি কার্ড নম্বর',
        'শ্রমিকের নাম',
        'শ্রমিকের স্বাক্ষর/টিপসই',
      ];

      double colX = margin;
      for (int c = 0; c < headers.length; c++) {
        if (c > 0) {
          canvas.drawLine(
            ui.Offset(colX, y),
            ui.Offset(colX, y + headerH),
            borderPaint,
          );
        }
        final hp = _buildParagraph(
          headers[c],
          maxWidth: colWidths[c] - 12,
          fontSize: 16.5,
          bold: true,
          align: ui.TextAlign.center,
        );
        canvas.drawParagraph(
          hp,
          ui.Offset(colX + 6, y + (headerH - hp.height) / 2),
        );
        colX += colWidths[c];
      }
      y += headerH;

      // Draw Table Rows
      for (int r = 0; r < rowsThisPage && rowCursor < totalRows; r++) {
        final item = selections[rowCursor];
        final sl = rowCursor + 1;
        rowCursor++;

        canvas.drawRect(
          ui.Rect.fromLTWH(margin, y, contentW, rowH),
          borderPaint,
        );

        final rowVals = [
          '$sl',
          item.jobCardNumber,
          item.name,
          '',
        ];

        double cx = margin;
        for (int c = 0; c < rowVals.length; c++) {
          if (c > 0) {
            canvas.drawLine(
              ui.Offset(cx, y),
              ui.Offset(cx, y + rowH),
              borderPaint,
            );
          }
          if (rowVals[c].isNotEmpty) {
            final rp = _buildParagraph(
              rowVals[c],
              maxWidth: colWidths[c] - 14,
              fontSize: 17,
              align: c == 0 ? ui.TextAlign.center : ui.TextAlign.left,
              maxLines: 1,
            );
            canvas.drawParagraph(
              rp,
              ui.Offset(cx + 7, y + (rowH - rp.height) / 2),
            );
          }
          cx += colWidths[c];
        }
        y += rowH;
      }

      if (fitFooterOnThisPage) {
        y += 20;
        drawText(
          'সুপারভাইজারের নাম: $supName        মোবাইল নম্বর: ${supervisorMobile.trim().isEmpty ? "______________________" : supervisorMobile.trim()}',
          fontSize: 17.5,
          bold: true,
          gapAfter: 6,
        );
        drawText(
          'ঠিকানা: ${supervisorAddress.trim().isEmpty ? "__________________________________________________________________________________" : supervisorAddress.trim()}',
          fontSize: 17.5,
          gapAfter: 10,
        );
        drawText(
          'ঘোষণা: উপরোক্ত শ্রমিকদের কাজের চাহিদা তাঁদের সম্মতিতে তাঁদের দেওয়া তথ্য অনুযায়ী লিপিবদ্ধ করা হয়েছে। প্রয়োজনীয় যাচাই সাপেক্ষে কাজ বরাদ্দের জন্য আবেদন জানাচ্ছি।',
          fontSize: 16.5,
          gapAfter: 20,
        );
        drawText(
          'তারিখ: $todayStr        স্থান: ${workLocation.trim().isEmpty ? gpLabel : workLocation.trim()}        সুপারভাইজারের স্বাক্ষর: ________________________',
          fontSize: 17.5,
          bold: true,
          gapAfter: 18,
        );

        // Office use box
        final boxTop = y;
        const double boxH = 92;
        canvas.drawRect(
          ui.Rect.fromLTWH(margin, boxTop, contentW, boxH),
          borderPaint,
        );
        y += 10;
        drawText(
          'গ্রাম পঞ্চায়েত অফিসের ব্যবহারের জন্য',
          x: margin + 12,
          width: contentW - 24,
          fontSize: 17,
          bold: true,
          gapAfter: 8,
        );
        drawText(
          'আবেদনপত্র গ্রহণের তারিখ: ______________   ডায়েরি/রিসিভ নম্বর: ______________   গ্রহণকারীর স্বাক্ষর: ______________',
          x: margin + 12,
          width: contentW - 24,
          fontSize: 16,
          gapAfter: 0,
        );
      }

      // Page number at bottom
      final footerP = _buildParagraph(
        'পৃষ্ঠা ${pageNum + 1}',
        maxWidth: contentW,
        fontSize: 14,
        color: const ui.Color(0xFF666666),
        align: ui.TextAlign.right,
      );
      canvas.drawParagraph(footerP, ui.Offset(margin, pageH - 42));

      final picture = recorder.endRecording();
      final img = await picture.toImage(imgW, imgH);
      final byteData = await img.toByteData(format: ui.ImageByteFormat.png);
      img.dispose();

      if (byteData != null) {
        final memImg = pw.MemoryImage(byteData.buffer.asUint8List());
        pdf.addPage(
          pw.Page(
            pageFormat: PdfPageFormat.a4,
            margin: pw.EdgeInsets.zero,
            build: (_) => pw.Image(memImg, fit: pw.BoxFit.fill),
          ),
        );
      }

      pageNum++;
      if (fitFooterOnThisPage) break;
    }

    final bytes = await pdf.save();
    final dateTag = DateFormat('yyyy-MM-dd').format(DateTime.now());
    final cleanPrefix =
        filePrefix.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    return saveFileBytes(
      bytes: bytes,
      fileName: '${cleanPrefix}_Form4A_$dateTag.pdf',
      mimeType: 'application/pdf',
    );
  }

  Future<ui.Image?> _decodeUiImage(Uint8List bytes) async {
    try {
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      codec.dispose();
      return frame.image;
    } catch (_) {
      return null;
    }
  }

  Future<SavedFileResult> generateSchemeEntryPdf({
    required PanchayatModel panchayat,
    required SchemeEntryModel entry,
    required List<SchemePhotoItem> photos,
    required bool includeOfficeFields,
    required String filePrefix,
  }) async {
    await _ensureFontsLoaded();

    const double scale = 2.0;
    const int pageW = 1240;
    const int pageH = 1754;
    const int imgW = 2480;
    const int imgH = 3508;
    const double margin = 64;
    const double contentW = pageW - margin * 2;

    final pdf = pw.Document();
    final dateStr = DateFormat('dd/MM/yyyy, hh:mm a').format(DateTime.now());

    // Build key-value rows respecting role visibility (hide Col L `toFlag` and Q-AN for regular users)
    final rows = <List<String>>[
      ['District Name', entry.districtName],
      ['Block Name', entry.blockName],
      ['GP Name', entry.gpName],
      ['Sansad No.', entry.sansadNo],
      ['Scheme Serial No.', entry.schemeSerialNo],
      ['Scheme Name', entry.schemeName],
      ['Priority Sl. No.', entry.prioritySlNo],
      ['Village / Mouza Name', entry.locationVillage],
      ['At Flag / From Flag', '${entry.atFlag} / ${entry.fromFlag}'],
      ['Start Location', entry.startLocation],
      if (includeOfficeFields) ['To Flag (Col L)', entry.toFlag],
      ['End Location', entry.endLocation],
      [
        'JL No. / Khatian / Plot',
        '${entry.jlNo} / ${entry.khatianNo} / ${entry.plotNo}'
      ],
      [
        'Existing (L x W x H) M',
        '${entry.existingLength} x ${entry.existingWidth} x ${entry.existingHeight}'
      ],
      [
        'Proposed (L x W x H) M',
        '${entry.proposedLength} x ${entry.proposedWidth} x ${entry.proposedHeight}'
      ],
      if (includeOfficeFields) ...[
        ['IBS / Community', entry.ibsCommunity],
        [
          'IBS JC No. / Holder Name',
          '${entry.ibsJobCardNo} / ${entry.ibsHolderName}'
        ],
        ['Master Category', entry.masterCategory],
        ['Sub Category', entry.subCategory],
        ['Work (318)', entry.workName],
        [
          'Convergence (Y/N / Dept / Amt)',
          '${entry.isConvergence} / ${entry.convergenceDept} / ${entry.convergenceAmount}'
        ],
        [
          'Est. PD / Wage / Mat / Total',
          '${entry.estimatedPd} PD | Wage: ${entry.estimatedWage}L | Mat: ${entry.estimatedMaterialCost}L | Total: ${entry.totalSchemeCost}L'
        ],
        ['Output / Asset Created', entry.outputGenerated],
        ['Inspected By', entry.inspectedBy],
        ['Verified By Engineer', entry.verifiedBy],
        [
          'Tangible / Families / Govt Land / Litigation',
          '${entry.tangibleVisibleAsset} / ${entry.livelihoodFamilies} / ${entry.isGovtLand} / ${entry.anyLitigation}'
        ],
      ],
    ];

    // Page 1: Scheme Details Table
    {
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(
        recorder,
        ui.Rect.fromLTWH(0, 0, imgW.toDouble(), imgH.toDouble()),
      );
      canvas.drawRect(
        ui.Rect.fromLTWH(0, 0, imgW.toDouble(), imgH.toDouble()),
        ui.Paint()..color = const ui.Color(0xFFFFFFFF),
      );
      canvas.scale(scale, scale);

      double y = margin;
      final headerP = _buildParagraph(
        'VB-G RAM G Scheme Entry Report',
        maxWidth: contentW,
        fontSize: 24,
        bold: true,
        color: const ui.Color(0xFFBF360C),
        align: ui.TextAlign.center,
      );
      canvas.drawParagraph(headerP, ui.Offset(margin, y));
      y += headerP.height + 6;

      final subP = _buildParagraph(
        '${panchayat.name} (${panchayat.code}) • Submitted by: ${entry.submittedByName} (${entry.submittedByUserId}) • Date: $dateStr',
        maxWidth: contentW,
        fontSize: 16,
        color: const ui.Color(0xFF444444),
        align: ui.TextAlign.center,
      );
      canvas.drawParagraph(subP, ui.Offset(margin, y));
      y += subP.height + 18;

      final borderPaint = ui.Paint()
        ..color = const ui.Color(0xFF444444)
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = 1.2;
      final labelFill = ui.Paint()..color = const ui.Color(0xFFFFF8F2);

      const double col1W = 360;
      const double col2W = contentW - col1W;

      for (final row in rows) {
        final p1 = _buildParagraph(
          row[0],
          maxWidth: col1W - 16,
          fontSize: 15.5,
          bold: true,
        );
        final p2 = _buildParagraph(
          row[1].trim().isEmpty ? '-' : row[1].trim(),
          maxWidth: col2W - 16,
          fontSize: 15.5,
        );
        final rowH = (p1.height > p2.height ? p1.height : p2.height) + 16;

        if (y + rowH > pageH - margin) break;

        canvas.drawRect(ui.Rect.fromLTWH(margin, y, col1W, rowH), labelFill);
        canvas.drawRect(
            ui.Rect.fromLTWH(margin, y, contentW, rowH), borderPaint);
        canvas.drawLine(
          ui.Offset(margin + col1W, y),
          ui.Offset(margin + col1W, y + rowH),
          borderPaint,
        );
        canvas.drawParagraph(p1, ui.Offset(margin + 8, y + 8));
        canvas.drawParagraph(p2, ui.Offset(margin + col1W + 8, y + 8));
        y += rowH;
      }

      final picture = recorder.endRecording();
      final img = await picture.toImage(imgW, imgH);
      final byteData = await img.toByteData(format: ui.ImageByteFormat.png);
      img.dispose();

      if (byteData != null) {
        final memImg = pw.MemoryImage(byteData.buffer.asUint8List());
        pdf.addPage(
          pw.Page(
            pageFormat: PdfPageFormat.a4,
            margin: pw.EdgeInsets.zero,
            build: (_) => pw.Image(memImg, fit: pw.BoxFit.fill),
          ),
        );
      }
    }

    // Page 2: Geotagged Photos (1 to 4)
    if (photos.isNotEmpty) {
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(
        recorder,
        ui.Rect.fromLTWH(0, 0, imgW.toDouble(), imgH.toDouble()),
      );
      canvas.drawRect(
        ui.Rect.fromLTWH(0, 0, imgW.toDouble(), imgH.toDouble()),
        ui.Paint()..color = const ui.Color(0xFFFFFFFF),
      );
      canvas.scale(scale, scale);

      double y = margin;
      final pTitle = _buildParagraph(
        'Worksite Geotagged Photos (${photos.length}) — ${entry.schemeName}',
        maxWidth: contentW,
        fontSize: 21,
        bold: true,
        color: const ui.Color(0xFFBF360C),
      );
      canvas.drawParagraph(pTitle, ui.Offset(margin, y));
      y += pTitle.height + 20;

      const double gap = 24;
      final double cardW = (contentW - gap) / 2;
      const double cardH = 660;
      const double imgBoxH = 560;

      final boxBorder = ui.Paint()
        ..color = const ui.Color(0xFFCCCCCC)
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = 1.5;

      for (int i = 0; i < photos.length && i < 4; i++) {
        final col = i % 2;
        final row = i ~/ 2;
        final bx = margin + col * (cardW + gap);
        final by = y + row * (cardH + gap);

        canvas.drawRect(ui.Rect.fromLTWH(bx, by, cardW, cardH), boxBorder);

        final photo = photos[i];
        if (photo.base64Jpg.isNotEmpty) {
          final bytes = base64Decode(photo.base64Jpg);
          final uiImg = await _decodeUiImage(bytes);
          if (uiImg != null) {
            final srcW = uiImg.width.toDouble();
            final srcH = uiImg.height.toDouble();
            final dstW = cardW - 16;
            const dstH = imgBoxH - 16;
            final ratio =
                (dstW / srcW < dstH / srcH) ? dstW / srcW : dstH / srcH;
            final drawW = srcW * ratio;
            final drawH = srcH * ratio;
            final dx = bx + 8 + (dstW - drawW) / 2;
            final dy = by + 8 + (dstH - drawH) / 2;
            canvas.drawImageRect(
              uiImg,
              ui.Rect.fromLTWH(0, 0, srcW, srcH),
              ui.Rect.fromLTWH(dx, dy, drawW, drawH),
              ui.Paint(),
            );
            uiImg.dispose();
          }
        }

        final caption = _buildParagraph(
          'Photo ${i + 1}\nLat: ${photo.lat.isEmpty ? "-" : photo.lat}   |   Long: ${photo.lng.isEmpty ? "-" : photo.lng}',
          maxWidth: cardW - 16,
          fontSize: 16,
          bold: true,
        );
        canvas.drawParagraph(caption, ui.Offset(bx + 8, by + imgBoxH + 10));
      }

      final picture = recorder.endRecording();
      final img = await picture.toImage(imgW, imgH);
      final byteData = await img.toByteData(format: ui.ImageByteFormat.png);
      img.dispose();

      if (byteData != null) {
        final memImg = pw.MemoryImage(byteData.buffer.asUint8List());
        pdf.addPage(
          pw.Page(
            pageFormat: PdfPageFormat.a4,
            margin: pw.EdgeInsets.zero,
            build: (_) => pw.Image(memImg, fit: pw.BoxFit.fill),
          ),
        );
      }
    }

    final bytes = await pdf.save();
    final dateTag = DateFormat('yyyy-MM-dd').format(DateTime.now());
    final cleanPrefix =
        filePrefix.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    return saveFileBytes(
      bytes: bytes,
      fileName: '${cleanPrefix}_Scheme_$dateTag.pdf',
      mimeType: 'application/pdf',
    );
  }

  Future<SavedFileResult> generateAllSchemesTablePdf({
    required PanchayatModel panchayat,
    required UserModel user,
    required List<SchemeEntryModel> entries,
    required bool includeOfficeFields,
    required String filePrefix,
  }) async {
    await _ensureFontsLoaded();

    // Landscape A4 at 300 DPI => 3508 x 2480 px (logical 1754 x 1240 at 2x)
    const double scale = 2.0;
    const int pageW = 1754;
    const int pageH = 1240;
    const int imgW = 3508;
    const int imgH = 2480;
    const double margin = 52;
    const double contentW = pageW - margin * 2;

    final pdf = pw.Document();
    final dateStr = DateFormat('dd/MM/yyyy, hh:mm a').format(DateTime.now());

    final headers = <String>[
      'SL',
      'Sansad',
      'Sl / Priority',
      'Scheme Name',
      'Village / Mouza',
      'Start -> End Location',
      'JL / Khatian / Plot',
      'Existing (L×W×H)',
      'Proposed (L×W×H)',
      'Lat / Long',
      if (includeOfficeFields) 'Work (Q–AN) & Cost',
    ];

    final colWidths = includeOfficeFields
        ? <double>[48, 76, 90, 290, 150, 200, 145, 130, 130, 175, 216]
        : <double>[52, 85, 100, 355, 180, 240, 165, 145, 145, 183];

    String joinDims(String l, String w, String h) {
      if (l.isEmpty && w.isEmpty && h.isEmpty) return '-';
      return '${l.isEmpty ? "-" : l} × ${w.isEmpty ? "-" : w} × ${h.isEmpty ? "-" : h}';
    }

    String joinCoords(SchemeEntryModel e) {
      final pts = <String>[];
      if (e.lat1.isNotEmpty || e.long1.isNotEmpty) {
        pts.add('1: ${e.lat1}, ${e.long1}');
      }
      if (e.lat2.isNotEmpty || e.long2.isNotEmpty) {
        pts.add('2: ${e.lat2}, ${e.long2}');
      }
      if (e.lat3.isNotEmpty || e.long3.isNotEmpty) {
        pts.add('3: ${e.lat3}, ${e.long3}');
      }
      if (e.lat4.isNotEmpty || e.long4.isNotEmpty) {
        pts.add('4: ${e.lat4}, ${e.long4}');
      }
      return pts.isEmpty ? '-' : pts.join('\n');
    }

    final tableRows = <List<String>>[
      for (int i = 0; i < entries.length; i++)
        [
          '${i + 1}',
          entries[i].sansadNo.isEmpty ? '-' : entries[i].sansadNo,
          '${entries[i].schemeSerialNo.isEmpty ? "-" : entries[i].schemeSerialNo} / ${entries[i].prioritySlNo.isEmpty ? "-" : entries[i].prioritySlNo}',
          entries[i].schemeName,
          entries[i].locationVillage.isEmpty ? '-' : entries[i].locationVillage,
          '${entries[i].startLocation.isEmpty ? "-" : entries[i].startLocation} -> ${entries[i].endLocation.isEmpty ? "-" : entries[i].endLocation}',
          '${entries[i].jlNo.isEmpty ? "-" : entries[i].jlNo} / ${entries[i].khatianNo.isEmpty ? "-" : entries[i].khatianNo} / ${entries[i].plotNo.isEmpty ? "-" : entries[i].plotNo}',
          joinDims(entries[i].existingLength, entries[i].existingWidth,
              entries[i].existingHeight),
          joinDims(entries[i].proposedLength, entries[i].proposedWidth,
              entries[i].proposedHeight),
          joinCoords(entries[i]),
          if (includeOfficeFields)
            '${entries[i].ibsCommunity.isEmpty ? "-" : entries[i].ibsCommunity} | ${entries[i].workName.isEmpty ? "-" : entries[i].workName}\nCost: ${entries[i].totalSchemeCost}L',
        ],
    ];

    int rowIndex = 0;
    int pageNum = 0;

    while (rowIndex < tableRows.length || pageNum == 0) {
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(
        recorder,
        ui.Rect.fromLTWH(0, 0, imgW.toDouble(), imgH.toDouble()),
      );
      canvas.drawRect(
        ui.Rect.fromLTWH(0, 0, imgW.toDouble(), imgH.toDouble()),
        ui.Paint()..color = const ui.Color(0xFFFFFFFF),
      );
      canvas.scale(scale, scale);

      double y = margin;

      final titleP = _buildParagraph(
        'VB-G RAM G Scheme Entry List — ${panchayat.name} (${panchayat.code})',
        maxWidth: contentW,
        fontSize: 22,
        bold: true,
        color: const ui.Color(0xFFBF360C),
      );
      canvas.drawParagraph(titleP, ui.Offset(margin, y));
      y += titleP.height + 4;

      final subP = _buildParagraph(
        'District: ${panchayat.district.isEmpty ? "-" : panchayat.district} • Block: ${panchayat.block.isEmpty ? "-" : panchayat.block} • Generated by: ${user.userName} (${user.userId}) • Total Schemes: ${entries.length} • Date: $dateStr',
        maxWidth: contentW,
        fontSize: 15,
        color: const ui.Color(0xFF444444),
      );
      canvas.drawParagraph(subP, ui.Offset(margin, y));
      y += subP.height + 14;

      final borderPaint = ui.Paint()
        ..color = const ui.Color(0xFF333333)
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = 1.2;
      final headerFill = ui.Paint()..color = const ui.Color(0xFFFFF3E0);

      // Draw Table Header
      const double headerH = 50;
      canvas.drawRect(
          ui.Rect.fromLTWH(margin, y, contentW, headerH), headerFill);
      canvas.drawRect(
          ui.Rect.fromLTWH(margin, y, contentW, headerH), borderPaint);

      double hx = margin;
      for (int c = 0; c < headers.length; c++) {
        if (c > 0) {
          canvas.drawLine(
              ui.Offset(hx, y), ui.Offset(hx, y + headerH), borderPaint);
        }
        final hp = _buildParagraph(
          headers[c],
          maxWidth: colWidths[c] - 10,
          fontSize: 14.5,
          bold: true,
          align: ui.TextAlign.center,
        );
        canvas.drawParagraph(
            hp, ui.Offset(hx + 5, y + (headerH - hp.height) / 2));
        hx += colWidths[c];
      }
      y += headerH;

      // Draw rows while fitting on page
      while (rowIndex < tableRows.length) {
        final row = tableRows[rowIndex];
        final paras = <ui.Paragraph>[];
        double maxH = 30;

        for (int c = 0; c < row.length; c++) {
          final p = _buildParagraph(
            row[c],
            maxWidth: colWidths[c] - 12,
            fontSize: 14,
            align: c == 0 ? ui.TextAlign.center : ui.TextAlign.left,
          );
          paras.add(p);
          if (p.height + 14 > maxH) maxH = p.height + 14;
        }

        if (y + maxH > pageH - margin - 28) {
          break;
        }

        canvas.drawRect(
            ui.Rect.fromLTWH(margin, y, contentW, maxH), borderPaint);
        double rx = margin;
        for (int c = 0; c < row.length; c++) {
          if (c > 0) {
            canvas.drawLine(
                ui.Offset(rx, y), ui.Offset(rx, y + maxH), borderPaint);
          }
          canvas.drawParagraph(
              paras[c], ui.Offset(rx + 6, y + (maxH - paras[c].height) / 2));
          rx += colWidths[c];
        }
        y += maxH;
        rowIndex++;
      }

      final pageP = _buildParagraph(
        'Page ${pageNum + 1}',
        maxWidth: contentW,
        fontSize: 13,
        color: const ui.Color(0xFF666666),
        align: ui.TextAlign.right,
      );
      canvas.drawParagraph(pageP, ui.Offset(margin, pageH - 34));

      final picture = recorder.endRecording();
      final img = await picture.toImage(imgW, imgH);
      final byteData = await img.toByteData(format: ui.ImageByteFormat.png);
      img.dispose();

      if (byteData != null) {
        final memImg = pw.MemoryImage(byteData.buffer.asUint8List());
        pdf.addPage(
          pw.Page(
            pageFormat: PdfPageFormat.a4.landscape,
            margin: pw.EdgeInsets.zero,
            build: (_) => pw.Image(memImg, fit: pw.BoxFit.fill),
          ),
        );
      }

      pageNum++;
      if (rowIndex >= tableRows.length) break;
    }

    final bytes = await pdf.save();
    final dateTag = DateFormat('yyyy-MM-dd').format(DateTime.now());
    final cleanPrefix =
        filePrefix.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    return saveFileBytes(
      bytes: bytes,
      fileName: '${cleanPrefix}_Schemes_List_$dateTag.pdf',
      mimeType: 'application/pdf',
    );
  }
}
