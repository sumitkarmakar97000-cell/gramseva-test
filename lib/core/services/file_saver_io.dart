import 'dart:io';
import 'dart:typed_data';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'file_saver_stub.dart';
export 'file_saver_stub.dart' show SavedFileResult;

Future<Uint8List?> readFileBytesFromPath(String? path) async {
  if (path == null || path.isEmpty) return null;
  return File(path).readAsBytes();
}

Future<SavedFileResult> saveFileBytes({
  required List<int> bytes,
  required String fileName,
  String mimeType = 'application/octet-stream',
}) async {
  Directory directory;
  if (Platform.isAndroid) {
    final downloadDir = Directory('/storage/emulated/0/Download');
    if (await downloadDir.exists()) {
      directory = downloadDir;
    } else {
      directory = await getApplicationDocumentsDirectory();
    }
  } else {
    directory = await getApplicationDocumentsDirectory();
  }

  final filePath = '${directory.path}/$fileName';
  final file = File(filePath);
  await file.writeAsBytes(bytes, flush: true);

  return SavedFileResult(
    path: filePath,
    fileName: fileName,
    isWebDownload: false,
  );
}

Future<void> openSavedFile(String path) async {
  await OpenFilex.open(path);
}

Future<void> shareSavedFile(String path, {String? text}) async {
  await Share.shareXFiles([XFile(path)], text: text);
}
