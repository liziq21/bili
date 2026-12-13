import 'dart:ui' show SemanticsAction;

import 'package:app/feature/video/common_widgets/video_player_placeholder.dart';
import 'package:app/l10n/localization_file/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'VideoPlayerPlaceholder renders accessibility tooltips correctly',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: VideoPlayerPlaceholder(title: '测试视频')),
        ),
      );

      // Verify tooltips exist for action buttons
      expect(find.byTooltip('Back'), findsOneWidget);
      expect(find.byTooltip('Play'), findsNWidgets(2));
      expect(find.byTooltip('Switch source'), findsOneWidget);
      expect(find.byTooltip('Fullscreen'), findsOneWidget);

      // Tap play button and verify tooltips update to 'Pause'
      await tester.tap(find.byTooltip('Play').first);
      await tester.pump();

      expect(find.byTooltip('Pause'), findsNWidgets(2));
    },
  );

  testWidgets(
    'VideoPlayerPlaceholder renders slider progress semantics correctly',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: VideoPlayerPlaceholder(title: '测试视频')),
        ),
      );

      final semantics = tester.ensureSemantics();
      await tester.pump();

      final data = tester.getSemantics(find.byType(Slider)).getSemanticsData();
      expect(data.label, 'Progress');
      expect(data.value, '25%');
      expect(data.hasAction(SemanticsAction.increase), isTrue);
      expect(data.hasAction(SemanticsAction.decrease), isTrue);
      semantics.dispose();

      final slider = tester.widget<Slider>(find.byType(Slider));
      expect(slider.semanticFormatterCallback, isNotNull);
      expect(slider.semanticFormatterCallback!(slider.value), '25%');
      expect(slider.semanticFormatterCallback!(0.75), '75%');
    },
  );

  testWidgets('quality menu switches the displayed quality label', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [
          ...AppLocalizations.localizationsDelegates,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: const Scaffold(body: VideoPlayerPlaceholder(title: '测试视频')),
      ),
    );

    expect(find.text('4K 60FPS'), findsOneWidget);

    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1080P high bitrate').last);
    await tester.pumpAndSettle();

    expect(find.text('1080P high bitrate'), findsOneWidget);
    expect(find.text('1080P'), findsNothing);
    expect(find.text('4K 60FPS'), findsNothing);
  });
}
