import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../core/open_pdf.dart';
import '../core/pdf_actions.dart';
import '../models/pdf_item.dart';
import '../services/scan_service.dart';
import '../widgets/empty_state.dart';
import '../widgets/pdf_actions_menu.dart';
import '../widgets/pdf_tile.dart';
import 'pdf_edit_screen.dart';

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key});

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  List<PdfItem> _items = [];
  String? _folder;
  bool _loading = false;
  String? _error;

  Future<void> _chooseFolder() async {
    if (!(Platform.isWindows || Platform.isLinux || Platform.isMacOS)) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Folder scanning is not supported on this device. Use "Pick files" instead.',
          ),
        ),
      );
      return;
    }

    try {
      final uri = await FilePicker.pickDirectory(
        dialogTitle: 'Choose a folder with PDF files',
      );
      if (uri == null) return;

      final path = uri.scheme == 'file' ? uri.toFilePath() : uri.path;
      if (path.isEmpty) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not access the selected folder.')),
        );
        return;
      }

      setState(() {
        _folder = path;
        _loading = true;
        _error = null;
        _items = [];
      });

      final items = await ScanService.scanPdfs(path);
      if (!mounted) return;
      setState(() {
        _items = items;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Could not read that folder. Use "Pick files" instead.';
      });
    }
  }

  Future<void> _refresh() async {
    final folder = _folder;
    if (folder == null) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final items = await ScanService.scanPdfs(folder);
      if (!mounted) return;
      setState(() {
        _items = items;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Could not read that folder.';
      });
    }
  }

  Future<void> _pickFiles() async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['pdf'],
      dialogTitle: 'Select PDF files',
    );
    if (files.isEmpty) return;

    final items = <PdfItem>[];
    for (final file in files) {
      final path = file.path;
      if (path == null) continue;
      try {
        final stat = await File(path).stat();
        items.add(
          PdfItem(
            path: path,
            name: file.name,
            sizeBytes: stat.size,
            modified: stat.modified,
          ),
        );
      } catch (_) {
        items.add(
          PdfItem(
            path: path,
            name: file.name,
            sizeBytes: await file.length() ?? 0,
            modified: DateTime.now(),
          ),
        );
      }
    }

    setState(() {
      _folder = null;
      _items = items;
      _error = null;
    });
  }

  void _openEditor(PdfItem item) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => PdfEditScreen(item: item)),
    );
  }

  Future<void> _rename(PdfItem item) async {
    final renamed = await renamePdf(context, item);
    if (renamed == null) return;
    if (!mounted) return;
    setState(() {
      final index = _items.indexWhere((e) => e.path == item.path);
      if (index != -1) _items[index] = renamed;
    });
  }

  Future<void> _delete(PdfItem item) async {
    final deleted = await deletePdf(context, item);
    if (!deleted) return;
    if (!mounted) return;
    setState(() => _items.removeWhere((e) => e.path == item.path));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 10),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Library',
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _folder ?? 'Browse PDFs from any folder',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                if (_folder != null)
                  IconButton(
                    onPressed: _loading ? null : _refresh,
                    icon: const Icon(Icons.refresh_rounded),
                    tooltip: 'Rescan folder',
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: _loading ? null : _chooseFolder,
                  icon: const Icon(Icons.folder_open_rounded),
                  label: const Text('Choose folder'),
                ),
                OutlinedButton.icon(
                  onPressed: _loading ? null : _pickFiles,
                  icon: const Icon(Icons.file_open_outlined),
                  label: const Text('Pick files'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Expanded(child: _buildBody()),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return EmptyState(
        icon: Icons.folder_off_outlined,
        title: 'Nothing to show',
        message: _error!,
        action: FilledButton.icon(
          onPressed: _pickFiles,
          icon: const Icon(Icons.file_open_outlined),
          label: const Text('Pick files instead'),
        ),
      );
    }
    if (_items.isEmpty) {
      return EmptyState(
        icon: Icons.collections_bookmark_outlined,
        title: 'No PDFs yet',
        message: 'Choose a folder to scan for PDFs, or pick individual files '
            'to start reading.',
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      itemCount: _items.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final item = _items[index];
        return PdfTile(
          item: item,
          onTap: () => openPdf(context, item),
          trailing: PdfActionsMenu(
            onEdit: () => _openEditor(item),
            onRename: () => _rename(item),
            onDelete: () => _delete(item),
          ),
        );
      },
    );
  }
}
