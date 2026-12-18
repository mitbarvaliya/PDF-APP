import 'package:material_ui/material_ui.dart';

enum _PdfAction { edit, rename, delete }

class PdfActionsMenu extends StatelessWidget {
  final VoidCallback onEdit;
  final VoidCallback onRename;
  final VoidCallback onDelete;

  const PdfActionsMenu({
    super.key,
    required this.onEdit,
    required this.onRename,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<_PdfAction>(
      icon: const Icon(Icons.more_vert_rounded),
      tooltip: 'Actions',
      onSelected: (action) {
        switch (action) {
          case _PdfAction.edit:
            onEdit();
          case _PdfAction.rename:
            onRename();
          case _PdfAction.delete:
            onDelete();
        }
      },
      itemBuilder: (context) => const [
        PopupMenuItem(
          value: _PdfAction.edit,
          child: _MenuRow(icon: Icons.edit_note_rounded, label: 'Edit pages'),
        ),
        PopupMenuItem(
          value: _PdfAction.rename,
          child: _MenuRow(
            icon: Icons.drive_file_rename_outline_rounded,
            label: 'Rename',
          ),
        ),
        PopupMenuItem(
          value: _PdfAction.delete,
          child: _MenuRow(
            icon: Icons.delete_outline_rounded,
            label: 'Delete file',
          ),
        ),
      ],
    );
  }
}

class _MenuRow extends StatelessWidget {
  final IconData icon;
  final String label;

  const _MenuRow({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 20),
        const SizedBox(width: 12),
        Text(label),
      ],
    );
  }
}
