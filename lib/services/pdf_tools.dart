import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show Offset, Rect, Size;

import 'package:image/image.dart' as img;
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

import '../models/pdf_item.dart';
import 'scan_service.dart';

class PdfBuildException implements Exception {
  final String message;
  const PdfBuildException(this.message);

  @override
  String toString() => message;
}

class PdfBuildResult {
  final File file;
  final int pages;
  final int skipped;

  const PdfBuildResult({
    required this.file,
    required this.pages,
    required this.skipped,
  });
}

typedef ProgressCallback = void Function(int done, int total);

class PdfTools {
  PdfTools._();

  static Future<Directory> outputDirectory() async {
    final base = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(base.path, 'PDF Studio'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  static String _timestamped(String prefix) {
    final stamp = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
    return '${prefix}_$stamp.pdf';
  }

  static Future<Uint8List?> _normalizeImageBytes(String imagePath) async {
    try {
      final bytes = await File(imagePath).readAsBytes();
      final decoded = img.decodeImage(bytes);
      if (decoded == null) {
        final lower = imagePath.toLowerCase();
        if (lower.endsWith('.jpg') ||
            lower.endsWith('.jpeg') ||
            lower.endsWith('.png')) {
          return bytes;
        }
        return null;
      }
      final oriented = img.bakeOrientation(decoded);
      const maxDim = 2400;
      final resized = (oriented.width > maxDim || oriented.height > maxDim)
          ? img.copyResize(
              oriented,
              width: oriented.width >= oriented.height ? maxDim : null,
              height: oriented.height > oriented.width ? maxDim : null,
              interpolation: img.Interpolation.average,
            )
          : oriented;
      return Uint8List.fromList(img.encodeJpg(resized, quality: 90));
    } catch (_) {
      return null;
    }
  }
  static Future<String> _resolveOutputPath(
    String? outputPath,
    String prefix,
  ) async {
    if (outputPath != null && outputPath.isNotEmpty) {
      return outputPath;
    }
    final dir = await outputDirectory();
    return p.join(dir.path, _timestamped(prefix));
  }

  static Future<PdfBuildResult> imagesToPdf(
    List<String> imagePaths, {
    String? outputPath,
    ProgressCallback? onProgress,
  }) async {
    if (imagePaths.isEmpty) {
      throw const PdfBuildException('No images selected.');
    }

    final doc = pw.Document();
    var pages = 0;
    var skipped = 0;

    for (var i = 0; i < imagePaths.length; i++) {
      try {
        final bytes = await _normalizeImageBytes(imagePaths[i]);
        if (bytes == null) {
          skipped++;
          onProgress?.call(i + 1, imagePaths.length);
          continue;
        }
        final image = pw.MemoryImage(bytes);
        final width = image.width ?? 0;
        final height = image.height ?? 0;
        final landscape = width >= height;
        final format =
            landscape ? PdfPageFormat.a4.landscape : PdfPageFormat.a4;
        doc.addPage(
          pw.Page(
            pageFormat: format,
            margin: pw.EdgeInsets.zero,
            build: (_) => pw.Center(
              child: pw.Image(image, fit: pw.BoxFit.contain),
            ),
          ),
        );
        pages++;
      } catch (_) {
        skipped++;
      }
      onProgress?.call(i + 1, imagePaths.length);
    }

    if (pages == 0) {
      throw const PdfBuildException(
        'None of the selected images could be read. Try JPG or PNG files.',
      );
    }

    final path = await _resolveOutputPath(outputPath, 'Images');
    final file = File(path);
    await file.writeAsBytes(await doc.save(), flush: true);
    return PdfBuildResult(file: file, pages: pages, skipped: skipped);
  }

  static Future<PdfBuildResult> folderImagesToPdf(
    String folderPath, {
    String? outputPath,
    bool recursive = false,
    ProgressCallback? onProgress,
  }) async {
    final images = await ScanService.scanImages(
      folderPath,
      recursive: recursive,
    );
    if (images.isEmpty) {
      throw const PdfBuildException(
        'No supported images were found in that folder.',
      );
    }
    return imagesToPdf(
      images,
      outputPath: outputPath,
      onProgress: onProgress,
    );
  }

  static Future<PdfBuildResult> mergePdfs(
    List<String> pdfPaths, {
    String? outputPath,
    ProgressCallback? onProgress,
  }) async {
    if (pdfPaths.isEmpty) {
      throw const PdfBuildException('No PDF files selected.');
    }

    final out = sf.PdfDocument();
    sf.PdfSection? section;
    var pages = 0;
    var skipped = 0;

    try {
      for (var i = 0; i < pdfPaths.length; i++) {
        sf.PdfDocument? source;
        try {
          source = sf.PdfDocument(
            inputBytes: await File(pdfPaths[i]).readAsBytes(),
          );
          for (var index = 0; index < source.pages.count; index++) {
            final template = source.pages[index].createTemplate();
            final sf.PdfSection current;
            if (section == null ||
                section.pageSettings.size != template.size) {
              final created = out.sections!.add();
              created.pageSettings.size = template.size;
              created.pageSettings.margins.all = 0;
              section = created;
              current = created;
            } else {
              current = section;
            }
            current.pages
                .add()
                .graphics
                .drawPdfTemplate(template, const Offset(0, 0), template.size);
            pages++;
          }
        } catch (_) {
          skipped++;
        } finally {
          source?.dispose();
        }
        onProgress?.call(i + 1, pdfPaths.length);
      }

      if (pages == 0) {
        throw const PdfBuildException(
          'No pages could be imported. Some PDFs may be password protected.',
        );
      }

      final path = await _resolveOutputPath(outputPath, 'Merged');
      final file = File(path);
      await file.writeAsBytes(out.saveSync(), flush: true);
      return PdfBuildResult(file: file, pages: pages, skipped: skipped);
    } finally {
      out.dispose();
    }
  }

  static Future<int> pageCount(String path) async {
    final doc = sf.PdfDocument(inputBytes: await File(path).readAsBytes());
    try {
      return doc.pages.count;
    } finally {
      doc.dispose();
    }
  }

  static Future<File> deletePages(
    String path,
    Set<int> pageIndexes, {
    String? outputPath,
  }) async {
    if (pageIndexes.isEmpty) {
      throw const PdfBuildException('Select at least one page to delete.');
    }
    final doc = sf.PdfDocument(inputBytes: await File(path).readAsBytes());
    try {
      if (pageIndexes.length >= doc.pages.count) {
        throw const PdfBuildException('A PDF must keep at least one page.');
      }
      final sorted = pageIndexes.toList()..sort((a, b) => b.compareTo(a));
      for (final index in sorted) {
        if (index >= 0 && index < doc.pages.count) {
          doc.pages.removeAt(index);
        }
      }
      final file = File(outputPath ?? path);
      await file.writeAsBytes(doc.saveSync(), flush: true);
      return file;
    } finally {
      doc.dispose();
    }
  }

  static Future<File> rotatePages(
    String path,
    Set<int> pageIndexes, {
    String? outputPath,
    bool clockwise = true,
  }) async {
    final doc = sf.PdfDocument(inputBytes: await File(path).readAsBytes());
    try {
      final targets = pageIndexes.isEmpty
          ? List<int>.generate(doc.pages.count, (index) => index)
          : pageIndexes.toList();
      for (final index in targets) {
        if (index < 0 || index >= doc.pages.count) continue;
        doc.pages[index].rotation =
            _nextRotation(doc.pages[index].rotation, clockwise);
      }
      final file = File(outputPath ?? path);
      await file.writeAsBytes(doc.saveSync(), flush: true);
      return file;
    } finally {
      doc.dispose();
    }
  }

  static Future<File> extractPages(
    String path,
    Set<int> pageIndexes, {
    String? outputPath,
  }) async {
    if (pageIndexes.isEmpty) {
      throw const PdfBuildException('Select at least one page to extract.');
    }
    final source = sf.PdfDocument(inputBytes: await File(path).readAsBytes());
    final out = sf.PdfDocument();
    sf.PdfSection? section;
    try {
      final order = pageIndexes.toList()..sort();
      for (final index in order) {
        if (index < 0 || index >= source.pages.count) continue;
        final template = source.pages[index].createTemplate();
        final sf.PdfSection current;
        if (section == null || section.pageSettings.size != template.size) {
          final created = out.sections!.add();
          created.pageSettings.size = template.size;
          created.pageSettings.margins.all = 0;
          section = created;
          current = created;
        } else {
          current = section;
        }
        current.pages
            .add()
            .graphics
            .drawPdfTemplate(template, const Offset(0, 0), template.size);
      }
      final target = await _resolveOutputPath(outputPath, 'Extract');
      final file = File(target);
      await file.writeAsBytes(out.saveSync(), flush: true);
      return file;
    } finally {
      out.dispose();
      source.dispose();
    }
  }

  static Future<File> insertImages(
    String path,
    List<String> imagePaths, {
    int? insertAt,
    String? outputPath,
  }) async {
    if (imagePaths.isEmpty) {
      throw const PdfBuildException('No images selected.');
    }

    final doc = sf.PdfDocument(inputBytes: await File(path).readAsBytes());
    try {
      var added = 0;
      final baseCount = doc.pages.count;
      final target = (insertAt ?? baseCount).clamp(0, baseCount);

      // Append image pages as new sections at the end, then reorder to target.
      final newIndexes = <int>[];
      for (final imagePath in imagePaths) {
        try {
          final bytes = await _normalizeImageBytes(imagePath);
          if (bytes == null) continue;
          final image = sf.PdfBitmap(bytes);
          final landscape = image.width >= image.height;
          const a4w = 595.0; // A4 points (72 dpi)
          const a4h = 842.0;
          final pageW = landscape ? a4h : a4w;
          final pageH = landscape ? a4w : a4h;
          final section = doc.sections!.add();
          section.pageSettings.size = Size(pageW, pageH);
          section.pageSettings.margins.all = 0;
          final page = section.pages.add();
          final pageSize = page.getClientSize();
          final imageSize = Size(image.width.toDouble(), image.height.toDouble());
          final scale = (pageSize.width / imageSize.width) <
                  (pageSize.height / imageSize.height)
              ? (pageSize.width / imageSize.width)
              : (pageSize.height / imageSize.height);
          final w = imageSize.width * scale;
          final h = imageSize.height * scale;
          final dx = (pageSize.width - w) / 2;
          final dy = (pageSize.height - h) / 2;
          page.graphics.drawImage(image, Rect.fromLTWH(dx, dy, w, h));
          newIndexes.add(baseCount + added);
          added++;
        } catch (_) {
          // Skip unreadable images.
        }
      }

      if (added == 0) {
        throw const PdfBuildException(
          'None of the selected images could be read or converted.',
        );
      }

      // Rebuild to place inserted pages at the requested position.
      final order = <int>[
        for (var i = 0; i < target; i++) i,
        ...newIndexes,
        for (var i = target; i < baseCount; i++) i,
      ];
      final rebuilt = _rebuildDocument(doc, order);
      try {
        final file = File(outputPath ?? path);
        await file.writeAsBytes(rebuilt.saveSync(), flush: true);
        return file;
      } finally {
        rebuilt.dispose();
      }
    } finally {
      doc.dispose();
    }
  }

  static sf.PdfDocument _rebuildDocument(
    sf.PdfDocument source,
    List<int> order,
  ) {
    final out = sf.PdfDocument();
    sf.PdfSection? section;
    for (final index in order) {
      if (index < 0 || index >= source.pages.count) continue;
      final template = source.pages[index].createTemplate();
      final sf.PdfSection current;
      if (section == null || section.pageSettings.size != template.size) {
        final created = out.sections!.add();
        created.pageSettings.size = template.size;
        created.pageSettings.margins.all = 0;
        section = created;
        current = created;
      } else {
        current = section;
      }
      current.pages
          .add()
          .graphics
          .drawPdfTemplate(template, const Offset(0, 0), template.size);
    }
    return out;
  }

  static Future<File> reorderPages(
    String path,
    List<int> newOrder, {
    String? outputPath,
  }) async {
    final source = sf.PdfDocument(inputBytes: await File(path).readAsBytes());
    final out = sf.PdfDocument();
    sf.PdfSection? section;
    try {
      if (newOrder.length != source.pages.count) {
        throw const PdfBuildException('Page order is incomplete.');
      }
      final seen = <int>{};
      for (final index in newOrder) {
        if (index < 0 || index >= source.pages.count || !seen.add(index)) {
          throw const PdfBuildException('Invalid page order.');
        }
      }

      for (final index in newOrder) {
        final template = source.pages[index].createTemplate();
        final sf.PdfSection current;
        if (section == null || section.pageSettings.size != template.size) {
          final created = out.sections!.add();
          created.pageSettings.size = template.size;
          created.pageSettings.margins.all = 0;
          section = created;
          current = created;
        } else {
          current = section;
        }
        current.pages
            .add()
            .graphics
            .drawPdfTemplate(template, const Offset(0, 0), template.size);
      }

      final file = File(outputPath ?? path);
      await file.writeAsBytes(out.saveSync(), flush: true);
      return file;
    } finally {
      out.dispose();
      source.dispose();
    }
  }

  static Future<PdfItem> renamePdf(PdfItem item, String rawName) async {
    var name = p.basename(rawName.trim());
    name = name.replaceAll(RegExp(r'[<>:"/\\|?*]'), '_');
    if (name.isEmpty) {
      throw const PdfBuildException('Enter a valid file name.');
    }
    if (!name.toLowerCase().endsWith('.pdf')) {
      name = '$name.pdf';
    }
    final directory = p.dirname(item.path);
    final target = p.join(directory, name);
    if (p.equals(target, item.path)) {
      return item;
    }
    if (await File(target).exists()) {
      throw PdfBuildException('A file named "$name" already exists.');
    }
    final renamed = await File(item.path).rename(target);
    return PdfItem.fromFile(renamed);
  }

  static sf.PdfPageRotateAngle _nextRotation(
    sf.PdfPageRotateAngle current,
    bool clockwise,
  ) {
    switch (current) {
      case sf.PdfPageRotateAngle.rotateAngle0:
        return clockwise
            ? sf.PdfPageRotateAngle.rotateAngle90
            : sf.PdfPageRotateAngle.rotateAngle270;
      case sf.PdfPageRotateAngle.rotateAngle90:
        return clockwise
            ? sf.PdfPageRotateAngle.rotateAngle180
            : sf.PdfPageRotateAngle.rotateAngle0;
      case sf.PdfPageRotateAngle.rotateAngle180:
        return clockwise
            ? sf.PdfPageRotateAngle.rotateAngle270
            : sf.PdfPageRotateAngle.rotateAngle90;
      case sf.PdfPageRotateAngle.rotateAngle270:
        return clockwise
            ? sf.PdfPageRotateAngle.rotateAngle0
            : sf.PdfPageRotateAngle.rotateAngle180;
    }
  }
}






