import 'package:app/l10n/creator_audience_count_resolver.dart';
import 'package:app/providers/creator_audience_count_provider.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

/// Wraps [child] with the resolvers the application root registers.
///
/// A widget test that renders source-owned copy has to build the same dispatch
/// as production; without it the widget falls back to neutral copy and the test
/// proves nothing about the source term.
Widget withSourceLocalizationResolvers(Widget child) =>
    Provider<CreatorAudienceCountResolver>.value(
      value: creatorAudienceCountResolver,
      child: child,
    );
