// ignore: avoid_web_libraries_in_flutter
import 'dart:html' as html;
import 'dart:typed_data';
import 'file_saver_stub.dart';
export 'file_saver_stub.dart' show SavedFileResult;

Future<Uint8List?> readFileBytesFromPath(String? path) async {
  return null;
}

Future<SavedFileResult> saveFileBytes({
  required List<int> bytes,
  required String fileName,
  String mimeType = 'application/octet-stream',
}) async {
  final blob = html.Blob([Uint8List.fromList(bytes)], mimeType);
  final url = html.Url.createObjectUrlFromBlob(blob);
  final anchor = html.AnchorElement(href: url)
    ..setAttribute('download', fileName)
    ..style.display = 'none';
  html.document.body?.append(anchor);
  anchor.click();
  anchor.remove();
  html.Url.revokeObjectUrl(url);

  return SavedFileResult(
    path: null,
    fileName: fileName,
    isWebDownload: true,
  );
}

Future<void> openSavedFile(String path) async {}

Future<void> shareSavedFile(String path, {String? text}) async {}
