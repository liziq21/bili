import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_debug_overlay/flutter_debug_overlay.dart';
import 'package:http/io_client.dart' as http;
import 'package:logging/logging.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'datastore/preferences_data_source.dart';
import 'domain/data_source_config.dart';
import 'design/design.dart';
import 'feature/search/search_label_resolver.dart';
import 'l10n/creator_audience_count_resolver.dart';
import 'l10n/source_name_resolver.dart';
import 'providers/bloc_providers.dart';
import 'providers/creator_audience_count_provider.dart';
import 'providers/media_sources_provider.dart';
import 'providers/repo_providers.dart';
import 'providers/search_label_provider.dart';
import 'providers/source_name_provider.dart';
import 'routing/source_link_navigation.dart';

export 'app_scaffold.dart' show $styles;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  initDebugOverlayBridge();
  final sourceClients = createSourceClients();
  final dataSourceConfig = await _loadDataSourceConfig();

  // Resolve the platform palette before the first frame. Letting
  // `DynamicColorBuilder` fetch it later repaints the whole app from the brand
  // palette to the system palette after the user's first interaction.
  final dynamicSchemes = await _resolveStartupSchemes();

  // Security Hardening: Mask detailed exception payloads and stack traces in release
  // builds to prevent exposing sensitive internal state or credentials to end users.
  ErrorWidget.builder = (details) => SingleChildScrollView(
    padding: const EdgeInsets.all(12),
    child: Text(
      kReleaseMode
          ? 'A rendering error occurred.'
          : 'Build error: ${details.exception}\n\n${details.stack}',
      textDirection: TextDirection.ltr,
    ),
  );

  runApp(
    Provider<DataSourceConfig>.value(
      value: dataSourceConfig,
      child: MultiRepositoryProvider(
        providers: repoProviders,
        child: MultiBlocProvider(
          providers: blocProviders,
          child: Provider<MediaSourceCatalog>.value(
            value: createDefaultMediaSourceCatalog(sourceClients),
            child: Provider<ExternalLinkLauncher>.value(
              value: const UrlLauncherExternalLinkLauncher(),
              child: Provider<SearchLabelResolver>.value(
                value: searchLabelResolver,
                child: Provider<SourceNameResolver>.value(
                  value: sourceNameResolver,
                  child: Provider<CreatorAudienceCountResolver>.value(
                    value: creatorAudienceCountResolver,
                    child: App(dynamicSchemes: dynamicSchemes),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  if (kIsWeb) {
    SemanticsBinding.instance.ensureSemantics();
  }
}

/// Reads the persisted data-source configuration once at startup.
///
/// The composition root needs a synchronous snapshot to compute effective
/// capabilities. Unreadable preferences keep the all-enabled defaults.
Future<DataSourceConfig> _loadDataSourceConfig() async {
  final preferences = PreferencesDataSource();
  try {
    return await DataSourceConfig.loadOrDefault(preferences);
  } finally {
    preferences.dispose();
  }
}

/// Skips the platform palette lookup when the user turned dynamic color off.
///
/// Reading the preference first avoids a startup wait whose result
/// [ThemeWrapper] would discard, and the lookup shares the remaining budget.
Future<DynamicColorSchemes> _resolveStartupSchemes() async {
  final stopwatch = Stopwatch()..start();
  try {
    final enabled = await SharedPreferencesAsync()
        .getBool(PreferencesKey.useDynamicColor.name)
        .timeout(dynamicColorBudget);
    if (enabled == false) {
      return const DynamicColorSchemes();
    }
  } on Object {
    // Unreadable preferences keep the default: dynamic color on.
  }
  final left = dynamicColorBudget - stopwatch.elapsed;
  return resolveDynamicColorSchemes(
    budget: left.isNegative ? Duration.zero : left,
  );
}

/// Creates the HTTP clients owned by the app root and injected into sources.
///
/// Release builds keep a plain client; debug builds wrap it in [HttpLogClient]
/// so request and response logs reach the debug overlay. Sources never close
/// these clients, so one instance per source can serve every route scope.
SourceClients createSourceClients() {
  if (kReleaseMode) {
    return SourceClients(bilibili: http.IOClient(), youtube: http.IOClient());
  }
  return SourceClients(
    bilibili: HttpLogClient(App.httpBucket, http.IOClient()),
    youtube: HttpLogClient(App.httpBucket, http.IOClient()),
  );
}

void initDebugOverlayBridge() {
  // Security Hardening: Ensure DebugOverlay and HttpLogClient interceptors are
  // disabled in production release builds to prevent exposing internal logs,
  // stack traces, and network request/response payloads to end users or
  // background screen recordings.
  if (kReleaseMode) {
    DebugOverlay.enabled = false;
    return;
  }

  DebugOverlay.enabled = true;

  PlatformDispatcher.instance.onError = (exception, stackTrace) {
    App.logBucket.add(
      LogEvent(
        level: LogLevel.fatal,
        message: 'Unhandled Exception',
        error: exception,
        stackTrace: stackTrace,
      ),
    );
    return false;
  };

  // Rendering Exceptions.
  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    App.logBucket.add(
      LogEvent(
        level: LogLevel.fatal,
        message: details.exceptionAsString(),
        error: (kDebugMode
            ? details.toDiagnosticsNode().toStringDeep()
            : details.exception.toString()),
        stackTrace: details.stack,
      ),
    );
  };

  Logger.root.level = Level.ALL; // defaults to Level.INFO
  Logger.root.onRecord.listen((record) {
    // ignore: omit_local_variable_types
    final LogLevel? level = switch (record.level) {
      Level.OFF => .off,
      Level.FINEST || .FINER => .trace,
      Level.FINE || .SHOUT => .debug,
      Level.CONFIG || .INFO => .info,
      Level.WARNING => .warning,
      Level.SEVERE => .error,
      Level.ALL => .all,
      _ => null,
    };

    if (level == null) return;
    App.logBucket.add(
      LogEvent(
        level: level,
        message: '${record.loggerName} ${record.message}',
        error: record.error,
        stackTrace: record.stackTrace,
        time: record.time,
      ),
    );
  });
}
