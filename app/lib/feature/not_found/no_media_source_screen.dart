import 'package:material_ui/material_ui.dart';

import '../../l10n/localization_file/app_localizations.dart';
import '../../main.dart';
import '../../ui/common/scroll_safe_center.dart';
import 'fallback_home_button.dart';

/// Shown when no registered source can satisfy a route.
///
/// [message] lets a caller supply a source-specific body; when omitted the
/// body falls back to the localized [AppLocalizations.sourceUnavailableBody].
/// [onGoHome] is the exit handed in by the routing layer (see
/// [FallbackHomeButton]); every call site lives in `routing/`.
class const NoMediaSourceScreen({
  super.key,
  final String? message,
  required final VoidCallback onGoHome,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.sourceUnavailable)),
      body: ScrollSafeCenter(
        padding: EdgeInsets.all($styles.insets.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              message ?? l10n.sourceUnavailableBody,
              textAlign: TextAlign.center,
            ),
            SizedBox(height: $styles.insets.lg),
            FallbackHomeButton(l10n: l10n, onGoHome: onGoHome),
          ],
        ),
      ),
    );
  }
}
