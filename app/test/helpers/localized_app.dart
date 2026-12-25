import 'package:app/l10n/localization_file/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

/// A MaterialApp with the app's delegates and a zh locale.
///
/// Tests that do not care about localization would otherwise repeat the same
/// delegate/locale boilerplate around every pumped screen.
Widget localizedTestApp({
  required Widget home,
  ThemeData? theme,
  ThemeData? darkTheme,
  ThemeMode? themeMode,
  double textScale = 1,
}) => MaterialApp(
  theme: theme,
  darkTheme: darkTheme,
  themeMode: themeMode,
  localizationsDelegates: const [
    ...AppLocalizations.localizationsDelegates,
    ...GlobalMaterialLocalizations.delegates,
  ],
  supportedLocales: AppLocalizations.supportedLocales,
  locale: const Locale('zh'),
  home: Builder(
    builder: (context) => MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: TextScaler.linear(textScale)),
      child: home,
    ),
  ),
);
