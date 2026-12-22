import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../l10n/creator_audience_count_resolver.dart';

/// Labels a creator's audience count with the term the current source uses.
///
/// Every creator surface resolves the same way: the resolver the composition
/// root registered, or the bare count when none is in scope. Keeping the lookup
/// here means a change to that policy lands once instead of in each widget.
extension CreatorAudienceCountContextX on BuildContext {
  String audienceCountLabel({
    required String? sourceId,
    required String count,
  }) =>
      (read<CreatorAudienceCountResolver?>() ??
              fallbackCreatorAudienceCountResolver)
          .audienceCountLabel(this, sourceId: sourceId, count: count);
}
