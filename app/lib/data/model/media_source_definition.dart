import 'package:data/data.dart';
import 'package:equatable/equatable.dart';
import 'package:meta/meta.dart';

/// A description of a source that can be created for a route scope.
///
/// This is deliberately not a live [MediaSource]: the catalog holds factories
/// only, so an empty catalog is a valid application state and no source exists
/// until a route scope asks for one. The composition root that builds the
/// catalog binds the HTTP clients each factory needs, so a created source
/// receives its transport through its constructor instead of a global.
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
