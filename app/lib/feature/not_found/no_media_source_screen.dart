import 'package:material_ui/material_ui.dart';

import '../../l10n/localization_file/app_localizations.dart';
import '../../main.dart';
import '../../ui/common/scroll_safe_center.dart';

/// Shown when no registered source can satisfy a route.
///
/// [message] lets a caller supply a source-specific body; when omitted the
/// body falls back to the localized [AppLocalizations.sourceUnavailableBody].
class const NoMediaSourceScreen({super.key, final String? message})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.sourceUnavailable)),
      body: ScrollSafeCenter(
        padding: EdgeInsets.all($styles.insets.lg),
        child: Text(
          message ?? l10n.sourceUnavailableBody,
          textAlign: TextAlign.center,
        ),
      ),
    );
  }
}
