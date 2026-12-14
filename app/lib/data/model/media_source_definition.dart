import 'package:data/data.dart';
import 'package:equatable/equatable.dart';
import 'package:meta/meta.dart';

/// A description of a source that can be created for a route scope.
///
/// This is deliberately not a live [MediaSource]. Keeping factories in the
/// catalog prevents the application root from creating network clients that
/// it does not own and makes an empty catalog a valid application state.
///
/// The value type lives in `data/model/` so shared UI can consume it without
/// importing the composition root.
@immutable
class const MediaSourceDefinition({
  required final String id,
  required final String fallbackName,
  required final MediaSource Function() create,
}) extends Equatable {
  @override
  List<Object?> get props => [id, fallbackName, create];
}
