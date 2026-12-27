import 'package:app/l10n/localization_file/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

/// A MaterialApp with the app's delegates and a zh locale.
///
/// Tests that do not care about localization would otherwise repeat the same
/// delegate/locale boilerplate around every pumped screen. Pass [locale] only
/// when the test itself switches languages.
Widget localizedTestApp({
  required Widget home,
  ThemeData? theme,
  ThemeData? darkTheme,
  ThemeMode? themeMode,
  double textScale = 1,
  Locale locale = const Locale('zh'),
}) => MaterialApp(
  theme: theme,
  darkTheme: darkTheme,
  themeMode: themeMode,
  localizationsDelegates: const [
    ...AppLocalizations.localizationsDelegates,
    ...GlobalMaterialLocalizations.delegates,
  ],
  supportedLocales: AppLocalizations.supportedLocales,
  locale: locale,
  home: Builder(
    builder: (context) => MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: TextScaler.linear(textScale)),
      child: home,
    ),
  ),
);
