import 'package:alchemist/alchemist.dart';
import 'package:app/l10n/localization_file/app_localizations.dart';
import 'package:material_ui/material_ui.dart';
import 'package:network_image_mock/network_image_mock.dart';

import '../helpers/home_screen_harness.dart';
import 'golden_font.dart';

void main() {
  goldenTest(
    'renders full page structure',
    fileName: 'home_screen',
    pumpWidget: (tester, widget) async {
      await loadGoldenFont();
      await mockNetworkImagesFor(() async {
        await tester.pumpWidget(
          MaterialApp(
            localizationsDelegates: const [
              ...AppLocalizations.localizationsDelegates,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('zh'),
            theme: goldenTestTheme(),
            home: Scaffold(body: Center(child: widget)),
          ),
        );
        await tester.pump();
      });
    },
    builder: () => GoldenTestGroup(
      columns: 1,
      children: [
        GoldenTestScenario(
          name: 'compact width, populated feed',
          child: homeScreenUnder(videoCount: 3, width: 380, height: 800),
        ),
        GoldenTestScenario(
          name: 'medium width, populated feed',
          child: homeScreenUnder(videoCount: 6, width: 700, height: 700),
        ),
        GoldenTestScenario(
          name: 'expanded width, populated feed',
          child: homeScreenUnder(videoCount: 6, width: 960, height: 600),
        ),
        GoldenTestScenario(
          name: 'compact width, empty feed',
          child: emptyHomeScreenUnder(width: 380, height: 400),
        ),
      ],
    ),
  );
}
