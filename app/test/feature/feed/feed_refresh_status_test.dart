import 'package:app/design/app_icons.dart';
import 'package:app/domain/feed_refresh_report.dart';
import 'package:app/feature/feed/feed_state.dart';
import 'package:app/feature/feed/widgets/feed_refresh_status.dart';
import 'package:app/l10n/localization_file/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<AppLocalizations> _pump(
  WidgetTester tester,
  FeedState state, {
  ValueChanged<String>? onRetrySource,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('zh'),
      home: Scaffold(
        body: FeedRefreshStatus(
          state: state,
          sourceLabel: (sourceId) => switch (sourceId) {
            'bilibili' => 'Bilibili',
            _ => sourceId,
          },
          onRetrySource: onRetrySource ?? (_) {},
        ),
      ),
    ),
  );
  return AppLocalizations.of(tester.element(find.byType(FeedRefreshStatus)))!;
}

/// 状态条标题必须是唯一的实时区域：读屏靠它得知刷新结果，且同一句只能出现一次。
void _expectLiveRegion(WidgetTester tester, String label) {
  final finder = find.bySemanticsLabel(label);
  expect(finder, findsOneWidget);
  final data = tester.getSemantics(finder).getSemanticsData();
  expect(data.flagsCollection.isLiveRegion, isTrue);
}

void main() {
  testWidgets('shows progress while a refresh is running', (tester) async {
    // Given a refresh that has not finished yet.
    final l10n = await _pump(tester, const FeedState(isRefreshing: true));

    // Then the strip says so instead of claiming the feed is up to date.
    expect(find.text(l10n.feedRefreshInProgress), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('reports how many entries a refresh added', (tester) async {
    // Given a refresh that brought two new entries.
    final l10n = await _pump(
      tester,
      FeedState(
        refreshReport: FeedRefreshReport(
          outcomes: const [
            FeedSourceRefreshOutcome(
              sourceId: 'bilibili',
              status: FeedSourceRefreshStatus.updated,
              newEntryCount: 2,
            ),
          ],
          completedAt: DateTime.now(),
        ),
        lastRefreshAt: DateTime.now(),
      ),
    );

    // Then the count is visible and nothing looks broken.
    expect(find.text(l10n.feedRefreshUpdated(2)), findsOneWidget);
    expect(find.byIcon(AppIcons.cloudOff), findsNothing);
  });

  testWidgets('says the feed is up to date when nothing changed', (
    tester,
  ) async {
    // Given a refresh with no new entries.
    final l10n = await _pump(
      tester,
      FeedState(
        refreshReport: const FeedRefreshReport(
          outcomes: [
            FeedSourceRefreshOutcome(
              sourceId: 'bilibili',
              status: FeedSourceRefreshStatus.noUpdate,
            ),
          ],
        ),
      ),
    );

    // Then the strip reads as "already up to date", not as an empty state.
    expect(find.text(l10n.feedRefreshUpToDate), findsOneWidget);
  });

  testWidgets(
    'does not say up to date when no source actually issued a request',
    (tester) async {
      // Given a refresh where every source had no subscriptions or was
      // unsupported.
      final l10n = await _pump(
        tester,
        const FeedState(
          refreshReport: FeedRefreshReport(
            outcomes: [
              FeedSourceRefreshOutcome(
                sourceId: 'bilibili',
                status: FeedSourceRefreshStatus.noSubscriptions,
              ),
              FeedSourceRefreshOutcome(
                sourceId: 'youtube',
                status: FeedSourceRefreshStatus.unsupported,
              ),
            ],
          ),
        ),
      );

      // Then the strip must not claim the feed is up to date.
      expect(find.text(l10n.feedRefreshUpToDate), findsNothing);
    },
  );

  testWidgets('lists a failed source with its own retry action', (
    tester,
  ) async {
    // Given one source that failed and one that did not.
    final retried = <String>[];
    final l10n = await _pump(
      tester,
      const FeedState(
        refreshReport: FeedRefreshReport(
          outcomes: [
            FeedSourceRefreshOutcome(
              sourceId: 'bilibili',
              status: FeedSourceRefreshStatus.noUpdate,
            ),
            FeedSourceRefreshOutcome(
              sourceId: 'youtube',
              status: FeedSourceRefreshStatus.failed,
            ),
          ],
        ),
      ),
      onRetrySource: retried.add,
    );

    // Then only the failed source gets a row, and its retry targets it.
    expect(find.text(l10n.feedRefreshPartialFailure(1)), findsOneWidget);
    expect(find.text('youtube'), findsOneWidget);
    expect(find.text('Bilibili'), findsNothing);

    await tester.tap(find.byTooltip(l10n.feedRefreshRetrySource('youtube')));
    expect(retried, ['youtube']);
  });

  testWidgets('lists a partially failed source with its own retry action', (
    tester,
  ) async {
    // Given a source that refreshed some channels and failed others.
    final retried = <String>[];
    final l10n = await _pump(
      tester,
      const FeedState(
        refreshReport: FeedRefreshReport(
          outcomes: [
            FeedSourceRefreshOutcome(
              sourceId: 'bilibili',
              status: FeedSourceRefreshStatus.noUpdate,
            ),
            FeedSourceRefreshOutcome(
              sourceId: 'youtube',
              status: FeedSourceRefreshStatus.partiallyFailed,
              newEntryCount: 3,
            ),
          ],
        ),
      ),
      onRetrySource: retried.add,
    );

    // Then the incomplete source keeps its retry entry instead of being
    // reported as fully refreshed.
    expect(find.text(l10n.feedRefreshPartialFailure(1)), findsOneWidget);
    expect(find.text('youtube'), findsOneWidget);

    await tester.tap(find.byTooltip(l10n.feedRefreshRetrySource('youtube')));
    expect(retried, ['youtube']);
  });

  testWidgets('replaces the retry icon with progress while retrying', (
    tester,
  ) async {
    // Given a source whose retry is already in flight.
    await _pump(
      tester,
      const FeedState(
        refreshReport: FeedRefreshReport(
          outcomes: [
            FeedSourceRefreshOutcome(
              sourceId: 'youtube',
              status: FeedSourceRefreshStatus.failed,
            ),
          ],
        ),
        retryingSourceIds: {'youtube'},
      ),
    );

    // Then the row shows progress and cannot be tapped twice.
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.byIcon(AppIcons.refresh), findsNothing);
  });

  testWidgets('stays out of the way before the first refresh', (tester) async {
    // Given a feed that has not refreshed yet.
    await _pump(tester, const FeedState());

    // Then no strip is rendered at all.
    expect(find.byType(FeedRefreshStatus), findsOneWidget);
    expect(find.textContaining('上次更新'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('announces refresh progress and its result as one live region', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    try {
      // Given a refresh that has not finished yet.
      final l10n = await _pump(tester, const FeedState(isRefreshing: true));

      // Then the strip exposes the progress copy through a live region, and
      // the inner text does not add a second node with the same sentence.
      _expectLiveRegion(tester, l10n.feedRefreshInProgress);

      // When the refresh finishes with two new entries.
      await _pump(
        tester,
        FeedState(
          refreshReport: FeedRefreshReport(
            outcomes: const [
              FeedSourceRefreshOutcome(
                sourceId: 'bilibili',
                status: FeedSourceRefreshStatus.updated,
                newEntryCount: 2,
              ),
            ],
            completedAt: DateTime.now(),
          ),
          lastRefreshAt: DateTime.now(),
        ),
      );

      // Then the same live region carries the result instead of the stale copy.
      _expectLiveRegion(tester, l10n.feedRefreshUpdated(2));
      expect(find.bySemanticsLabel(l10n.feedRefreshInProgress), findsNothing);
    } finally {
      semantics.dispose();
    }
  });

  testWidgets(
    'announces failed sources without swallowing their retry actions',
    (tester) async {
      final semantics = tester.ensureSemantics();
      try {
        // Given one source that failed and one that did not.
        final l10n = await _pump(
          tester,
          const FeedState(
            refreshReport: FeedRefreshReport(
              outcomes: [
                FeedSourceRefreshOutcome(
                  sourceId: 'bilibili',
                  status: FeedSourceRefreshStatus.noUpdate,
                ),
                FeedSourceRefreshOutcome(
                  sourceId: 'youtube',
                  status: FeedSourceRefreshStatus.failed,
                ),
              ],
            ),
          ),
        );

        // Then the failure notice is the live region …
        _expectLiveRegion(tester, l10n.feedRefreshPartialFailure(1));
        // … and it does not absorb the per-source retry row below it: the row
        // keeps its own label and the button stays a named, activatable control.
        expect(find.bySemanticsLabel('youtube'), findsOneWidget);
        expect(
          tester.getSemantics(
            find.widgetWithIcon(IconButton, AppIcons.refresh),
          ),
          containsSemantics(
            tooltip: l10n.feedRefreshRetrySource('youtube'),
            isButton: true,
            hasTapAction: true,
          ),
        );
      } finally {
        semantics.dispose();
      }
    },
  );
}
