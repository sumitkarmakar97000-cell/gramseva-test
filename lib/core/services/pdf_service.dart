import 'dart:ui' as ui;
import 'package:flutter/services.dart' show FontLoader, rootBundle;
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import '../models/panchayat_model.dart';
import '../models/selection_model.dart';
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

    // A4 at 150 DPI => 1240 x 1754 px
    const int pageW = 1240;
    const int pageH = 1754;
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
        ui.Rect.fromLTWH(0, 0, pageW.toDouble(), pageH.toDouble()),
      );

      // White page background
      canvas.drawRect(
        ui.Rect.fromLTWH(0, 0, pageW.toDouble(), pageH.toDouble()),
        ui.Paint()..color = const ui.Color(0xFFFFFFFF),
      );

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
      final img = await picture.toImage(pageW, pageH);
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
}
