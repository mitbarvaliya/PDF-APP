import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../models/pdf_item.dart';
import '../services/pdf_tools.dart';
import '../services/recent_store.dart';

Future<PdfItem?> renamePdf(BuildContext context, PdfItem item) async {
  final messenger = ScaffoldMessenger.of(context);
  final controller = TextEditingController(
    text: p.basenameWithoutExtension(item.name),
  );

  final result = await showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Rename PDF'),
      content: TextField(
        controller: controller,
        autofocus: true,
        decoration: const InputDecoration(
          labelText: 'File name',
          suffixText: '.pdf',
        ),
        onSubmitted: (value) => Navigator.of(context).pop(value),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(controller.text),
          child: const Text('Rename'),
        ),
      ],
    ),
  );
  controller.dispose();

  if (result == null || result.trim().isEmpty) return null;

  try {
    final renamed = await PdfTools.renamePdf(item, result);
    await RecentStore.instance.remove(item.path);
    await RecentStore.instance.add(renamed);
    return renamed;
  } catch (e) {
    messenger.showSnackBar(
      SnackBar(
        content: Text(e is PdfBuildException ? e.message : '$e'),
      ),
    );
    return null;
  }
}

Future<bool> deletePdf(BuildContext context, PdfItem item) async {
  final messenger = ScaffoldMessenger.of(context);
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) {
      final scheme = Theme.of(context).colorScheme;
      return AlertDialog(
        title: const Text('Delete file?'),
        content: Text(
          'This permanently deletes "${item.name}" from your device.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: scheme.error,
              foregroundColor: scheme.onError,
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete'),
          ),
        ],
      );
    },
  );

  if (confirmed != true) return false;

  try {
    final file = File(item.path);
    if (await file.exists()) {
      await file.delete();
    }
    await RecentStore.instance.remove(item.path);
    return true;
  } catch (e) {
    messenger.showSnackBar(
      SnackBar(content: Text('Could not delete file: $e')),
    );
    return false;
  }
}
