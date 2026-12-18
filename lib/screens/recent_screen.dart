import 'package:material_ui/material_ui.dart';

import '../core/open_pdf.dart';
import '../core/pdf_actions.dart';
import '../models/pdf_item.dart';
import '../services/recent_store.dart';
import '../widgets/empty_state.dart';
import '../widgets/pdf_actions_menu.dart';
import '../widgets/pdf_tile.dart';
import 'pdf_edit_screen.dart';

class RecentScreen extends StatelessWidget {
  const RecentScreen({super.key});

  void _openEditor(BuildContext context, PdfItem item) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => PdfEditScreen(item: item)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return SafeArea(
      child: AnimatedBuilder(
        animation: RecentStore.instance,
        builder: (context, _) {
          final items = RecentStore.instance.items;

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 12, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Recent',
                            style: theme.textTheme.headlineSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${items.length} document${items.length == 1 ? '' : 's'}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (items.isNotEmpty)
                      TextButton.icon(
                        onPressed: () => RecentStore.instance.clear(),
                        icon: const Icon(Icons.delete_sweep_outlined),
                        label: const Text('Clear'),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: items.isEmpty
                    ? const EmptyState(
                        icon: Icons.history_rounded,
                        title: 'No recent documents',
                        message:
                            'PDFs you open or create will appear here for quick '
                            'access.',
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                        itemCount: items.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (context, index) {
                          final item = items[index];
                          return PdfTile(
                            item: item,
                            showChevron: false,
                            onTap: () => openPdf(context, item),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  tooltip: 'Remove from recent',
                                  icon: const Icon(Icons.close_rounded),
                                  onPressed: () => RecentStore.instance
                                      .remove(item.path),
                                ),
                                PdfActionsMenu(
                                  onEdit: () => _openEditor(context, item),
                                  onRename: () => renamePdf(context, item),
                                  onDelete: () => deletePdf(context, item),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}
