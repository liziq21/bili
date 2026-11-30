import 'package:material_ui/material_ui.dart';

import '../../l10n/localization_file/app_localizations.dart';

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
      body: Center(child: Text(message ?? l10n.sourceUnavailableBody)),
    );
  }
}
