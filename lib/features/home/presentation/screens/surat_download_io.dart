import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

/// Simpan bytes PDF ke folder Downloads di app dir. Mengembalikan path file atau null.
Future<String?> saveSuratPdfToAppDir(Uint8List bytes, String filename) async {
  final dir = await getApplicationDocumentsDirectory();
  final subdir = Directory('${dir.path}/Downloads');
  if (!await subdir.exists()) await subdir.create(recursive: true);
  final file = File('${subdir.path}/$filename');
  await file.writeAsBytes(bytes);
  return file.path;
}
