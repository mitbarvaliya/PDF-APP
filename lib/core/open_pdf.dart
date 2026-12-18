import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../models/pdf_item.dart';
import '../screens/viewer_screen.dart';
import '../services/recent_store.dart';

Future<void> openPdf(BuildContext context, PdfItem item) async {
  final messenger = ScaffoldMessenger.of(context);
  final navigator = Navigator.of(context);

  final exists = await File(item.path).exists();
  if (!exists) {
    await RecentStore.instance.remove(item.path);
    messenger.showSnackBar(
      SnackBar(content: Text('File not found: ${item.name}')),
    );
    return;
  }

  await RecentStore.instance.add(item);
  await navigator.push(
    MaterialPageRoute<void>(builder: (_) => ViewerScreen(item: item)),
  );
}
