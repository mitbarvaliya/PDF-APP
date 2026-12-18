import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';

import '../core/formatters.dart';
import '../models/pdf_item.dart';
import 'pdf_edit_screen.dart';

class ViewerScreen extends StatefulWidget {
  final PdfItem item;

  const ViewerScreen({super.key, required this.item});

  @override
  State<ViewerScreen> createState() => _ViewerScreenState();
}

class _ViewerScreenState extends State<ViewerScreen> {
  final PdfViewerController _controller = PdfViewerController();
  int _pageCount = 0;
  int _currentPage = 1;
  int _viewerVersion = 0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        actions: [
          IconButton(
            onPressed: _openEditor,
            icon: const Icon(Icons.edit_note_rounded),
            tooltip: 'Edit pages',
          ),
        ],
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
              formatBytes(widget.item.sizeBytes),
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: PdfViewer.file(
              widget.item.path,
              key: ValueKey<int>(_viewerVersion),
              controller: _controller,
              params: PdfViewerParams(
                backgroundColor: theme.scaffoldBackgroundColor,
                onViewerReady: (document, controller) {
                  if (!mounted) return;
                  setState(() {
                    _pageCount = document.pages.length;
                    _currentPage = controller.pageNumber ?? 1;
                  });
                },
                onPageChanged: (pageNumber) {
                  if (!mounted || pageNumber == null) return;
                  if (pageNumber != _currentPage) {
                    setState(() => _currentPage = pageNumber);
                  }
                },
              ),
            ),
          ),
          _PageBar(
            currentPage: _currentPage,
            pageCount: _pageCount,
            onPrevious: _currentPage > 1
                ? () => _goToPage(_currentPage - 1)
                : null,
            onNext: _pageCount > 0 && _currentPage < _pageCount
                ? () => _goToPage(_currentPage + 1)
                : null,
          ),
        ],
      ),
    );
  }

  Future<void> _goToPage(int page) async {
    if (!_controller.isReady) return;
    await _controller.goToPage(pageNumber: page);
  }

  Future<void> _openEditor() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => PdfEditScreen(item: widget.item)),
    );
    if (!mounted) return;
    setState(() {
      _viewerVersion++;
      _pageCount = 0;
      _currentPage = 1;
    });
  }
}

class _PageBar extends StatelessWidget {
  final int currentPage;
  final int pageCount;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;

  const _PageBar({
    required this.currentPage,
    required this.pageCount,
    required this.onPrevious,
    required this.onNext,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Material(
      color: scheme.surface,
      elevation: 0,
      child: SafeArea(
        top: false,
        child: Container(
          decoration: BoxDecoration(
            border: Border(
              top: BorderSide(color: scheme.outlineVariant),
            ),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Row(
            children: [
              IconButton(
                onPressed: onPrevious,
                icon: const Icon(Icons.chevron_left_rounded),
                tooltip: 'Previous page',
              ),
              Expanded(
                child: Text(
                  pageCount == 0 ? 'Loading…' : '$currentPage / $pageCount',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleSmall,
                ),
              ),
              IconButton(
                onPressed: onNext,
                icon: const Icon(Icons.chevron_right_rounded),
                tooltip: 'Next page',
              ),
            ],
          ),
        ),
      ),
    );
  }
}
