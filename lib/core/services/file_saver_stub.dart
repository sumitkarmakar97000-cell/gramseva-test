import 'dart:typed_data';

class SavedFileResult {
  final String? path;
  final String fileName;
  final bool isWebDownload;

  const SavedFileResult({
    this.path,
    required this.fileName,
    required this.isWebDownload,
  });
}

Future<Uint8List?> readFileBytesFromPath(String? path) async {
  return null;
}

Future<SavedFileResult> saveFileBytes({
  required List<int> bytes,
  required String fileName,
  String mimeType = 'application/octet-stream',
}) async {
  throw UnsupportedError('Platform not supported for saving files');
}

Future<void> openSavedFile(String path) async {}

Future<void> shareSavedFile(String path, {String? text}) async {}
