import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';

import '../core/open_pdf.dart';
import '../models/pdf_item.dart';
import '../services/pdf_tools.dart';
import '../services/recent_store.dart';
import '../widgets/empty_state.dart';

class PdfEditScreen extends StatefulWidget {
  final PdfItem item;

  const PdfEditScreen({super.key, required this.item});

  @override
  State<PdfEditScreen> createState() => _PdfEditScreenState();
}

class _PdfEditScreenState extends State<PdfEditScreen> {
  PdfDocument? _document;
  int _pageCount = 0;
  bool _loading = true;
  bool _busy = false;
  String? _error;
  final Set<int> _selected = <int>{};
  List<int> _pageOrder = <int>[];

  @override
  void initState() {
    super.initState();
    _openDocument();
  }

  @override
  void dispose() {
    final doc = _document;
    _document = null;
    try {
      doc?.dispose();
    } catch (_) {}
    super.dispose();
  }

  Future<void> _openDocument() async {
    try {
      final doc = await PdfDocument.openFile(widget.item.path);
      if (!mounted) {
        doc.dispose();
        return;
      }
      setState(() {
        _document = doc;
        _pageCount = doc.pages.length;
        _pageOrder = List<int>.generate(doc.pages.length, (i) => i);
        _loading = false;
        _error = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Could not open this document.';
      });
    }
  }

  void _closeDocument() {
    final doc = _document;
    if (doc == null) return;
    setState(() {
      _document = null;
      _loading = true;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      try {
        doc.dispose();
      } catch (_) {}
    });
  }

  void _toggle(int index) {
    setState(() {
      if (!_selected.add(index)) {
        _selected.remove(index);
      }
    });
  }

  void _toggleSelectAll() {
    setState(() {
      if (_selected.length == _pageCount) {
        _selected.clear();
      } else {
        _selected
          ..clear()
          ..addAll(List<int>.generate(_pageCount, (index) => index));
      }
    });
  }

  bool get _isReordered {
    for (var i = 0; i < _pageOrder.length; i++) {
      if (_pageOrder[i] != i) return true;
    }
    return false;
  }

  Future<void> _applyReorder() async {
    if (!_isReordered) return;
    final order = List<int>.from(_pageOrder);
    await _save(
      (path) => PdfTools.reorderPages(path, order),
      success: 'Page order updated.',
    );
  }

  Future<void> _addPhotos() async {
    final picked = await FilePicker.pickFiles(
      type: FileType.any,
      dialogTitle: 'Select images to add',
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
    final paths = picked
        .map((f) => f.path)
        .whereType<String>()
        .where((path) {
          final lower = path.toLowerCase();
          return supported.any(lower.endsWith);
        })
        .toList();
    if (paths.isEmpty) {
      if (!mounted) return;
      _showMessage('No supported image files selected.');
      return;
    }

    await _save(
      (path) => PdfTools.insertImages(path, paths),
      success: 'Added ${paths.length} photo${paths.length == 1 ? '' : 's'}.',
    );
  }

  Future<void> _deleteSelected() async {
    if (_selected.isEmpty) return;
    final count = _selected.length;
    final confirmed = await _confirm(
      'Delete $count page${count == 1 ? '' : 's'}?',
      'This permanently removes the selected pages from '
          '"${widget.item.name}".',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (confirmed != true) return;

    await _save(
      (path) => PdfTools.deletePages(path, _selected),
      success: 'Deleted $count page${count == 1 ? '' : 's'}.',
    );
  }

  Future<void> _rotateSelected() async {
    final count = _selected.isEmpty ? _pageCount : _selected.length;
    await _save(
      (path) => PdfTools.rotatePages(path, _selected),
      success: 'Rotated $count page${count == 1 ? '' : 's'}.',
    );
  }

  Future<void> _extractSelected() async {
    if (_selected.isEmpty) return;
    setState(() => _busy = true);
    try {
      final file = await PdfTools.extractPages(widget.item.path, _selected);
      final item = await PdfItem.fromFile(file);
      await RecentStore.instance.add(item);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _selected.clear();
      });
      final open = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Pages extracted'),
          content: Text('Saved to ${file.path}'),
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
        ),
      );
      if (open == true && mounted) {
        await openPdf(context, item);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      _showMessage(e is PdfBuildException ? e.message : '$e');
    }
  }

  Future<void> _save(
    Future<File> Function(String path) operation, {
    required String success,
  }) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      _closeDocument();
      await Future<void>.delayed(const Duration(milliseconds: 40));
      final file = await operation(widget.item.path);
      final item = await PdfItem.fromFile(file);
      await RecentStore.instance.add(item);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _selected.clear();
        _pageOrder = <int>[];
      });
      await _openDocument();
      if (!mounted) return;
      _showMessage(success);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      if (_document == null) {
        unawaited(_openDocument());
      }
      _showMessage(e is PdfBuildException ? e.message : '$e');
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<bool?> _confirm(
    String title,
    String message, {
    required String confirmLabel,
    bool destructive = false,
  }) {
    return showDialog<bool>(
      context: context,
      builder: (context) {
        final scheme = Theme.of(context).colorScheme;
        return AlertDialog(
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: destructive
                  ? FilledButton.styleFrom(
                      backgroundColor: scheme.error,
                      foregroundColor: scheme.onError,
                    )
                  : null,
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(confirmLabel),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final allSelected =
        _pageCount > 0 && _selected.length == _pageCount;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              widget.item.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            Text(
              _pageCount == 0
                  ? 'Edit pages'
                  : '$_pageCount page${_pageCount == 1 ? '' : 's'} â€¢ tap to select â€¢ long-press to reorder',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Add photos',
            onPressed: (_busy || _loading) ? null : _addPhotos,
            icon: const Icon(Icons.add_photo_alternate_outlined),
          ),
        ],
      ),
      body: Column(
        children: [
          if (_busy) const LinearProgressIndicator(),
          Expanded(child: _buildBody()),
          _buildActionBar(allSelected),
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
        icon: Icons.error_outline_rounded,
        title: 'Cannot open PDF',
        message: _error!,
      );
    }

    return GridView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _pageOrder.length,
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 150,
        mainAxisSpacing: 14,
        crossAxisSpacing: 14,
        childAspectRatio: 0.68,
      ),
      itemBuilder: (context, index) {
        final pageIndex = _pageOrder[index];
        return DragTarget<int>(
          key: ValueKey('drop-$pageIndex'),
          onWillAcceptWithDetails: (details) =>
              !_busy && details.data != pageIndex,
          onAcceptWithDetails: (details) {
            final from = _pageOrder.indexOf(details.data);
            final to = _pageOrder.indexOf(pageIndex);
            if (from == -1 || to == -1 || from == to) return;
            setState(() {
              final item = _pageOrder.removeAt(from);
              _pageOrder.insert(to, item);
              _selected.clear();
            });
          },
          builder: (context, candidate, _) {
            final isTarget = candidate.isNotEmpty;
            return LongPressDraggable<int>(
              data: pageIndex,
              maxSimultaneousDrags: _busy ? 0 : 1,
              feedback: SizedBox(
                width: 120,
                height: 176,
                child: Material(
                  elevation: 6,
                  borderRadius: BorderRadius.circular(12),
                  clipBehavior: Clip.antiAlias,
                  child: _buildPageTile(pageIndex, dragging: true),
                ),
              ),
              childWhenDragging: Opacity(
                opacity: 0.35,
                child: _buildPageTile(pageIndex),
              ),
              child: AnimatedScale(
                duration: const Duration(milliseconds: 120),
                scale: isTarget ? 0.96 : 1.0,
                child: _buildPageTile(pageIndex, highlighted: isTarget),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildPageTile(
    int pageIndex, {
    bool dragging = false,
    bool highlighted = false,
  }) {
    final document = _document;
    final selected = _selected.contains(pageIndex);
    final scheme = Theme.of(context).colorScheme;

    return GestureDetector(
      onTap: dragging ? null : () => _toggle(pageIndex),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        decoration: BoxDecoration(
          color: Theme.of(context).cardColor,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: highlighted
                ? scheme.tertiary
                : (selected ? scheme.primary : scheme.outlineVariant),
            width: (selected || highlighted) ? 3 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (document != null)
              PdfPageView(
                document: document,
                pageNumber: pageIndex + 1,
                maximumDpi: 110,
                backgroundColor: Colors.white,
                decoration: const BoxDecoration(color: Colors.white),
              )
            else
              const ColoredBox(color: Colors.white),
            Positioned(
              left: 6,
              bottom: 6,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.62),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '${pageIndex + 1}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
            Positioned(
              top: 6,
              right: 6,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  color: selected ? scheme.primary : Colors.white,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: selected ? scheme.primary : scheme.outline,
                  ),
                ),
                child: selected
                    ? Icon(
                        Icons.check_rounded,
                        size: 16,
                        color: scheme.onPrimary,
                      )
                    : null,
              ),
            ),
            Positioned(
              left: 6,
              top: 6,
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.drag_indicator_rounded,
                  size: 14,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActionBar(bool allSelected) {
    final scheme = Theme.of(context).colorScheme;
    final hasSelection = _selected.isNotEmpty;
    final reordered = _isReordered;

    return Material(
      color: scheme.surface,
      child: SafeArea(
        top: false,
        child: Container(
          width: double.infinity,
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: scheme.outlineVariant)),
          ),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${_selected.length} of $_pageCount selected',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                    ),
                  ),
                  if (reordered)
                    TextButton.icon(
                      onPressed: (_busy || _loading) ? null : _applyReorder,
                      icon: const Icon(Icons.save_outlined, size: 18),
                      label: const Text('Save order'),
                    ),
                  TextButton(
                    onPressed: (_busy || _pageCount == 0 || _loading)
                        ? null
                        : _toggleSelectAll,
                    child: Text(allSelected ? 'Clear' : 'Select all'),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                alignment: WrapAlignment.center,
                children: [
                  OutlinedButton.icon(
                    onPressed: (_busy || _loading) ? null : _addPhotos,
                    icon: const Icon(Icons.add_photo_alternate_outlined),
                    label: const Text('Add photos'),
                  ),
                  OutlinedButton.icon(
                    onPressed: (_busy || _loading || _pageCount == 0)
                        ? null
                        : _rotateSelected,
                    icon: const Icon(Icons.rotate_90_degrees_cw_rounded),
                    label: Text(hasSelection ? 'Rotate' : 'Rotate all'),
                  ),
                  OutlinedButton.icon(
                    onPressed: (_busy || _loading || !hasSelection)
                        ? null
                        : _extractSelected,
                    icon: const Icon(Icons.call_split_rounded),
                    label: const Text('Extract'),
                  ),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: hasSelection ? scheme.error : null,
                      foregroundColor: hasSelection ? scheme.onError : null,
                    ),
                    onPressed: (_busy || _loading || !hasSelection)
                        ? null
                        : _deleteSelected,
                    icon: const Icon(Icons.delete_outline_rounded),
                    label: const Text('Delete'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

