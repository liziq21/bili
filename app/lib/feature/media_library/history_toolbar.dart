import 'package:material_ui/material_ui.dart';

import '../../l10n/localization_file/app_localizations.dart';
import '../../main.dart';

/// Below this content width the history toolbar stacks its actions.
///
/// At 320dp with a 2x text scale the label, the clear button and the text
/// "Load more" button cannot share one line, so the actions move under the
/// label and "Load more" collapses to a tooltip icon.
const double historyToolbarInlineMinWidth = 480;

/// One toolbar row that keeps its actions reachable at every width.
///
/// Wide rows keep the actions beside the label; narrow rows give the label its
/// own line and wrap the actions underneath, so fixed-size buttons never push
/// the row past its bounds.
class const HistoryToolbar({
  super.key,
  required final Widget label,
  required final List<Widget> Function(bool compact) actions,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final compact = constraints.maxWidth < historyToolbarInlineMinWidth;
      final actionWidgets = actions(compact);
      if (!compact) {
        return Row(
          children: [
            Expanded(child: label),
            ...actionWidgets,
          ],
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          label,
          Wrap(alignment: WrapAlignment.end, children: actionWidgets),
        ],
      );
    },
  );
}

/// Toolbar label; a truncated label carries the full text in a tooltip.
///
/// The inline failure message opts out of truncation: a reader must see that
/// loading failed without discovering a tooltip.
class const HistoryToolbarLabel({
  super.key,
  required final String text,
  required final Color color,
  final bool singleLine = true,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final label = Text(
      text,
      maxLines: singleLine ? 1 : null,
      overflow: singleLine ? TextOverflow.ellipsis : TextOverflow.clip,
      style: $styles.text.bodySmall.copyWith(color: color),
    );
    if (!singleLine) return label;
    return Tooltip(
      message: text,
      // The `Text` already exposes the full string to screen readers; adding the
      // tooltip as well would announce it twice.
      excludeFromSemantics: true,
      child: label,
    );
  }
}

bool loadMoreButtonEnabled({required bool hasMore, required bool isLoading}) =>
    hasMore && !isLoading;

String tooltipMessage(
  AppLocalizations? l10n, {
  required ({int itemCount, bool hasError, bool isLoading, bool hasMore})
  headerState,
}) {
  if (headerState.isLoading) {
    return l10n?.loadingHistory ?? 'Loading history...';
  }
  return l10n?.loadMoreHistory ?? 'Load more history';
}
