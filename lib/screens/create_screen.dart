import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../core/open_pdf.dart';
import '../models/pdf_item.dart';
import '../services/pdf_tools.dart';
import '../services/recent_store.dart';

class CreateScreen extends StatefulWidget {
  const CreateScreen({super.key});

  @override
  State<CreateScreen> createState() => _CreateScreenState();
}

class _CreateScreenState extends State<CreateScreen> {
  bool _busy = false;
  String _status = '';
  double? _progress;

  Future<void> _run(
    String label,
    Future<PdfBuildResult> Function(ProgressCallback onProgress) task,
  ) async {
    setState(() {
      _busy = true;
      _status = label;
      _progress = null;
    });

    try {
      final result = await task((done, total) {
        if (!mounted) return;
        setState(() {
          _progress = total == 0 ? null : done / total;
        });
      });
      if (!mounted) return;

      setState(() {
        _busy = false;
        _status = '';
        _progress = null;
      });

      final created = await PdfItem.fromFile(result.file);
      await RecentStore.instance.add(created);
      if (!mounted) return;
      await _showResult(result, created);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _status = '';
        _progress = null;
      });
      await _showError(e);
    }
  }

  Future<void> _imagesToPdf() async {
    final files = await FilePicker.pickFiles(
      type: FileType.any,
      dialogTitle: 'Select images to combine into a PDF',
    );
    const supported = <String>{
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
    final paths = files
        .map((file) => file.path)
        .whereType<String>()
        .where((path) {
          final lower = path.toLowerCase();
          return supported.any(lower.endsWith);
        })
        .toList();
    if (paths.isEmpty) return;

    await _run(
      'Building PDF from ${paths.length} image${paths.length == 1 ? '' : 's'}â€¦',
      (onProgress) => PdfTools.imagesToPdf(paths, onProgress: onProgress),
    );
  }

  Future<void> _mergePdfs() async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['pdf'],
      dialogTitle: 'Select PDF files to merge',
    );
    final paths = files
        .map((file) => file.path)
        .whereType<String>()
        .toList();
    if (paths.isEmpty) return;

    await _run(
      'Merging ${paths.length} PDF${paths.length == 1 ? '' : 's'}â€¦',
      (onProgress) => PdfTools.mergePdfs(paths, onProgress: onProgress),
    );
  }

  Future<void> _folderImagesToPdf() async {
    if (!(Platform.isWindows || Platform.isLinux || Platform.isMacOS)) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Folder scanning is not supported on this device. Select images directly instead.',
          ),
        ),
      );
      return;
    }

    final uri = await FilePicker.pickDirectory(
      dialogTitle: 'Choose a folder of images',
    );
    if (uri == null) return;

    final folder = uri.scheme == 'file' ? uri.toFilePath() : uri.path;
    if (folder.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not access the selected folder.')),
      );
      return;
    }

    await _run(
      'Building PDF from folderâ€¦',
      (onProgress) =>
          PdfTools.folderImagesToPdf(folder, onProgress: onProgress),
    );
  }

  Future<void> _showResult(PdfBuildResult result, PdfItem item) async {
    final open = await showDialog<bool>(
      context: context,
      builder: (context) {
        final theme = Theme.of(context);
        final skipped = result.skipped > 0
            ? '\n${result.skipped} file(s) were skipped.'
            : '';
        return AlertDialog(
          title: const Text('PDF created'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${result.pages} page${result.pages == 1 ? '' : 's'} created.$skipped',
              ),
              const SizedBox(height: 12),
              Text(
                result.file.path,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Close'),
            ),
            FilledButton.icon(
              onPressed: () => Navigator.of(context).pop(true),
              icon: const Icon(Icons.menu_book_rounded),
              label: const Text('Open'),
            ),
          ],
        );
      },
    );

    if (open == true && mounted) {
      await openPdf(context, item);
    }
  }

  Future<void> _showError(Object error) async {
    final message = error is PdfBuildException ? error.message : '$error';
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Could not create PDF'),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
        children: [
          Text(
            'Create',
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            'Turn images and PDFs into new documents',
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 20),
          if (_busy) ...[
            _ProgressCard(
              status: _status,
              progress: _progress,
            ),
            const SizedBox(height: 14),
          ],
          _ActionCard(
            icon: Icons.image_outlined,
            accent: scheme.primary,
            title: 'Images to PDF',
            description:
                'Select one or more photos or scans and combine them into a '
                'single multi-page PDF.',
            buttonLabel: 'Select images',
            onPressed: _busy ? null : _imagesToPdf,
          ),
          const SizedBox(height: 14),
          _ActionCard(
            icon: Icons.merge_type_rounded,
            accent: const Color(0xFFB3611F),
            title: 'Merge PDFs',
            description:
                'Pick several PDF files and join them into one document, '
                'preserving the original page content.',
            buttonLabel: 'Select PDFs',
            onPressed: _busy ? null : _mergePdfs,
          ),
          const SizedBox(height: 14),
          _ActionCard(
            icon: Icons.folder_copy_outlined,
            accent: const Color(0xFF2E7D5B),
            title: 'Folder of images to PDF',
            description:
                'Point at a folder and every supported image inside is '
                'converted, in name order, into a PDF.',
            buttonLabel: 'Select folder',
            onPressed: _busy ? null : _folderImagesToPdf,
          ),
          const SizedBox(height: 22),
          Row(
            children: [
              Icon(Icons.info_outline_rounded,
                  size: 16, color: scheme.onSurfaceVariant),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'New files are saved to your Documents/PDF Studio folder '
                  'and added to Recent.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ProgressCard extends StatelessWidget {
  final String status;
  final double? progress;

  const _ProgressCard({required this.status, required this.progress});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              status,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 12),
            LinearProgressIndicator(value: progress),
          ],
        ),
      ),
    );
  }
}

class _ActionCard extends StatelessWidget {
  final IconData icon;
  final Color accent;
  final String title;
  final String description;
  final String buttonLabel;
  final VoidCallback? onPressed;

  const _ActionCard({
    required this.icon,
    required this.accent,
    required this.title,
    required this.description,
    required this.buttonLabel,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Icon(icon, color: accent),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    title,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              description,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
                height: 1.35,
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: onPressed,
              icon: const Icon(Icons.add_rounded),
              label: Text(buttonLabel),
            ),
          ],
        ),
      ),
    );
  }
}

