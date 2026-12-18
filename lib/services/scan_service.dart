import 'dart:io';

import '../models/pdf_item.dart';

class ScanService {
  ScanService._();

  static const Set<String> imageExtensions = {
    '.jpg',
    '.jpeg',
    '.png',
    '.webp',
    '.bmp',
    '.gif',
    '.heic',
    '.heif',
    '.tif',
    '.tiff',
    '.avif',
  };

  static bool isPdf(String path) => path.toLowerCase().endsWith('.pdf');

  static bool isImage(String path) {
    final lower = path.toLowerCase();
    return imageExtensions.any(lower.endsWith);
  }

  static Future<List<PdfItem>> scanPdfs(
    String folderPath, {
    bool recursive = true,
  }) async {
    final dir = Directory(folderPath);
    if (!await dir.exists()) {
      throw const FileSystemException('Folder not found');
    }

    final items = <PdfItem>[];
    await for (final entity
        in dir.list(recursive: recursive, followLinks: false)) {
      if (entity is File && isPdf(entity.path)) {
        try {
          items.add(await PdfItem.fromFile(entity));
        } catch (_) {
          // Ignore files that disappear or cannot be read.
        }
      }
    }
    items.sort(
      (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
    );
    return items;
  }

  static Future<List<String>> scanImages(
    String folderPath, {
    bool recursive = false,
  }) async {
    final dir = Directory(folderPath);
    if (!await dir.exists()) {
      throw const FileSystemException('Folder not found');
    }

    final images = <String>[];
    await for (final entity
        in dir.list(recursive: recursive, followLinks: false)) {
      if (entity is File && isImage(entity.path)) {
        images.add(entity.path);
      }
    }
    images.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return images;
  }
}

