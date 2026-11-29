import 'package:app/feature/video/common_widgets/playback_queue_sheet.dart';
import 'package:app/feature/video/player/media_playback_controller.dart';
import 'package:app/l10n/localization_file/app_localizations.dart';
import 'package:data/data.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_platform_player.dart';

void main() {
  testWidgets('position ticks do not rebuild the queue sheet', (tester) async {
    // Given an open player feeding a visible queue sheet.
    final fake = FakePlatformPlayer();
    final controller = MediaPlaybackController(fake);
    addTearDown(controller.dispose);
    await controller.open(MediaStream(videoUrl: 'https://example.com/1.m4s'));

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [
          ...AppLocalizations.localizationsDelegates,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: Scaffold(body: PlaybackQueueSheet(controller: controller)),
      ),
    );
    await tester.pump();

    // The divider under the header is rebuilt only when the sheet rebuilds.
    final divider = tester.widget<Divider>(find.byType(Divider).first);

    // When a position tick arrives, nothing the sheet renders changed.
    fake.emitPosition(const Duration(seconds: 5));
    await tester.pump();

    // Then the sheet is not rebuilt.
    expect(
      identical(tester.widget<Divider>(find.byType(Divider).first), divider),
      isTrue,
    );

    // And a field the sheet does render (the loop mode) still rebuilds it.
    await controller.setQueueMode(PlaybackQueueMode.loop);
    await tester.pump();
    expect(
      identical(tester.widget<Divider>(find.byType(Divider).first), divider),
      isFalse,
    );
  });
}
