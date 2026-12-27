import 'package:app/domain/content_filter_rules_repository.dart';
import 'package:app/feature/video/bloc/video_bloc.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

/// A [VideoBloc] that never starts work; tests drive state directly.
class FakeVideoBloc(super.initialState)
    extends Cubit<VideoState>
    implements VideoBloc {
  @override
  final Duration detailTimeout = const Duration(seconds: 30);

  @override
  ContentFilterRulesRepository? get contentFilterRulesRepository => null;

  @override
  void add(VideoEvent event) {}

  @override
  void on<E extends VideoEvent>(
    EventHandler<E, VideoState> handler, {
    EventTransformer<E>? transformer,
  }) {}

  @override
  void onDone(VideoEvent event, [Object? error, StackTrace? stackTrace]) {}

  @override
  void onEvent(VideoEvent event) {}

  @override
  void onTransition(Transition<VideoEvent, VideoState> transition) {}

  /// Pushes a new state, e.g. chapters arriving later.
  void publish(VideoState state) => emit(state);
}
