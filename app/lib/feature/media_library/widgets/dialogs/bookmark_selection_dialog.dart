import 'package:material_ui/material_ui.dart';

import '../../../../database/app_database.dart';
import '../../../../l10n/localization_file/app_localizations.dart';

class const BookmarkSelectionDialog({
  super.key,
  required final List<LocalBookmarkEntity> bookmarks,
}) extends StatefulWidget {
  @override
  State<BookmarkSelectionDialog> createState() =>
      _BookmarkSelectionDialogState();
}

class _BookmarkSelectionDialogState() extends State<BookmarkSelectionDialog> {
  final Set<int> _selected = <int>{};

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final viewport = MediaQuery.sizeOf(context);
    final dialogWidth = (viewport.width - 80).clamp(160.0, 460.0).toDouble();
    final dialogHeight = (viewport.height - 240).clamp(120.0, 360.0).toDouble();

    return AlertDialog(
      title: Text(l10n.addFromFavorites),
      content: SizedBox(
        width: dialogWidth,
        height: dialogHeight,
        child: ListView.builder(
          itemCount: widget.bookmarks.length,
          itemBuilder: (context, index) {
            final bookmark = widget.bookmarks[index];
            return CheckboxListTile(
              value: _selected.contains(bookmark.internalId),
              controlAffinity: ListTileControlAffinity.leading,
              title: Text(
                bookmark.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              onChanged: (selected) {
                setState(() {
                  if (selected == true) {
                    _selected.add(bookmark.internalId);
                  } else {
                    _selected.remove(bookmark.internalId);
                  }
                });
              },
            );
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        FilledButton(onPressed: _submit, child: Text(l10n.add)),
      ],
    );
  }

  void _submit() {
    Navigator.of(context).pop(
      widget.bookmarks
          .where((bookmark) => _selected.contains(bookmark.internalId))
          .toList(growable: false),
    );
  }
}
