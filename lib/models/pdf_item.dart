import 'dart:convert';
import 'dart:io';

class PdfItem {
  final String path;
  final String name;
  final int sizeBytes;
  final DateTime modified;

  const PdfItem({
    required this.path,
    required this.name,
    this.sizeBytes = 0,
    required this.modified,
  });

  factory PdfItem.fromFileSync(File file, {String? name}) {
    final stat = file.statSync();
    return PdfItem(
      path: file.path,
      name: name ?? _baseName(file.path),
      sizeBytes: stat.size,
      modified: stat.modified,
    );
  }

  static Future<PdfItem> fromFile(File file, {String? name}) async {
    final stat = await file.stat();
    return PdfItem(
      path: file.path,
      name: name ?? _baseName(file.path),
      sizeBytes: stat.size,
      modified: stat.modified,
    );
  }

  static String _baseName(String path) {
    final normalized = path.replaceAll('\\', '/');
    final slash = normalized.lastIndexOf('/');
    return slash == -1 ? normalized : normalized.substring(slash + 1);
  }

  Map<String, dynamic> toJson() => {
        'path': path,
        'name': name,
        'sizeBytes': sizeBytes,
        'modified': modified.toIso8601String(),
      };

  factory PdfItem.fromJson(Map<String, dynamic> json) {
    return PdfItem(
      path: json['path'] as String? ?? '',
      name: json['name'] as String? ?? '',
      sizeBytes: (json['sizeBytes'] as num?)?.toInt() ?? 0,
      modified: DateTime.tryParse(json['modified'] as String? ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
    );
  }

  String encode() => jsonEncode(toJson());

  factory PdfItem.decode(String source) {
    try {
      return PdfItem.fromJson(jsonDecode(source) as Map<String, dynamic>);
    } catch (_) {
      return PdfItem(path: '', name: '', modified: _epoch);
    }
  }

  static final DateTime _epoch = DateTime.fromMillisecondsSinceEpoch(0);

  bool get isEmpty => path.isEmpty;
}
