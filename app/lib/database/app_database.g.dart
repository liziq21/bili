// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_database.dart';

// ignore_for_file: type=lint
class $RecentSearchQueryTable extends RecentSearchQuery
    with TableInfo<$RecentSearchQueryTable, RecentSearchQueryEntity> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $RecentSearchQueryTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _queryMeta = const VerificationMeta('query');
  @override
  late final GeneratedColumn<String> query = GeneratedColumn<String>(
    'query',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _queriedDateMeta = const VerificationMeta(
    'queriedDate',
  );
  @override
  late final GeneratedColumn<DateTime> queriedDate = GeneratedColumn<DateTime>(
    'queried_date',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
    defaultValue: currentDateAndTime,
  );
  @override
  List<GeneratedColumn> get $columns => [query, queriedDate];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'recent_search_query';
  @override
  VerificationContext validateIntegrity(
    Insertable<RecentSearchQueryEntity> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('query')) {
      context.handle(
        _queryMeta,
        query.isAcceptableOrUnknown(data['query']!, _queryMeta),
      );
    } else if (isInserting) {
      context.missing(_queryMeta);
    }
    if (data.containsKey('queried_date')) {
      context.handle(
        _queriedDateMeta,
        queriedDate.isAcceptableOrUnknown(
          data['queried_date']!,
          _queriedDateMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {query};
  @override
  RecentSearchQueryEntity map(
    Map<String, dynamic> data, {
    String? tablePrefix,
  }) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return RecentSearchQueryEntity(
      query: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}query'],
      )!,
      queriedDate: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}queried_date'],
      )!,
    );
  }

  @override
  $RecentSearchQueryTable createAlias(String alias) {
    return $RecentSearchQueryTable(attachedDatabase, alias);
  }
}

class RecentSearchQueryEntity extends DataClass
    implements Insertable<RecentSearchQueryEntity> {
  final String query;
  final DateTime queriedDate;
  const RecentSearchQueryEntity({
    required this.query,
    required this.queriedDate,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['query'] = Variable<String>(query);
    map['queried_date'] = Variable<DateTime>(queriedDate);
    return map;
  }

  RecentSearchQueryCompanion toCompanion(bool nullToAbsent) {
    return RecentSearchQueryCompanion(
      query: Value(query),
      queriedDate: Value(queriedDate),
    );
  }

  factory RecentSearchQueryEntity.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return RecentSearchQueryEntity(
      query: serializer.fromJson<String>(json['query']),
      queriedDate: serializer.fromJson<DateTime>(json['queriedDate']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'query': serializer.toJson<String>(query),
      'queriedDate': serializer.toJson<DateTime>(queriedDate),
    };
  }

  RecentSearchQueryEntity copyWith({String? query, DateTime? queriedDate}) =>
      RecentSearchQueryEntity(
        query: query ?? this.query,
        queriedDate: queriedDate ?? this.queriedDate,
      );
  RecentSearchQueryEntity copyWithCompanion(RecentSearchQueryCompanion data) {
    return RecentSearchQueryEntity(
      query: data.query.present ? data.query.value : this.query,
      queriedDate: data.queriedDate.present
          ? data.queriedDate.value
          : this.queriedDate,
    );
  }

  @override
  String toString() {
    return (StringBuffer('RecentSearchQueryEntity(')
          ..write('query: $query, ')
          ..write('queriedDate: $queriedDate')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(query, queriedDate);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is RecentSearchQueryEntity &&
          other.query == this.query &&
          other.queriedDate == this.queriedDate);
}

class RecentSearchQueryCompanion
    extends UpdateCompanion<RecentSearchQueryEntity> {
  final Value<String> query;
  final Value<DateTime> queriedDate;
  final Value<int> rowid;
  const RecentSearchQueryCompanion({
    this.query = const Value.absent(),
    this.queriedDate = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  RecentSearchQueryCompanion.insert({
    required String query,
    this.queriedDate = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : query = Value(query);
  static Insertable<RecentSearchQueryEntity> custom({
    Expression<String>? query,
    Expression<DateTime>? queriedDate,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (query != null) 'query': query,
      if (queriedDate != null) 'queried_date': queriedDate,
      if (rowid != null) 'rowid': rowid,
    });
  }

  RecentSearchQueryCompanion copyWith({
    Value<String>? query,
    Value<DateTime>? queriedDate,
    Value<int>? rowid,
  }) {
    return RecentSearchQueryCompanion(
      query: query ?? this.query,
      queriedDate: queriedDate ?? this.queriedDate,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (query.present) {
      map['query'] = Variable<String>(query.value);
    }
    if (queriedDate.present) {
      map['queried_date'] = Variable<DateTime>(queriedDate.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('RecentSearchQueryCompanion(')
          ..write('query: $query, ')
          ..write('queriedDate: $queriedDate, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $MediaTable extends Media with TableInfo<$MediaTable, MediaEntity> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $MediaTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _internalIdMeta = const VerificationMeta(
    'internalId',
  );
  @override
  late final GeneratedColumn<int> internalId = GeneratedColumn<int>(
    'internal_id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _sourceIdMeta = const VerificationMeta(
    'sourceId',
  );
  @override
  late final GeneratedColumn<String> sourceId = GeneratedColumn<String>(
    'source_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _originalIdMeta = const VerificationMeta(
    'originalId',
  );
  @override
  late final GeneratedColumn<String> originalId = GeneratedColumn<String>(
    'original_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  @override
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
    'title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _urlMeta = const VerificationMeta('url');
  @override
  late final GeneratedColumn<String> url = GeneratedColumn<String>(
    'url',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _thumbnailUrlMeta = const VerificationMeta(
    'thumbnailUrl',
  );
  @override
  late final GeneratedColumn<String> thumbnailUrl = GeneratedColumn<String>(
    'thumbnail_url',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _creatorProfileNameMeta =
      const VerificationMeta('creatorProfileName');
  @override
  late final GeneratedColumn<String> creatorProfileName =
      GeneratedColumn<String>(
        'creator_profile_name',
        aliasedName,
        true,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _creatorProfileIdMeta = const VerificationMeta(
    'creatorProfileId',
  );
  @override
  late final GeneratedColumn<String> creatorProfileId = GeneratedColumn<String>(
    'creator_profile_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _uploadDateMeta = const VerificationMeta(
    'uploadDate',
  );
  @override
  late final GeneratedColumn<DateTime> uploadDate = GeneratedColumn<DateTime>(
    'upload_date',
    aliasedName,
    true,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _typeMeta = const VerificationMeta('type');
  @override
  late final GeneratedColumn<String> type = GeneratedColumn<String>(
    'type',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    internalId,
    sourceId,
    originalId,
    title,
    url,
    thumbnailUrl,
    creatorProfileName,
    creatorProfileId,
    uploadDate,
    type,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'media';
  @override
  VerificationContext validateIntegrity(
    Insertable<MediaEntity> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('internal_id')) {
      context.handle(
        _internalIdMeta,
        internalId.isAcceptableOrUnknown(data['internal_id']!, _internalIdMeta),
      );
    }
    if (data.containsKey('source_id')) {
      context.handle(
        _sourceIdMeta,
        sourceId.isAcceptableOrUnknown(data['source_id']!, _sourceIdMeta),
      );
    } else if (isInserting) {
      context.missing(_sourceIdMeta);
    }
    if (data.containsKey('original_id')) {
      context.handle(
        _originalIdMeta,
        originalId.isAcceptableOrUnknown(data['original_id']!, _originalIdMeta),
      );
    } else if (isInserting) {
      context.missing(_originalIdMeta);
    }
    if (data.containsKey('title')) {
      context.handle(
        _titleMeta,
        title.isAcceptableOrUnknown(data['title']!, _titleMeta),
      );
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('url')) {
      context.handle(
        _urlMeta,
        url.isAcceptableOrUnknown(data['url']!, _urlMeta),
      );
    } else if (isInserting) {
      context.missing(_urlMeta);
    }
    if (data.containsKey('thumbnail_url')) {
      context.handle(
        _thumbnailUrlMeta,
        thumbnailUrl.isAcceptableOrUnknown(
          data['thumbnail_url']!,
          _thumbnailUrlMeta,
        ),
      );
    }
    if (data.containsKey('creator_profile_name')) {
      context.handle(
        _creatorProfileNameMeta,
        creatorProfileName.isAcceptableOrUnknown(
          data['creator_profile_name']!,
          _creatorProfileNameMeta,
        ),
      );
    }
    if (data.containsKey('creator_profile_id')) {
      context.handle(
        _creatorProfileIdMeta,
        creatorProfileId.isAcceptableOrUnknown(
          data['creator_profile_id']!,
          _creatorProfileIdMeta,
        ),
      );
    }
    if (data.containsKey('upload_date')) {
      context.handle(
        _uploadDateMeta,
        uploadDate.isAcceptableOrUnknown(data['upload_date']!, _uploadDateMeta),
      );
    }
    if (data.containsKey('type')) {
      context.handle(
        _typeMeta,
        type.isAcceptableOrUnknown(data['type']!, _typeMeta),
      );
    } else if (isInserting) {
      context.missing(_typeMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {internalId};
  @override
  List<Set<GeneratedColumn>> get uniqueKeys => [
    {sourceId, type, originalId},
  ];
  @override
  MediaEntity map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return MediaEntity(
      internalId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}internal_id'],
      )!,
      sourceId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}source_id'],
      )!,
      originalId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}original_id'],
      )!,
      title: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}title'],
      )!,
      url: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}url'],
      )!,
      thumbnailUrl: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}thumbnail_url'],
      ),
      creatorProfileName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}creator_profile_name'],
      ),
      creatorProfileId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}creator_profile_id'],
      ),
      uploadDate: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}upload_date'],
      ),
      type: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}type'],
      )!,
    );
  }

  @override
  $MediaTable createAlias(String alias) {
    return $MediaTable(attachedDatabase, alias);
  }
}

class MediaEntity extends DataClass implements Insertable<MediaEntity> {
  final int internalId;
  final String sourceId;
  final String originalId;
  final String title;
  final String url;
  final String? thumbnailUrl;
  final String? creatorProfileName;
  final String? creatorProfileId;
  final DateTime? uploadDate;
  final String type;
  const MediaEntity({
    required this.internalId,
    required this.sourceId,
    required this.originalId,
    required this.title,
    required this.url,
    this.thumbnailUrl,
    this.creatorProfileName,
    this.creatorProfileId,
    this.uploadDate,
    required this.type,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['internal_id'] = Variable<int>(internalId);
    map['source_id'] = Variable<String>(sourceId);
    map['original_id'] = Variable<String>(originalId);
    map['title'] = Variable<String>(title);
    map['url'] = Variable<String>(url);
    if (!nullToAbsent || thumbnailUrl != null) {
      map['thumbnail_url'] = Variable<String>(thumbnailUrl);
    }
    if (!nullToAbsent || creatorProfileName != null) {
      map['creator_profile_name'] = Variable<String>(creatorProfileName);
    }
    if (!nullToAbsent || creatorProfileId != null) {
      map['creator_profile_id'] = Variable<String>(creatorProfileId);
    }
    if (!nullToAbsent || uploadDate != null) {
      map['upload_date'] = Variable<DateTime>(uploadDate);
    }
    map['type'] = Variable<String>(type);
    return map;
  }

  MediaCompanion toCompanion(bool nullToAbsent) {
    return MediaCompanion(
      internalId: Value(internalId),
      sourceId: Value(sourceId),
      originalId: Value(originalId),
      title: Value(title),
      url: Value(url),
      thumbnailUrl: thumbnailUrl == null && nullToAbsent
          ? const Value.absent()
          : Value(thumbnailUrl),
      creatorProfileName: creatorProfileName == null && nullToAbsent
          ? const Value.absent()
          : Value(creatorProfileName),
      creatorProfileId: creatorProfileId == null && nullToAbsent
          ? const Value.absent()
          : Value(creatorProfileId),
      uploadDate: uploadDate == null && nullToAbsent
          ? const Value.absent()
          : Value(uploadDate),
      type: Value(type),
    );
  }

  factory MediaEntity.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return MediaEntity(
      internalId: serializer.fromJson<int>(json['internalId']),
      sourceId: serializer.fromJson<String>(json['sourceId']),
      originalId: serializer.fromJson<String>(json['originalId']),
      title: serializer.fromJson<String>(json['title']),
      url: serializer.fromJson<String>(json['url']),
      thumbnailUrl: serializer.fromJson<String?>(json['thumbnailUrl']),
      creatorProfileName: serializer.fromJson<String?>(
        json['creatorProfileName'],
      ),
      creatorProfileId: serializer.fromJson<String?>(json['creatorProfileId']),
      uploadDate: serializer.fromJson<DateTime?>(json['uploadDate']),
      type: serializer.fromJson<String>(json['type']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'internalId': serializer.toJson<int>(internalId),
      'sourceId': serializer.toJson<String>(sourceId),
      'originalId': serializer.toJson<String>(originalId),
      'title': serializer.toJson<String>(title),
      'url': serializer.toJson<String>(url),
      'thumbnailUrl': serializer.toJson<String?>(thumbnailUrl),
      'creatorProfileName': serializer.toJson<String?>(creatorProfileName),
      'creatorProfileId': serializer.toJson<String?>(creatorProfileId),
      'uploadDate': serializer.toJson<DateTime?>(uploadDate),
      'type': serializer.toJson<String>(type),
    };
  }

  MediaEntity copyWith({
    int? internalId,
    String? sourceId,
    String? originalId,
    String? title,
    String? url,
    Value<String?> thumbnailUrl = const Value.absent(),
    Value<String?> creatorProfileName = const Value.absent(),
    Value<String?> creatorProfileId = const Value.absent(),
    Value<DateTime?> uploadDate = const Value.absent(),
    String? type,
  }) => MediaEntity(
    internalId: internalId ?? this.internalId,
    sourceId: sourceId ?? this.sourceId,
    originalId: originalId ?? this.originalId,
    title: title ?? this.title,
    url: url ?? this.url,
    thumbnailUrl: thumbnailUrl.present ? thumbnailUrl.value : this.thumbnailUrl,
    creatorProfileName: creatorProfileName.present
        ? creatorProfileName.value
        : this.creatorProfileName,
    creatorProfileId: creatorProfileId.present
        ? creatorProfileId.value
        : this.creatorProfileId,
    uploadDate: uploadDate.present ? uploadDate.value : this.uploadDate,
    type: type ?? this.type,
  );
  MediaEntity copyWithCompanion(MediaCompanion data) {
    return MediaEntity(
      internalId: data.internalId.present
          ? data.internalId.value
          : this.internalId,
      sourceId: data.sourceId.present ? data.sourceId.value : this.sourceId,
      originalId: data.originalId.present
          ? data.originalId.value
          : this.originalId,
      title: data.title.present ? data.title.value : this.title,
      url: data.url.present ? data.url.value : this.url,
      thumbnailUrl: data.thumbnailUrl.present
          ? data.thumbnailUrl.value
          : this.thumbnailUrl,
      creatorProfileName: data.creatorProfileName.present
          ? data.creatorProfileName.value
          : this.creatorProfileName,
      creatorProfileId: data.creatorProfileId.present
          ? data.creatorProfileId.value
          : this.creatorProfileId,
      uploadDate: data.uploadDate.present
          ? data.uploadDate.value
          : this.uploadDate,
      type: data.type.present ? data.type.value : this.type,
    );
  }

  @override
  String toString() {
    return (StringBuffer('MediaEntity(')
          ..write('internalId: $internalId, ')
          ..write('sourceId: $sourceId, ')
          ..write('originalId: $originalId, ')
          ..write('title: $title, ')
          ..write('url: $url, ')
          ..write('thumbnailUrl: $thumbnailUrl, ')
          ..write('creatorProfileName: $creatorProfileName, ')
          ..write('creatorProfileId: $creatorProfileId, ')
          ..write('uploadDate: $uploadDate, ')
          ..write('type: $type')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    internalId,
    sourceId,
    originalId,
    title,
    url,
    thumbnailUrl,
    creatorProfileName,
    creatorProfileId,
    uploadDate,
    type,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is MediaEntity &&
          other.internalId == this.internalId &&
          other.sourceId == this.sourceId &&
          other.originalId == this.originalId &&
          other.title == this.title &&
          other.url == this.url &&
          other.thumbnailUrl == this.thumbnailUrl &&
          other.creatorProfileName == this.creatorProfileName &&
          other.creatorProfileId == this.creatorProfileId &&
          other.uploadDate == this.uploadDate &&
          other.type == this.type);
}

class MediaCompanion extends UpdateCompanion<MediaEntity> {
  final Value<int> internalId;
  final Value<String> sourceId;
  final Value<String> originalId;
  final Value<String> title;
  final Value<String> url;
  final Value<String?> thumbnailUrl;
  final Value<String?> creatorProfileName;
  final Value<String?> creatorProfileId;
  final Value<DateTime?> uploadDate;
  final Value<String> type;
  const MediaCompanion({
    this.internalId = const Value.absent(),
    this.sourceId = const Value.absent(),
    this.originalId = const Value.absent(),
    this.title = const Value.absent(),
    this.url = const Value.absent(),
    this.thumbnailUrl = const Value.absent(),
    this.creatorProfileName = const Value.absent(),
    this.creatorProfileId = const Value.absent(),
    this.uploadDate = const Value.absent(),
    this.type = const Value.absent(),
  });
  MediaCompanion.insert({
    this.internalId = const Value.absent(),
    required String sourceId,
    required String originalId,
    required String title,
    required String url,
    this.thumbnailUrl = const Value.absent(),
    this.creatorProfileName = const Value.absent(),
    this.creatorProfileId = const Value.absent(),
    this.uploadDate = const Value.absent(),
    required String type,
  }) : sourceId = Value(sourceId),
       originalId = Value(originalId),
       title = Value(title),
       url = Value(url),
       type = Value(type);
  static Insertable<MediaEntity> custom({
    Expression<int>? internalId,
    Expression<String>? sourceId,
    Expression<String>? originalId,
    Expression<String>? title,
    Expression<String>? url,
    Expression<String>? thumbnailUrl,
    Expression<String>? creatorProfileName,
    Expression<String>? creatorProfileId,
    Expression<DateTime>? uploadDate,
    Expression<String>? type,
  }) {
    return RawValuesInsertable({
      if (internalId != null) 'internal_id': internalId,
      if (sourceId != null) 'source_id': sourceId,
      if (originalId != null) 'original_id': originalId,
      if (title != null) 'title': title,
      if (url != null) 'url': url,
      if (thumbnailUrl != null) 'thumbnail_url': thumbnailUrl,
      if (creatorProfileName != null)
        'creator_profile_name': creatorProfileName,
      if (creatorProfileId != null) 'creator_profile_id': creatorProfileId,
      if (uploadDate != null) 'upload_date': uploadDate,
      if (type != null) 'type': type,
    });
  }

  MediaCompanion copyWith({
    Value<int>? internalId,
    Value<String>? sourceId,
    Value<String>? originalId,
    Value<String>? title,
    Value<String>? url,
    Value<String?>? thumbnailUrl,
    Value<String?>? creatorProfileName,
    Value<String?>? creatorProfileId,
    Value<DateTime?>? uploadDate,
    Value<String>? type,
  }) {
    return MediaCompanion(
      internalId: internalId ?? this.internalId,
      sourceId: sourceId ?? this.sourceId,
      originalId: originalId ?? this.originalId,
      title: title ?? this.title,
      url: url ?? this.url,
      thumbnailUrl: thumbnailUrl ?? this.thumbnailUrl,
      creatorProfileName: creatorProfileName ?? this.creatorProfileName,
      creatorProfileId: creatorProfileId ?? this.creatorProfileId,
      uploadDate: uploadDate ?? this.uploadDate,
      type: type ?? this.type,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (internalId.present) {
      map['internal_id'] = Variable<int>(internalId.value);
    }
    if (sourceId.present) {
      map['source_id'] = Variable<String>(sourceId.value);
    }
    if (originalId.present) {
      map['original_id'] = Variable<String>(originalId.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (url.present) {
      map['url'] = Variable<String>(url.value);
    }
    if (thumbnailUrl.present) {
      map['thumbnail_url'] = Variable<String>(thumbnailUrl.value);
    }
    if (creatorProfileName.present) {
      map['creator_profile_name'] = Variable<String>(creatorProfileName.value);
    }
    if (creatorProfileId.present) {
      map['creator_profile_id'] = Variable<String>(creatorProfileId.value);
    }
    if (uploadDate.present) {
      map['upload_date'] = Variable<DateTime>(uploadDate.value);
    }
    if (type.present) {
      map['type'] = Variable<String>(type.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('MediaCompanion(')
          ..write('internalId: $internalId, ')
          ..write('sourceId: $sourceId, ')
          ..write('originalId: $originalId, ')
          ..write('title: $title, ')
          ..write('url: $url, ')
          ..write('thumbnailUrl: $thumbnailUrl, ')
          ..write('creatorProfileName: $creatorProfileName, ')
          ..write('creatorProfileId: $creatorProfileId, ')
          ..write('uploadDate: $uploadDate, ')
          ..write('type: $type')
          ..write(')'))
        .toString();
  }
}

class $MediaHistoryTable extends MediaHistory
    with TableInfo<$MediaHistoryTable, MediaHistoryEntity> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $MediaHistoryTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _internalIdMeta = const VerificationMeta(
    'internalId',
  );
  @override
  late final GeneratedColumn<int> internalId = GeneratedColumn<int>(
    'internal_id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _mediaIdMeta = const VerificationMeta(
    'mediaId',
  );
  @override
  late final GeneratedColumn<int> mediaId = GeneratedColumn<int>(
    'media_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES media (internal_id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _accessedAtMeta = const VerificationMeta(
    'accessedAt',
  );
  @override
  late final GeneratedColumn<DateTime> accessedAt = GeneratedColumn<DateTime>(
    'accessed_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
    defaultValue: currentDateAndTime,
  );
  static const VerificationMeta _progressSecondsMeta = const VerificationMeta(
    'progressSeconds',
  );
  @override
  late final GeneratedColumn<BigInt> progressSeconds = GeneratedColumn<BigInt>(
    'progress_seconds',
    aliasedName,
    true,
    type: DriftSqlType.bigInt,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _completedMeta = const VerificationMeta(
    'completed',
  );
  @override
  late final GeneratedColumn<bool> completed = GeneratedColumn<bool>(
    'completed',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("completed" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  @override
  List<GeneratedColumn> get $columns => [
    internalId,
    mediaId,
    accessedAt,
    progressSeconds,
    completed,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'media_history';
  @override
  VerificationContext validateIntegrity(
    Insertable<MediaHistoryEntity> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('internal_id')) {
      context.handle(
        _internalIdMeta,
        internalId.isAcceptableOrUnknown(data['internal_id']!, _internalIdMeta),
      );
    }
    if (data.containsKey('media_id')) {
      context.handle(
        _mediaIdMeta,
        mediaId.isAcceptableOrUnknown(data['media_id']!, _mediaIdMeta),
      );
    } else if (isInserting) {
      context.missing(_mediaIdMeta);
    }
    if (data.containsKey('accessed_at')) {
      context.handle(
        _accessedAtMeta,
        accessedAt.isAcceptableOrUnknown(data['accessed_at']!, _accessedAtMeta),
      );
    }
    if (data.containsKey('progress_seconds')) {
      context.handle(
        _progressSecondsMeta,
        progressSeconds.isAcceptableOrUnknown(
          data['progress_seconds']!,
          _progressSecondsMeta,
        ),
      );
    }
    if (data.containsKey('completed')) {
      context.handle(
        _completedMeta,
        completed.isAcceptableOrUnknown(data['completed']!, _completedMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {internalId};
  @override
  List<Set<GeneratedColumn>> get uniqueKeys => [
    {mediaId},
  ];
  @override
  MediaHistoryEntity map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return MediaHistoryEntity(
      internalId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}internal_id'],
      )!,
      mediaId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}media_id'],
      )!,
      accessedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}accessed_at'],
      )!,
      progressSeconds: attachedDatabase.typeMapping.read(
        DriftSqlType.bigInt,
        data['${effectivePrefix}progress_seconds'],
      ),
      completed: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}completed'],
      )!,
    );
  }

  @override
  $MediaHistoryTable createAlias(String alias) {
    return $MediaHistoryTable(attachedDatabase, alias);
  }
}

class MediaHistoryEntity extends DataClass
    implements Insertable<MediaHistoryEntity> {
  final int internalId;
  final int mediaId;
  final DateTime accessedAt;
  final BigInt? progressSeconds;
  final bool completed;
  const MediaHistoryEntity({
    required this.internalId,
    required this.mediaId,
    required this.accessedAt,
    this.progressSeconds,
    required this.completed,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['internal_id'] = Variable<int>(internalId);
    map['media_id'] = Variable<int>(mediaId);
    map['accessed_at'] = Variable<DateTime>(accessedAt);
    if (!nullToAbsent || progressSeconds != null) {
      map['progress_seconds'] = Variable<BigInt>(progressSeconds);
    }
    map['completed'] = Variable<bool>(completed);
    return map;
  }

  MediaHistoryCompanion toCompanion(bool nullToAbsent) {
    return MediaHistoryCompanion(
      internalId: Value(internalId),
      mediaId: Value(mediaId),
      accessedAt: Value(accessedAt),
      progressSeconds: progressSeconds == null && nullToAbsent
          ? const Value.absent()
          : Value(progressSeconds),
      completed: Value(completed),
    );
  }

  factory MediaHistoryEntity.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return MediaHistoryEntity(
      internalId: serializer.fromJson<int>(json['internalId']),
      mediaId: serializer.fromJson<int>(json['mediaId']),
      accessedAt: serializer.fromJson<DateTime>(json['accessedAt']),
      progressSeconds: serializer.fromJson<BigInt?>(json['progressSeconds']),
      completed: serializer.fromJson<bool>(json['completed']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'internalId': serializer.toJson<int>(internalId),
      'mediaId': serializer.toJson<int>(mediaId),
      'accessedAt': serializer.toJson<DateTime>(accessedAt),
      'progressSeconds': serializer.toJson<BigInt?>(progressSeconds),
      'completed': serializer.toJson<bool>(completed),
    };
  }

  MediaHistoryEntity copyWith({
    int? internalId,
    int? mediaId,
    DateTime? accessedAt,
    Value<BigInt?> progressSeconds = const Value.absent(),
    bool? completed,
  }) => MediaHistoryEntity(
    internalId: internalId ?? this.internalId,
    mediaId: mediaId ?? this.mediaId,
    accessedAt: accessedAt ?? this.accessedAt,
    progressSeconds: progressSeconds.present
        ? progressSeconds.value
        : this.progressSeconds,
    completed: completed ?? this.completed,
  );
  MediaHistoryEntity copyWithCompanion(MediaHistoryCompanion data) {
    return MediaHistoryEntity(
      internalId: data.internalId.present
          ? data.internalId.value
          : this.internalId,
      mediaId: data.mediaId.present ? data.mediaId.value : this.mediaId,
      accessedAt: data.accessedAt.present
          ? data.accessedAt.value
          : this.accessedAt,
      progressSeconds: data.progressSeconds.present
          ? data.progressSeconds.value
          : this.progressSeconds,
      completed: data.completed.present ? data.completed.value : this.completed,
    );
  }

  @override
  String toString() {
    return (StringBuffer('MediaHistoryEntity(')
          ..write('internalId: $internalId, ')
          ..write('mediaId: $mediaId, ')
          ..write('accessedAt: $accessedAt, ')
          ..write('progressSeconds: $progressSeconds, ')
          ..write('completed: $completed')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(internalId, mediaId, accessedAt, progressSeconds, completed);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is MediaHistoryEntity &&
          other.internalId == this.internalId &&
          other.mediaId == this.mediaId &&
          other.accessedAt == this.accessedAt &&
          other.progressSeconds == this.progressSeconds &&
          other.completed == this.completed);
}

class MediaHistoryCompanion extends UpdateCompanion<MediaHistoryEntity> {
  final Value<int> internalId;
  final Value<int> mediaId;
  final Value<DateTime> accessedAt;
  final Value<BigInt?> progressSeconds;
  final Value<bool> completed;
  const MediaHistoryCompanion({
    this.internalId = const Value.absent(),
    this.mediaId = const Value.absent(),
    this.accessedAt = const Value.absent(),
    this.progressSeconds = const Value.absent(),
    this.completed = const Value.absent(),
  });
  MediaHistoryCompanion.insert({
    this.internalId = const Value.absent(),
    required int mediaId,
    this.accessedAt = const Value.absent(),
    this.progressSeconds = const Value.absent(),
    this.completed = const Value.absent(),
  }) : mediaId = Value(mediaId);
  static Insertable<MediaHistoryEntity> custom({
    Expression<int>? internalId,
    Expression<int>? mediaId,
    Expression<DateTime>? accessedAt,
    Expression<BigInt>? progressSeconds,
    Expression<bool>? completed,
  }) {
    return RawValuesInsertable({
      if (internalId != null) 'internal_id': internalId,
      if (mediaId != null) 'media_id': mediaId,
      if (accessedAt != null) 'accessed_at': accessedAt,
      if (progressSeconds != null) 'progress_seconds': progressSeconds,
      if (completed != null) 'completed': completed,
    });
  }

  MediaHistoryCompanion copyWith({
    Value<int>? internalId,
    Value<int>? mediaId,
    Value<DateTime>? accessedAt,
    Value<BigInt?>? progressSeconds,
    Value<bool>? completed,
  }) {
    return MediaHistoryCompanion(
      internalId: internalId ?? this.internalId,
      mediaId: mediaId ?? this.mediaId,
      accessedAt: accessedAt ?? this.accessedAt,
      progressSeconds: progressSeconds ?? this.progressSeconds,
      completed: completed ?? this.completed,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (internalId.present) {
      map['internal_id'] = Variable<int>(internalId.value);
    }
    if (mediaId.present) {
      map['media_id'] = Variable<int>(mediaId.value);
    }
    if (accessedAt.present) {
      map['accessed_at'] = Variable<DateTime>(accessedAt.value);
    }
    if (progressSeconds.present) {
      map['progress_seconds'] = Variable<BigInt>(progressSeconds.value);
    }
    if (completed.present) {
      map['completed'] = Variable<bool>(completed.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('MediaHistoryCompanion(')
          ..write('internalId: $internalId, ')
          ..write('mediaId: $mediaId, ')
          ..write('accessedAt: $accessedAt, ')
          ..write('progressSeconds: $progressSeconds, ')
          ..write('completed: $completed')
          ..write(')'))
        .toString();
  }
}

class $VideoTable extends Video with TableInfo<$VideoTable, VideoEntity> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $VideoTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _mediaIdMeta = const VerificationMeta(
    'mediaId',
  );
  @override
  late final GeneratedColumn<int> mediaId = GeneratedColumn<int>(
    'media_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES media (internal_id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _durationMeta = const VerificationMeta(
    'duration',
  );
  @override
  late final GeneratedColumn<BigInt> duration = GeneratedColumn<BigInt>(
    'duration',
    aliasedName,
    false,
    type: DriftSqlType.bigInt,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _viewCountMeta = const VerificationMeta(
    'viewCount',
  );
  @override
  late final GeneratedColumn<BigInt> viewCount = GeneratedColumn<BigInt>(
    'view_count',
    aliasedName,
    true,
    type: DriftSqlType.bigInt,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [mediaId, duration, viewCount];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'video';
  @override
  VerificationContext validateIntegrity(
    Insertable<VideoEntity> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('media_id')) {
      context.handle(
        _mediaIdMeta,
        mediaId.isAcceptableOrUnknown(data['media_id']!, _mediaIdMeta),
      );
    }
    if (data.containsKey('duration')) {
      context.handle(
        _durationMeta,
        duration.isAcceptableOrUnknown(data['duration']!, _durationMeta),
      );
    } else if (isInserting) {
      context.missing(_durationMeta);
    }
    if (data.containsKey('view_count')) {
      context.handle(
        _viewCountMeta,
        viewCount.isAcceptableOrUnknown(data['view_count']!, _viewCountMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {mediaId};
  @override
  VideoEntity map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return VideoEntity(
      mediaId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}media_id'],
      )!,
      duration: attachedDatabase.typeMapping.read(
        DriftSqlType.bigInt,
        data['${effectivePrefix}duration'],
      )!,
      viewCount: attachedDatabase.typeMapping.read(
        DriftSqlType.bigInt,
        data['${effectivePrefix}view_count'],
      ),
    );
  }

  @override
  $VideoTable createAlias(String alias) {
    return $VideoTable(attachedDatabase, alias);
  }
}

class VideoEntity extends DataClass implements Insertable<VideoEntity> {
  final int mediaId;
  final BigInt duration;
  final BigInt? viewCount;
  const VideoEntity({
    required this.mediaId,
    required this.duration,
    this.viewCount,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['media_id'] = Variable<int>(mediaId);
    map['duration'] = Variable<BigInt>(duration);
    if (!nullToAbsent || viewCount != null) {
      map['view_count'] = Variable<BigInt>(viewCount);
    }
    return map;
  }

  VideoCompanion toCompanion(bool nullToAbsent) {
    return VideoCompanion(
      mediaId: Value(mediaId),
      duration: Value(duration),
      viewCount: viewCount == null && nullToAbsent
          ? const Value.absent()
          : Value(viewCount),
    );
  }

  factory VideoEntity.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return VideoEntity(
      mediaId: serializer.fromJson<int>(json['mediaId']),
      duration: serializer.fromJson<BigInt>(json['duration']),
      viewCount: serializer.fromJson<BigInt?>(json['viewCount']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'mediaId': serializer.toJson<int>(mediaId),
      'duration': serializer.toJson<BigInt>(duration),
      'viewCount': serializer.toJson<BigInt?>(viewCount),
    };
  }

  VideoEntity copyWith({
    int? mediaId,
    BigInt? duration,
    Value<BigInt?> viewCount = const Value.absent(),
  }) => VideoEntity(
    mediaId: mediaId ?? this.mediaId,
    duration: duration ?? this.duration,
    viewCount: viewCount.present ? viewCount.value : this.viewCount,
  );
  VideoEntity copyWithCompanion(VideoCompanion data) {
    return VideoEntity(
      mediaId: data.mediaId.present ? data.mediaId.value : this.mediaId,
      duration: data.duration.present ? data.duration.value : this.duration,
      viewCount: data.viewCount.present ? data.viewCount.value : this.viewCount,
    );
  }

  @override
  String toString() {
    return (StringBuffer('VideoEntity(')
          ..write('mediaId: $mediaId, ')
          ..write('duration: $duration, ')
          ..write('viewCount: $viewCount')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(mediaId, duration, viewCount);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is VideoEntity &&
          other.mediaId == this.mediaId &&
          other.duration == this.duration &&
          other.viewCount == this.viewCount);
}

class VideoCompanion extends UpdateCompanion<VideoEntity> {
  final Value<int> mediaId;
  final Value<BigInt> duration;
  final Value<BigInt?> viewCount;
  const VideoCompanion({
    this.mediaId = const Value.absent(),
    this.duration = const Value.absent(),
    this.viewCount = const Value.absent(),
  });
  VideoCompanion.insert({
    this.mediaId = const Value.absent(),
    required BigInt duration,
    this.viewCount = const Value.absent(),
  }) : duration = Value(duration);
  static Insertable<VideoEntity> custom({
    Expression<int>? mediaId,
    Expression<BigInt>? duration,
    Expression<BigInt>? viewCount,
  }) {
    return RawValuesInsertable({
      if (mediaId != null) 'media_id': mediaId,
      if (duration != null) 'duration': duration,
      if (viewCount != null) 'view_count': viewCount,
    });
  }

  VideoCompanion copyWith({
    Value<int>? mediaId,
    Value<BigInt>? duration,
    Value<BigInt?>? viewCount,
  }) {
    return VideoCompanion(
      mediaId: mediaId ?? this.mediaId,
      duration: duration ?? this.duration,
      viewCount: viewCount ?? this.viewCount,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (mediaId.present) {
      map['media_id'] = Variable<int>(mediaId.value);
    }
    if (duration.present) {
      map['duration'] = Variable<BigInt>(duration.value);
    }
    if (viewCount.present) {
      map['view_count'] = Variable<BigInt>(viewCount.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('VideoCompanion(')
          ..write('mediaId: $mediaId, ')
          ..write('duration: $duration, ')
          ..write('viewCount: $viewCount')
          ..write(')'))
        .toString();
  }
}

class $CreatorProfileTable extends CreatorProfile
    with TableInfo<$CreatorProfileTable, CreatorProfileEntity> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $CreatorProfileTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _internalIdMeta = const VerificationMeta(
    'internalId',
  );
  @override
  late final GeneratedColumn<int> internalId = GeneratedColumn<int>(
    'internal_id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _serviceIdMeta = const VerificationMeta(
    'serviceId',
  );
  @override
  late final GeneratedColumn<String> serviceId = GeneratedColumn<String>(
    'service_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _urlMeta = const VerificationMeta('url');
  @override
  late final GeneratedColumn<String> url = GeneratedColumn<String>(
    'url',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _thumbnailUrlMeta = const VerificationMeta(
    'thumbnailUrl',
  );
  @override
  late final GeneratedColumn<String> thumbnailUrl = GeneratedColumn<String>(
    'thumbnail_url',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _descriptionMeta = const VerificationMeta(
    'description',
  );
  @override
  late final GeneratedColumn<String> description = GeneratedColumn<String>(
    'description',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _subscribersMeta = const VerificationMeta(
    'subscribers',
  );
  @override
  late final GeneratedColumn<int> subscribers = GeneratedColumn<int>(
    'subscribers',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _videosMeta = const VerificationMeta('videos');
  @override
  late final GeneratedColumn<int> videos = GeneratedColumn<int>(
    'videos',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _handleMeta = const VerificationMeta('handle');
  @override
  late final GeneratedColumn<String> handle = GeneratedColumn<String>(
    'handle',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _profileUrlMeta = const VerificationMeta(
    'profileUrl',
  );
  @override
  late final GeneratedColumn<String> profileUrl = GeneratedColumn<String>(
    'profile_url',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    internalId,
    serviceId,
    id,
    url,
    name,
    thumbnailUrl,
    description,
    subscribers,
    videos,
    handle,
    profileUrl,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'creator_profile';
  @override
  VerificationContext validateIntegrity(
    Insertable<CreatorProfileEntity> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('internal_id')) {
      context.handle(
        _internalIdMeta,
        internalId.isAcceptableOrUnknown(data['internal_id']!, _internalIdMeta),
      );
    }
    if (data.containsKey('service_id')) {
      context.handle(
        _serviceIdMeta,
        serviceId.isAcceptableOrUnknown(data['service_id']!, _serviceIdMeta),
      );
    } else if (isInserting) {
      context.missing(_serviceIdMeta);
    }
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('url')) {
      context.handle(
        _urlMeta,
        url.isAcceptableOrUnknown(data['url']!, _urlMeta),
      );
    } else if (isInserting) {
      context.missing(_urlMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('thumbnail_url')) {
      context.handle(
        _thumbnailUrlMeta,
        thumbnailUrl.isAcceptableOrUnknown(
          data['thumbnail_url']!,
          _thumbnailUrlMeta,
        ),
      );
    }
    if (data.containsKey('description')) {
      context.handle(
        _descriptionMeta,
        description.isAcceptableOrUnknown(
          data['description']!,
          _descriptionMeta,
        ),
      );
    }
    if (data.containsKey('subscribers')) {
      context.handle(
        _subscribersMeta,
        subscribers.isAcceptableOrUnknown(
          data['subscribers']!,
          _subscribersMeta,
        ),
      );
    }
    if (data.containsKey('videos')) {
      context.handle(
        _videosMeta,
        videos.isAcceptableOrUnknown(data['videos']!, _videosMeta),
      );
    }
    if (data.containsKey('handle')) {
      context.handle(
        _handleMeta,
        handle.isAcceptableOrUnknown(data['handle']!, _handleMeta),
      );
    }
    if (data.containsKey('profile_url')) {
      context.handle(
        _profileUrlMeta,
        profileUrl.isAcceptableOrUnknown(data['profile_url']!, _profileUrlMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {internalId};
  @override
  List<Set<GeneratedColumn>> get uniqueKeys => [
    {serviceId, id},
  ];
  @override
  CreatorProfileEntity map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return CreatorProfileEntity(
      internalId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}internal_id'],
      )!,
      serviceId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}service_id'],
      )!,
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      url: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}url'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      thumbnailUrl: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}thumbnail_url'],
      ),
      description: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}description'],
      ),
      subscribers: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}subscribers'],
      ),
      videos: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}videos'],
      ),
      handle: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}handle'],
      ),
      profileUrl: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}profile_url'],
      ),
    );
  }

  @override
  $CreatorProfileTable createAlias(String alias) {
    return $CreatorProfileTable(attachedDatabase, alias);
  }
}

class CreatorProfileEntity extends DataClass
    implements Insertable<CreatorProfileEntity> {
  final int internalId;
  final String serviceId;
  final String id;
  final String url;
  final String name;
  final String? thumbnailUrl;
  final String? description;
  final int? subscribers;
  final int? videos;
  final String? handle;
  final String? profileUrl;
  const CreatorProfileEntity({
    required this.internalId,
    required this.serviceId,
    required this.id,
    required this.url,
    required this.name,
    this.thumbnailUrl,
    this.description,
    this.subscribers,
    this.videos,
    this.handle,
    this.profileUrl,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['internal_id'] = Variable<int>(internalId);
    map['service_id'] = Variable<String>(serviceId);
    map['id'] = Variable<String>(id);
    map['url'] = Variable<String>(url);
    map['name'] = Variable<String>(name);
    if (!nullToAbsent || thumbnailUrl != null) {
      map['thumbnail_url'] = Variable<String>(thumbnailUrl);
    }
    if (!nullToAbsent || description != null) {
      map['description'] = Variable<String>(description);
    }
    if (!nullToAbsent || subscribers != null) {
      map['subscribers'] = Variable<int>(subscribers);
    }
    if (!nullToAbsent || videos != null) {
      map['videos'] = Variable<int>(videos);
    }
    if (!nullToAbsent || handle != null) {
      map['handle'] = Variable<String>(handle);
    }
    if (!nullToAbsent || profileUrl != null) {
      map['profile_url'] = Variable<String>(profileUrl);
    }
    return map;
  }

  CreatorProfileCompanion toCompanion(bool nullToAbsent) {
    return CreatorProfileCompanion(
      internalId: Value(internalId),
      serviceId: Value(serviceId),
      id: Value(id),
      url: Value(url),
      name: Value(name),
      thumbnailUrl: thumbnailUrl == null && nullToAbsent
          ? const Value.absent()
          : Value(thumbnailUrl),
      description: description == null && nullToAbsent
          ? const Value.absent()
          : Value(description),
      subscribers: subscribers == null && nullToAbsent
          ? const Value.absent()
          : Value(subscribers),
      videos: videos == null && nullToAbsent
          ? const Value.absent()
          : Value(videos),
      handle: handle == null && nullToAbsent
          ? const Value.absent()
          : Value(handle),
      profileUrl: profileUrl == null && nullToAbsent
          ? const Value.absent()
          : Value(profileUrl),
    );
  }

  factory CreatorProfileEntity.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return CreatorProfileEntity(
      internalId: serializer.fromJson<int>(json['internalId']),
      serviceId: serializer.fromJson<String>(json['serviceId']),
      id: serializer.fromJson<String>(json['id']),
      url: serializer.fromJson<String>(json['url']),
      name: serializer.fromJson<String>(json['name']),
      thumbnailUrl: serializer.fromJson<String?>(json['thumbnailUrl']),
      description: serializer.fromJson<String?>(json['description']),
      subscribers: serializer.fromJson<int?>(json['subscribers']),
      videos: serializer.fromJson<int?>(json['videos']),
      handle: serializer.fromJson<String?>(json['handle']),
      profileUrl: serializer.fromJson<String?>(json['profileUrl']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'internalId': serializer.toJson<int>(internalId),
      'serviceId': serializer.toJson<String>(serviceId),
      'id': serializer.toJson<String>(id),
      'url': serializer.toJson<String>(url),
      'name': serializer.toJson<String>(name),
      'thumbnailUrl': serializer.toJson<String?>(thumbnailUrl),
      'description': serializer.toJson<String?>(description),
      'subscribers': serializer.toJson<int?>(subscribers),
      'videos': serializer.toJson<int?>(videos),
      'handle': serializer.toJson<String?>(handle),
      'profileUrl': serializer.toJson<String?>(profileUrl),
    };
  }

  CreatorProfileEntity copyWith({
    int? internalId,
    String? serviceId,
    String? id,
    String? url,
    String? name,
    Value<String?> thumbnailUrl = const Value.absent(),
    Value<String?> description = const Value.absent(),
    Value<int?> subscribers = const Value.absent(),
    Value<int?> videos = const Value.absent(),
    Value<String?> handle = const Value.absent(),
    Value<String?> profileUrl = const Value.absent(),
  }) => CreatorProfileEntity(
    internalId: internalId ?? this.internalId,
    serviceId: serviceId ?? this.serviceId,
    id: id ?? this.id,
    url: url ?? this.url,
    name: name ?? this.name,
    thumbnailUrl: thumbnailUrl.present ? thumbnailUrl.value : this.thumbnailUrl,
    description: description.present ? description.value : this.description,
    subscribers: subscribers.present ? subscribers.value : this.subscribers,
    videos: videos.present ? videos.value : this.videos,
    handle: handle.present ? handle.value : this.handle,
    profileUrl: profileUrl.present ? profileUrl.value : this.profileUrl,
  );
  CreatorProfileEntity copyWithCompanion(CreatorProfileCompanion data) {
    return CreatorProfileEntity(
      internalId: data.internalId.present
          ? data.internalId.value
          : this.internalId,
      serviceId: data.serviceId.present ? data.serviceId.value : this.serviceId,
      id: data.id.present ? data.id.value : this.id,
      url: data.url.present ? data.url.value : this.url,
      name: data.name.present ? data.name.value : this.name,
      thumbnailUrl: data.thumbnailUrl.present
          ? data.thumbnailUrl.value
          : this.thumbnailUrl,
      description: data.description.present
          ? data.description.value
          : this.description,
      subscribers: data.subscribers.present
          ? data.subscribers.value
          : this.subscribers,
      videos: data.videos.present ? data.videos.value : this.videos,
      handle: data.handle.present ? data.handle.value : this.handle,
      profileUrl: data.profileUrl.present
          ? data.profileUrl.value
          : this.profileUrl,
    );
  }

  @override
  String toString() {
    return (StringBuffer('CreatorProfileEntity(')
          ..write('internalId: $internalId, ')
          ..write('serviceId: $serviceId, ')
          ..write('id: $id, ')
          ..write('url: $url, ')
          ..write('name: $name, ')
          ..write('thumbnailUrl: $thumbnailUrl, ')
          ..write('description: $description, ')
          ..write('subscribers: $subscribers, ')
          ..write('videos: $videos, ')
          ..write('handle: $handle, ')
          ..write('profileUrl: $profileUrl')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    internalId,
    serviceId,
    id,
    url,
    name,
    thumbnailUrl,
    description,
    subscribers,
    videos,
    handle,
    profileUrl,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is CreatorProfileEntity &&
          other.internalId == this.internalId &&
          other.serviceId == this.serviceId &&
          other.id == this.id &&
          other.url == this.url &&
          other.name == this.name &&
          other.thumbnailUrl == this.thumbnailUrl &&
          other.description == this.description &&
          other.subscribers == this.subscribers &&
          other.videos == this.videos &&
          other.handle == this.handle &&
          other.profileUrl == this.profileUrl);
}

class CreatorProfileCompanion extends UpdateCompanion<CreatorProfileEntity> {
  final Value<int> internalId;
  final Value<String> serviceId;
  final Value<String> id;
  final Value<String> url;
  final Value<String> name;
  final Value<String?> thumbnailUrl;
  final Value<String?> description;
  final Value<int?> subscribers;
  final Value<int?> videos;
  final Value<String?> handle;
  final Value<String?> profileUrl;
  const CreatorProfileCompanion({
    this.internalId = const Value.absent(),
    this.serviceId = const Value.absent(),
    this.id = const Value.absent(),
    this.url = const Value.absent(),
    this.name = const Value.absent(),
    this.thumbnailUrl = const Value.absent(),
    this.description = const Value.absent(),
    this.subscribers = const Value.absent(),
    this.videos = const Value.absent(),
    this.handle = const Value.absent(),
    this.profileUrl = const Value.absent(),
  });
  CreatorProfileCompanion.insert({
    this.internalId = const Value.absent(),
    required String serviceId,
    required String id,
    required String url,
    required String name,
    this.thumbnailUrl = const Value.absent(),
    this.description = const Value.absent(),
    this.subscribers = const Value.absent(),
    this.videos = const Value.absent(),
    this.handle = const Value.absent(),
    this.profileUrl = const Value.absent(),
  }) : serviceId = Value(serviceId),
       id = Value(id),
       url = Value(url),
       name = Value(name);
  static Insertable<CreatorProfileEntity> custom({
    Expression<int>? internalId,
    Expression<String>? serviceId,
    Expression<String>? id,
    Expression<String>? url,
    Expression<String>? name,
    Expression<String>? thumbnailUrl,
    Expression<String>? description,
    Expression<int>? subscribers,
    Expression<int>? videos,
    Expression<String>? handle,
    Expression<String>? profileUrl,
  }) {
    return RawValuesInsertable({
      if (internalId != null) 'internal_id': internalId,
      if (serviceId != null) 'service_id': serviceId,
      if (id != null) 'id': id,
      if (url != null) 'url': url,
      if (name != null) 'name': name,
      if (thumbnailUrl != null) 'thumbnail_url': thumbnailUrl,
      if (description != null) 'description': description,
      if (subscribers != null) 'subscribers': subscribers,
      if (videos != null) 'videos': videos,
      if (handle != null) 'handle': handle,
      if (profileUrl != null) 'profile_url': profileUrl,
    });
  }

  CreatorProfileCompanion copyWith({
    Value<int>? internalId,
    Value<String>? serviceId,
    Value<String>? id,
    Value<String>? url,
    Value<String>? name,
    Value<String?>? thumbnailUrl,
    Value<String?>? description,
    Value<int?>? subscribers,
    Value<int?>? videos,
    Value<String?>? handle,
    Value<String?>? profileUrl,
  }) {
    return CreatorProfileCompanion(
      internalId: internalId ?? this.internalId,
      serviceId: serviceId ?? this.serviceId,
      id: id ?? this.id,
      url: url ?? this.url,
      name: name ?? this.name,
      thumbnailUrl: thumbnailUrl ?? this.thumbnailUrl,
      description: description ?? this.description,
      subscribers: subscribers ?? this.subscribers,
      videos: videos ?? this.videos,
      handle: handle ?? this.handle,
      profileUrl: profileUrl ?? this.profileUrl,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (internalId.present) {
      map['internal_id'] = Variable<int>(internalId.value);
    }
    if (serviceId.present) {
      map['service_id'] = Variable<String>(serviceId.value);
    }
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (url.present) {
      map['url'] = Variable<String>(url.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (thumbnailUrl.present) {
      map['thumbnail_url'] = Variable<String>(thumbnailUrl.value);
    }
    if (description.present) {
      map['description'] = Variable<String>(description.value);
    }
    if (subscribers.present) {
      map['subscribers'] = Variable<int>(subscribers.value);
    }
    if (videos.present) {
      map['videos'] = Variable<int>(videos.value);
    }
    if (handle.present) {
      map['handle'] = Variable<String>(handle.value);
    }
    if (profileUrl.present) {
      map['profile_url'] = Variable<String>(profileUrl.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('CreatorProfileCompanion(')
          ..write('internalId: $internalId, ')
          ..write('serviceId: $serviceId, ')
          ..write('id: $id, ')
          ..write('url: $url, ')
          ..write('name: $name, ')
          ..write('thumbnailUrl: $thumbnailUrl, ')
          ..write('description: $description, ')
          ..write('subscribers: $subscribers, ')
          ..write('videos: $videos, ')
          ..write('handle: $handle, ')
          ..write('profileUrl: $profileUrl')
          ..write(')'))
        .toString();
  }
}

class $ArticleTable extends Article
    with TableInfo<$ArticleTable, ArticleEntity> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ArticleTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _mediaIdMeta = const VerificationMeta(
    'mediaId',
  );
  @override
  late final GeneratedColumn<int> mediaId = GeneratedColumn<int>(
    'media_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES media (internal_id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _contentMeta = const VerificationMeta(
    'content',
  );
  @override
  late final GeneratedColumn<String> content = GeneratedColumn<String>(
    'content',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _authorMeta = const VerificationMeta('author');
  @override
  late final GeneratedColumn<String> author = GeneratedColumn<String>(
    'author',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _wordCountMeta = const VerificationMeta(
    'wordCount',
  );
  @override
  late final GeneratedColumn<BigInt> wordCount = GeneratedColumn<BigInt>(
    'word_count',
    aliasedName,
    true,
    type: DriftSqlType.bigInt,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [mediaId, content, author, wordCount];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'article';
  @override
  VerificationContext validateIntegrity(
    Insertable<ArticleEntity> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('media_id')) {
      context.handle(
        _mediaIdMeta,
        mediaId.isAcceptableOrUnknown(data['media_id']!, _mediaIdMeta),
      );
    }
    if (data.containsKey('content')) {
      context.handle(
        _contentMeta,
        content.isAcceptableOrUnknown(data['content']!, _contentMeta),
      );
    } else if (isInserting) {
      context.missing(_contentMeta);
    }
    if (data.containsKey('author')) {
      context.handle(
        _authorMeta,
        author.isAcceptableOrUnknown(data['author']!, _authorMeta),
      );
    }
    if (data.containsKey('word_count')) {
      context.handle(
        _wordCountMeta,
        wordCount.isAcceptableOrUnknown(data['word_count']!, _wordCountMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {mediaId};
  @override
  ArticleEntity map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ArticleEntity(
      mediaId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}media_id'],
      )!,
      content: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}content'],
      )!,
      author: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}author'],
      ),
      wordCount: attachedDatabase.typeMapping.read(
        DriftSqlType.bigInt,
        data['${effectivePrefix}word_count'],
      ),
    );
  }

  @override
  $ArticleTable createAlias(String alias) {
    return $ArticleTable(attachedDatabase, alias);
  }
}

class ArticleEntity extends DataClass implements Insertable<ArticleEntity> {
  final int mediaId;
  final String content;
  final String? author;
  final BigInt? wordCount;
  const ArticleEntity({
    required this.mediaId,
    required this.content,
    this.author,
    this.wordCount,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['media_id'] = Variable<int>(mediaId);
    map['content'] = Variable<String>(content);
    if (!nullToAbsent || author != null) {
      map['author'] = Variable<String>(author);
    }
    if (!nullToAbsent || wordCount != null) {
      map['word_count'] = Variable<BigInt>(wordCount);
    }
    return map;
  }

  ArticleCompanion toCompanion(bool nullToAbsent) {
    return ArticleCompanion(
      mediaId: Value(mediaId),
      content: Value(content),
      author: author == null && nullToAbsent
          ? const Value.absent()
          : Value(author),
      wordCount: wordCount == null && nullToAbsent
          ? const Value.absent()
          : Value(wordCount),
    );
  }

  factory ArticleEntity.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ArticleEntity(
      mediaId: serializer.fromJson<int>(json['mediaId']),
      content: serializer.fromJson<String>(json['content']),
      author: serializer.fromJson<String?>(json['author']),
      wordCount: serializer.fromJson<BigInt?>(json['wordCount']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'mediaId': serializer.toJson<int>(mediaId),
      'content': serializer.toJson<String>(content),
      'author': serializer.toJson<String?>(author),
      'wordCount': serializer.toJson<BigInt?>(wordCount),
    };
  }

  ArticleEntity copyWith({
    int? mediaId,
    String? content,
    Value<String?> author = const Value.absent(),
    Value<BigInt?> wordCount = const Value.absent(),
  }) => ArticleEntity(
    mediaId: mediaId ?? this.mediaId,
    content: content ?? this.content,
    author: author.present ? author.value : this.author,
    wordCount: wordCount.present ? wordCount.value : this.wordCount,
  );
  ArticleEntity copyWithCompanion(ArticleCompanion data) {
    return ArticleEntity(
      mediaId: data.mediaId.present ? data.mediaId.value : this.mediaId,
      content: data.content.present ? data.content.value : this.content,
      author: data.author.present ? data.author.value : this.author,
      wordCount: data.wordCount.present ? data.wordCount.value : this.wordCount,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ArticleEntity(')
          ..write('mediaId: $mediaId, ')
          ..write('content: $content, ')
          ..write('author: $author, ')
          ..write('wordCount: $wordCount')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(mediaId, content, author, wordCount);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ArticleEntity &&
          other.mediaId == this.mediaId &&
          other.content == this.content &&
          other.author == this.author &&
          other.wordCount == this.wordCount);
}

class ArticleCompanion extends UpdateCompanion<ArticleEntity> {
  final Value<int> mediaId;
  final Value<String> content;
  final Value<String?> author;
  final Value<BigInt?> wordCount;
  const ArticleCompanion({
    this.mediaId = const Value.absent(),
    this.content = const Value.absent(),
    this.author = const Value.absent(),
    this.wordCount = const Value.absent(),
  });
  ArticleCompanion.insert({
    this.mediaId = const Value.absent(),
    required String content,
    this.author = const Value.absent(),
    this.wordCount = const Value.absent(),
  }) : content = Value(content);
  static Insertable<ArticleEntity> custom({
    Expression<int>? mediaId,
    Expression<String>? content,
    Expression<String>? author,
    Expression<BigInt>? wordCount,
  }) {
    return RawValuesInsertable({
      if (mediaId != null) 'media_id': mediaId,
      if (content != null) 'content': content,
      if (author != null) 'author': author,
      if (wordCount != null) 'word_count': wordCount,
    });
  }

  ArticleCompanion copyWith({
    Value<int>? mediaId,
    Value<String>? content,
    Value<String?>? author,
    Value<BigInt?>? wordCount,
  }) {
    return ArticleCompanion(
      mediaId: mediaId ?? this.mediaId,
      content: content ?? this.content,
      author: author ?? this.author,
      wordCount: wordCount ?? this.wordCount,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (mediaId.present) {
      map['media_id'] = Variable<int>(mediaId.value);
    }
    if (content.present) {
      map['content'] = Variable<String>(content.value);
    }
    if (author.present) {
      map['author'] = Variable<String>(author.value);
    }
    if (wordCount.present) {
      map['word_count'] = Variable<BigInt>(wordCount.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ArticleCompanion(')
          ..write('mediaId: $mediaId, ')
          ..write('content: $content, ')
          ..write('author: $author, ')
          ..write('wordCount: $wordCount')
          ..write(')'))
        .toString();
  }
}

class $PostTable extends Post with TableInfo<$PostTable, PostEntity> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $PostTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _mediaIdMeta = const VerificationMeta(
    'mediaId',
  );
  @override
  late final GeneratedColumn<int> mediaId = GeneratedColumn<int>(
    'media_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES media (internal_id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _contentMeta = const VerificationMeta(
    'content',
  );
  @override
  late final GeneratedColumn<String> content = GeneratedColumn<String>(
    'content',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _imageUrlsJsonMeta = const VerificationMeta(
    'imageUrlsJson',
  );
  @override
  late final GeneratedColumn<String> imageUrlsJson = GeneratedColumn<String>(
    'image_urls_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [mediaId, content, imageUrlsJson];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'post';
  @override
  VerificationContext validateIntegrity(
    Insertable<PostEntity> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('media_id')) {
      context.handle(
        _mediaIdMeta,
        mediaId.isAcceptableOrUnknown(data['media_id']!, _mediaIdMeta),
      );
    }
    if (data.containsKey('content')) {
      context.handle(
        _contentMeta,
        content.isAcceptableOrUnknown(data['content']!, _contentMeta),
      );
    } else if (isInserting) {
      context.missing(_contentMeta);
    }
    if (data.containsKey('image_urls_json')) {
      context.handle(
        _imageUrlsJsonMeta,
        imageUrlsJson.isAcceptableOrUnknown(
          data['image_urls_json']!,
          _imageUrlsJsonMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_imageUrlsJsonMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {mediaId};
  @override
  PostEntity map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return PostEntity(
      mediaId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}media_id'],
      )!,
      content: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}content'],
      )!,
      imageUrlsJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}image_urls_json'],
      )!,
    );
  }

  @override
  $PostTable createAlias(String alias) {
    return $PostTable(attachedDatabase, alias);
  }
}

class PostEntity extends DataClass implements Insertable<PostEntity> {
  final int mediaId;
  final String content;
  final String imageUrlsJson;
  const PostEntity({
    required this.mediaId,
    required this.content,
    required this.imageUrlsJson,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['media_id'] = Variable<int>(mediaId);
    map['content'] = Variable<String>(content);
    map['image_urls_json'] = Variable<String>(imageUrlsJson);
    return map;
  }

  PostCompanion toCompanion(bool nullToAbsent) {
    return PostCompanion(
      mediaId: Value(mediaId),
      content: Value(content),
      imageUrlsJson: Value(imageUrlsJson),
    );
  }

  factory PostEntity.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return PostEntity(
      mediaId: serializer.fromJson<int>(json['mediaId']),
      content: serializer.fromJson<String>(json['content']),
      imageUrlsJson: serializer.fromJson<String>(json['imageUrlsJson']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'mediaId': serializer.toJson<int>(mediaId),
      'content': serializer.toJson<String>(content),
      'imageUrlsJson': serializer.toJson<String>(imageUrlsJson),
    };
  }

  PostEntity copyWith({int? mediaId, String? content, String? imageUrlsJson}) =>
      PostEntity(
        mediaId: mediaId ?? this.mediaId,
        content: content ?? this.content,
        imageUrlsJson: imageUrlsJson ?? this.imageUrlsJson,
      );
  PostEntity copyWithCompanion(PostCompanion data) {
    return PostEntity(
      mediaId: data.mediaId.present ? data.mediaId.value : this.mediaId,
      content: data.content.present ? data.content.value : this.content,
      imageUrlsJson: data.imageUrlsJson.present
          ? data.imageUrlsJson.value
          : this.imageUrlsJson,
    );
  }

  @override
  String toString() {
    return (StringBuffer('PostEntity(')
          ..write('mediaId: $mediaId, ')
          ..write('content: $content, ')
          ..write('imageUrlsJson: $imageUrlsJson')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(mediaId, content, imageUrlsJson);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PostEntity &&
          other.mediaId == this.mediaId &&
          other.content == this.content &&
          other.imageUrlsJson == this.imageUrlsJson);
}

class PostCompanion extends UpdateCompanion<PostEntity> {
  final Value<int> mediaId;
  final Value<String> content;
  final Value<String> imageUrlsJson;
  const PostCompanion({
    this.mediaId = const Value.absent(),
    this.content = const Value.absent(),
    this.imageUrlsJson = const Value.absent(),
  });
  PostCompanion.insert({
    this.mediaId = const Value.absent(),
    required String content,
    required String imageUrlsJson,
  }) : content = Value(content),
       imageUrlsJson = Value(imageUrlsJson);
  static Insertable<PostEntity> custom({
    Expression<int>? mediaId,
    Expression<String>? content,
    Expression<String>? imageUrlsJson,
  }) {
    return RawValuesInsertable({
      if (mediaId != null) 'media_id': mediaId,
      if (content != null) 'content': content,
      if (imageUrlsJson != null) 'image_urls_json': imageUrlsJson,
    });
  }

  PostCompanion copyWith({
    Value<int>? mediaId,
    Value<String>? content,
    Value<String>? imageUrlsJson,
  }) {
    return PostCompanion(
      mediaId: mediaId ?? this.mediaId,
      content: content ?? this.content,
      imageUrlsJson: imageUrlsJson ?? this.imageUrlsJson,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (mediaId.present) {
      map['media_id'] = Variable<int>(mediaId.value);
    }
    if (content.present) {
      map['content'] = Variable<String>(content.value);
    }
    if (imageUrlsJson.present) {
      map['image_urls_json'] = Variable<String>(imageUrlsJson.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('PostCompanion(')
          ..write('mediaId: $mediaId, ')
          ..write('content: $content, ')
          ..write('imageUrlsJson: $imageUrlsJson')
          ..write(')'))
        .toString();
  }
}

class $LocalBookmarkTable extends LocalBookmark
    with TableInfo<$LocalBookmarkTable, LocalBookmarkEntity> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LocalBookmarkTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _internalIdMeta = const VerificationMeta(
    'internalId',
  );
  @override
  late final GeneratedColumn<int> internalId = GeneratedColumn<int>(
    'internal_id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _sourceIdMeta = const VerificationMeta(
    'sourceId',
  );
  @override
  late final GeneratedColumn<String> sourceId = GeneratedColumn<String>(
    'source_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _originalIdMeta = const VerificationMeta(
    'originalId',
  );
  @override
  late final GeneratedColumn<String> originalId = GeneratedColumn<String>(
    'original_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  @override
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
    'title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _urlMeta = const VerificationMeta('url');
  @override
  late final GeneratedColumn<String> url = GeneratedColumn<String>(
    'url',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _thumbnailUrlMeta = const VerificationMeta(
    'thumbnailUrl',
  );
  @override
  late final GeneratedColumn<String> thumbnailUrl = GeneratedColumn<String>(
    'thumbnail_url',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _creatorProfileIdMeta = const VerificationMeta(
    'creatorProfileId',
  );
  @override
  late final GeneratedColumn<String> creatorProfileId = GeneratedColumn<String>(
    'creator_profile_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _creatorProfileNameMeta =
      const VerificationMeta('creatorProfileName');
  @override
  late final GeneratedColumn<String> creatorProfileName =
      GeneratedColumn<String>(
        'creator_profile_name',
        aliasedName,
        true,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
    defaultValue: currentDateAndTime,
  );
  @override
  List<GeneratedColumn> get $columns => [
    internalId,
    sourceId,
    originalId,
    title,
    url,
    thumbnailUrl,
    creatorProfileId,
    creatorProfileName,
    createdAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'local_bookmark';
  @override
  VerificationContext validateIntegrity(
    Insertable<LocalBookmarkEntity> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('internal_id')) {
      context.handle(
        _internalIdMeta,
        internalId.isAcceptableOrUnknown(data['internal_id']!, _internalIdMeta),
      );
    }
    if (data.containsKey('source_id')) {
      context.handle(
        _sourceIdMeta,
        sourceId.isAcceptableOrUnknown(data['source_id']!, _sourceIdMeta),
      );
    } else if (isInserting) {
      context.missing(_sourceIdMeta);
    }
    if (data.containsKey('original_id')) {
      context.handle(
        _originalIdMeta,
        originalId.isAcceptableOrUnknown(data['original_id']!, _originalIdMeta),
      );
    } else if (isInserting) {
      context.missing(_originalIdMeta);
    }
    if (data.containsKey('title')) {
      context.handle(
        _titleMeta,
        title.isAcceptableOrUnknown(data['title']!, _titleMeta),
      );
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('url')) {
      context.handle(
        _urlMeta,
        url.isAcceptableOrUnknown(data['url']!, _urlMeta),
      );
    } else if (isInserting) {
      context.missing(_urlMeta);
    }
    if (data.containsKey('thumbnail_url')) {
      context.handle(
        _thumbnailUrlMeta,
        thumbnailUrl.isAcceptableOrUnknown(
          data['thumbnail_url']!,
          _thumbnailUrlMeta,
        ),
      );
    }
    if (data.containsKey('creator_profile_id')) {
      context.handle(
        _creatorProfileIdMeta,
        creatorProfileId.isAcceptableOrUnknown(
          data['creator_profile_id']!,
          _creatorProfileIdMeta,
        ),
      );
    }
    if (data.containsKey('creator_profile_name')) {
      context.handle(
        _creatorProfileNameMeta,
        creatorProfileName.isAcceptableOrUnknown(
          data['creator_profile_name']!,
          _creatorProfileNameMeta,
        ),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {internalId};
  @override
  List<Set<GeneratedColumn>> get uniqueKeys => [
    {sourceId, originalId},
  ];
  @override
  LocalBookmarkEntity map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return LocalBookmarkEntity(
      internalId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}internal_id'],
      )!,
      sourceId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}source_id'],
      )!,
      originalId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}original_id'],
      )!,
      title: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}title'],
      )!,
      url: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}url'],
      )!,
      thumbnailUrl: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}thumbnail_url'],
      ),
      creatorProfileId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}creator_profile_id'],
      ),
      creatorProfileName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}creator_profile_name'],
      ),
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
    );
  }

  @override
  $LocalBookmarkTable createAlias(String alias) {
    return $LocalBookmarkTable(attachedDatabase, alias);
  }
}

class LocalBookmarkEntity extends DataClass
    implements Insertable<LocalBookmarkEntity> {
  final int internalId;
  final String sourceId;
  final String originalId;
  final String title;
  final String url;
  final String? thumbnailUrl;
  final String? creatorProfileId;
  final String? creatorProfileName;
  final DateTime createdAt;
  const LocalBookmarkEntity({
    required this.internalId,
    required this.sourceId,
    required this.originalId,
    required this.title,
    required this.url,
    this.thumbnailUrl,
    this.creatorProfileId,
    this.creatorProfileName,
    required this.createdAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['internal_id'] = Variable<int>(internalId);
    map['source_id'] = Variable<String>(sourceId);
    map['original_id'] = Variable<String>(originalId);
    map['title'] = Variable<String>(title);
    map['url'] = Variable<String>(url);
    if (!nullToAbsent || thumbnailUrl != null) {
      map['thumbnail_url'] = Variable<String>(thumbnailUrl);
    }
    if (!nullToAbsent || creatorProfileId != null) {
      map['creator_profile_id'] = Variable<String>(creatorProfileId);
    }
    if (!nullToAbsent || creatorProfileName != null) {
      map['creator_profile_name'] = Variable<String>(creatorProfileName);
    }
    map['created_at'] = Variable<DateTime>(createdAt);
    return map;
  }

  LocalBookmarkCompanion toCompanion(bool nullToAbsent) {
    return LocalBookmarkCompanion(
      internalId: Value(internalId),
      sourceId: Value(sourceId),
      originalId: Value(originalId),
      title: Value(title),
      url: Value(url),
      thumbnailUrl: thumbnailUrl == null && nullToAbsent
          ? const Value.absent()
          : Value(thumbnailUrl),
      creatorProfileId: creatorProfileId == null && nullToAbsent
          ? const Value.absent()
          : Value(creatorProfileId),
      creatorProfileName: creatorProfileName == null && nullToAbsent
          ? const Value.absent()
          : Value(creatorProfileName),
      createdAt: Value(createdAt),
    );
  }

  factory LocalBookmarkEntity.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return LocalBookmarkEntity(
      internalId: serializer.fromJson<int>(json['internalId']),
      sourceId: serializer.fromJson<String>(json['sourceId']),
      originalId: serializer.fromJson<String>(json['originalId']),
      title: serializer.fromJson<String>(json['title']),
      url: serializer.fromJson<String>(json['url']),
      thumbnailUrl: serializer.fromJson<String?>(json['thumbnailUrl']),
      creatorProfileId: serializer.fromJson<String?>(json['creatorProfileId']),
      creatorProfileName: serializer.fromJson<String?>(
        json['creatorProfileName'],
      ),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'internalId': serializer.toJson<int>(internalId),
      'sourceId': serializer.toJson<String>(sourceId),
      'originalId': serializer.toJson<String>(originalId),
      'title': serializer.toJson<String>(title),
      'url': serializer.toJson<String>(url),
      'thumbnailUrl': serializer.toJson<String?>(thumbnailUrl),
      'creatorProfileId': serializer.toJson<String?>(creatorProfileId),
      'creatorProfileName': serializer.toJson<String?>(creatorProfileName),
      'createdAt': serializer.toJson<DateTime>(createdAt),
    };
  }

  LocalBookmarkEntity copyWith({
    int? internalId,
    String? sourceId,
    String? originalId,
    String? title,
    String? url,
    Value<String?> thumbnailUrl = const Value.absent(),
    Value<String?> creatorProfileId = const Value.absent(),
    Value<String?> creatorProfileName = const Value.absent(),
    DateTime? createdAt,
  }) => LocalBookmarkEntity(
    internalId: internalId ?? this.internalId,
    sourceId: sourceId ?? this.sourceId,
    originalId: originalId ?? this.originalId,
    title: title ?? this.title,
    url: url ?? this.url,
    thumbnailUrl: thumbnailUrl.present ? thumbnailUrl.value : this.thumbnailUrl,
    creatorProfileId: creatorProfileId.present
        ? creatorProfileId.value
        : this.creatorProfileId,
    creatorProfileName: creatorProfileName.present
        ? creatorProfileName.value
        : this.creatorProfileName,
    createdAt: createdAt ?? this.createdAt,
  );
  LocalBookmarkEntity copyWithCompanion(LocalBookmarkCompanion data) {
    return LocalBookmarkEntity(
      internalId: data.internalId.present
          ? data.internalId.value
          : this.internalId,
      sourceId: data.sourceId.present ? data.sourceId.value : this.sourceId,
      originalId: data.originalId.present
          ? data.originalId.value
          : this.originalId,
      title: data.title.present ? data.title.value : this.title,
      url: data.url.present ? data.url.value : this.url,
      thumbnailUrl: data.thumbnailUrl.present
          ? data.thumbnailUrl.value
          : this.thumbnailUrl,
      creatorProfileId: data.creatorProfileId.present
          ? data.creatorProfileId.value
          : this.creatorProfileId,
      creatorProfileName: data.creatorProfileName.present
          ? data.creatorProfileName.value
          : this.creatorProfileName,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('LocalBookmarkEntity(')
          ..write('internalId: $internalId, ')
          ..write('sourceId: $sourceId, ')
          ..write('originalId: $originalId, ')
          ..write('title: $title, ')
          ..write('url: $url, ')
          ..write('thumbnailUrl: $thumbnailUrl, ')
          ..write('creatorProfileId: $creatorProfileId, ')
          ..write('creatorProfileName: $creatorProfileName, ')
          ..write('createdAt: $createdAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    internalId,
    sourceId,
    originalId,
    title,
    url,
    thumbnailUrl,
    creatorProfileId,
    creatorProfileName,
    createdAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LocalBookmarkEntity &&
          other.internalId == this.internalId &&
          other.sourceId == this.sourceId &&
          other.originalId == this.originalId &&
          other.title == this.title &&
          other.url == this.url &&
          other.thumbnailUrl == this.thumbnailUrl &&
          other.creatorProfileId == this.creatorProfileId &&
          other.creatorProfileName == this.creatorProfileName &&
          other.createdAt == this.createdAt);
}

class LocalBookmarkCompanion extends UpdateCompanion<LocalBookmarkEntity> {
  final Value<int> internalId;
  final Value<String> sourceId;
  final Value<String> originalId;
  final Value<String> title;
  final Value<String> url;
  final Value<String?> thumbnailUrl;
  final Value<String?> creatorProfileId;
  final Value<String?> creatorProfileName;
  final Value<DateTime> createdAt;
  const LocalBookmarkCompanion({
    this.internalId = const Value.absent(),
    this.sourceId = const Value.absent(),
    this.originalId = const Value.absent(),
    this.title = const Value.absent(),
    this.url = const Value.absent(),
    this.thumbnailUrl = const Value.absent(),
    this.creatorProfileId = const Value.absent(),
    this.creatorProfileName = const Value.absent(),
    this.createdAt = const Value.absent(),
  });
  LocalBookmarkCompanion.insert({
    this.internalId = const Value.absent(),
    required String sourceId,
    required String originalId,
    required String title,
    required String url,
    this.thumbnailUrl = const Value.absent(),
    this.creatorProfileId = const Value.absent(),
    this.creatorProfileName = const Value.absent(),
    this.createdAt = const Value.absent(),
  }) : sourceId = Value(sourceId),
       originalId = Value(originalId),
       title = Value(title),
       url = Value(url);
  static Insertable<LocalBookmarkEntity> custom({
    Expression<int>? internalId,
    Expression<String>? sourceId,
    Expression<String>? originalId,
    Expression<String>? title,
    Expression<String>? url,
    Expression<String>? thumbnailUrl,
    Expression<String>? creatorProfileId,
    Expression<String>? creatorProfileName,
    Expression<DateTime>? createdAt,
  }) {
    return RawValuesInsertable({
      if (internalId != null) 'internal_id': internalId,
      if (sourceId != null) 'source_id': sourceId,
      if (originalId != null) 'original_id': originalId,
      if (title != null) 'title': title,
      if (url != null) 'url': url,
      if (thumbnailUrl != null) 'thumbnail_url': thumbnailUrl,
      if (creatorProfileId != null) 'creator_profile_id': creatorProfileId,
      if (creatorProfileName != null)
        'creator_profile_name': creatorProfileName,
      if (createdAt != null) 'created_at': createdAt,
    });
  }

  LocalBookmarkCompanion copyWith({
    Value<int>? internalId,
    Value<String>? sourceId,
    Value<String>? originalId,
    Value<String>? title,
    Value<String>? url,
    Value<String?>? thumbnailUrl,
    Value<String?>? creatorProfileId,
    Value<String?>? creatorProfileName,
    Value<DateTime>? createdAt,
  }) {
    return LocalBookmarkCompanion(
      internalId: internalId ?? this.internalId,
      sourceId: sourceId ?? this.sourceId,
      originalId: originalId ?? this.originalId,
      title: title ?? this.title,
      url: url ?? this.url,
      thumbnailUrl: thumbnailUrl ?? this.thumbnailUrl,
      creatorProfileId: creatorProfileId ?? this.creatorProfileId,
      creatorProfileName: creatorProfileName ?? this.creatorProfileName,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (internalId.present) {
      map['internal_id'] = Variable<int>(internalId.value);
    }
    if (sourceId.present) {
      map['source_id'] = Variable<String>(sourceId.value);
    }
    if (originalId.present) {
      map['original_id'] = Variable<String>(originalId.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (url.present) {
      map['url'] = Variable<String>(url.value);
    }
    if (thumbnailUrl.present) {
      map['thumbnail_url'] = Variable<String>(thumbnailUrl.value);
    }
    if (creatorProfileId.present) {
      map['creator_profile_id'] = Variable<String>(creatorProfileId.value);
    }
    if (creatorProfileName.present) {
      map['creator_profile_name'] = Variable<String>(creatorProfileName.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LocalBookmarkCompanion(')
          ..write('internalId: $internalId, ')
          ..write('sourceId: $sourceId, ')
          ..write('originalId: $originalId, ')
          ..write('title: $title, ')
          ..write('url: $url, ')
          ..write('thumbnailUrl: $thumbnailUrl, ')
          ..write('creatorProfileId: $creatorProfileId, ')
          ..write('creatorProfileName: $creatorProfileName, ')
          ..write('createdAt: $createdAt')
          ..write(')'))
        .toString();
  }
}

class $LocalPlaylistTable extends LocalPlaylist
    with TableInfo<$LocalPlaylistTable, LocalPlaylistEntity> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LocalPlaylistTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _internalIdMeta = const VerificationMeta(
    'internalId',
  );
  @override
  late final GeneratedColumn<int> internalId = GeneratedColumn<int>(
    'internal_id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _sourceIdMeta = const VerificationMeta(
    'sourceId',
  );
  @override
  late final GeneratedColumn<String> sourceId = GeneratedColumn<String>(
    'source_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
    defaultValue: currentDateAndTime,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<DateTime> updatedAt = GeneratedColumn<DateTime>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
    defaultValue: currentDateAndTime,
  );
  @override
  List<GeneratedColumn> get $columns => [
    internalId,
    sourceId,
    name,
    createdAt,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'local_playlist';
  @override
  VerificationContext validateIntegrity(
    Insertable<LocalPlaylistEntity> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('internal_id')) {
      context.handle(
        _internalIdMeta,
        internalId.isAcceptableOrUnknown(data['internal_id']!, _internalIdMeta),
      );
    }
    if (data.containsKey('source_id')) {
      context.handle(
        _sourceIdMeta,
        sourceId.isAcceptableOrUnknown(data['source_id']!, _sourceIdMeta),
      );
    } else if (isInserting) {
      context.missing(_sourceIdMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {internalId};
  @override
  List<Set<GeneratedColumn>> get uniqueKeys => [
    {sourceId, name},
  ];
  @override
  LocalPlaylistEntity map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return LocalPlaylistEntity(
      internalId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}internal_id'],
      )!,
      sourceId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}source_id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}updated_at'],
      )!,
    );
  }

  @override
  $LocalPlaylistTable createAlias(String alias) {
    return $LocalPlaylistTable(attachedDatabase, alias);
  }
}

class LocalPlaylistEntity extends DataClass
    implements Insertable<LocalPlaylistEntity> {
  final int internalId;
  final String sourceId;
  final String name;
  final DateTime createdAt;
  final DateTime updatedAt;
  const LocalPlaylistEntity({
    required this.internalId,
    required this.sourceId,
    required this.name,
    required this.createdAt,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['internal_id'] = Variable<int>(internalId);
    map['source_id'] = Variable<String>(sourceId);
    map['name'] = Variable<String>(name);
    map['created_at'] = Variable<DateTime>(createdAt);
    map['updated_at'] = Variable<DateTime>(updatedAt);
    return map;
  }

  LocalPlaylistCompanion toCompanion(bool nullToAbsent) {
    return LocalPlaylistCompanion(
      internalId: Value(internalId),
      sourceId: Value(sourceId),
      name: Value(name),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
    );
  }

  factory LocalPlaylistEntity.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return LocalPlaylistEntity(
      internalId: serializer.fromJson<int>(json['internalId']),
      sourceId: serializer.fromJson<String>(json['sourceId']),
      name: serializer.fromJson<String>(json['name']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'internalId': serializer.toJson<int>(internalId),
      'sourceId': serializer.toJson<String>(sourceId),
      'name': serializer.toJson<String>(name),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
    };
  }

  LocalPlaylistEntity copyWith({
    int? internalId,
    String? sourceId,
    String? name,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) => LocalPlaylistEntity(
    internalId: internalId ?? this.internalId,
    sourceId: sourceId ?? this.sourceId,
    name: name ?? this.name,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  LocalPlaylistEntity copyWithCompanion(LocalPlaylistCompanion data) {
    return LocalPlaylistEntity(
      internalId: data.internalId.present
          ? data.internalId.value
          : this.internalId,
      sourceId: data.sourceId.present ? data.sourceId.value : this.sourceId,
      name: data.name.present ? data.name.value : this.name,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('LocalPlaylistEntity(')
          ..write('internalId: $internalId, ')
          ..write('sourceId: $sourceId, ')
          ..write('name: $name, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(internalId, sourceId, name, createdAt, updatedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LocalPlaylistEntity &&
          other.internalId == this.internalId &&
          other.sourceId == this.sourceId &&
          other.name == this.name &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt);
}

class LocalPlaylistCompanion extends UpdateCompanion<LocalPlaylistEntity> {
  final Value<int> internalId;
  final Value<String> sourceId;
  final Value<String> name;
  final Value<DateTime> createdAt;
  final Value<DateTime> updatedAt;
  const LocalPlaylistCompanion({
    this.internalId = const Value.absent(),
    this.sourceId = const Value.absent(),
    this.name = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
  });
  LocalPlaylistCompanion.insert({
    this.internalId = const Value.absent(),
    required String sourceId,
    required String name,
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
  }) : sourceId = Value(sourceId),
       name = Value(name);
  static Insertable<LocalPlaylistEntity> custom({
    Expression<int>? internalId,
    Expression<String>? sourceId,
    Expression<String>? name,
    Expression<DateTime>? createdAt,
    Expression<DateTime>? updatedAt,
  }) {
    return RawValuesInsertable({
      if (internalId != null) 'internal_id': internalId,
      if (sourceId != null) 'source_id': sourceId,
      if (name != null) 'name': name,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
    });
  }

  LocalPlaylistCompanion copyWith({
    Value<int>? internalId,
    Value<String>? sourceId,
    Value<String>? name,
    Value<DateTime>? createdAt,
    Value<DateTime>? updatedAt,
  }) {
    return LocalPlaylistCompanion(
      internalId: internalId ?? this.internalId,
      sourceId: sourceId ?? this.sourceId,
      name: name ?? this.name,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (internalId.present) {
      map['internal_id'] = Variable<int>(internalId.value);
    }
    if (sourceId.present) {
      map['source_id'] = Variable<String>(sourceId.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<DateTime>(updatedAt.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LocalPlaylistCompanion(')
          ..write('internalId: $internalId, ')
          ..write('sourceId: $sourceId, ')
          ..write('name: $name, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }
}

class $LocalPlaylistItemTable extends LocalPlaylistItem
    with TableInfo<$LocalPlaylistItemTable, LocalPlaylistItemEntity> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LocalPlaylistItemTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _internalIdMeta = const VerificationMeta(
    'internalId',
  );
  @override
  late final GeneratedColumn<int> internalId = GeneratedColumn<int>(
    'internal_id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _playlistIdMeta = const VerificationMeta(
    'playlistId',
  );
  @override
  late final GeneratedColumn<int> playlistId = GeneratedColumn<int>(
    'playlist_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES local_playlist (internal_id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _sourceIdMeta = const VerificationMeta(
    'sourceId',
  );
  @override
  late final GeneratedColumn<String> sourceId = GeneratedColumn<String>(
    'source_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _originalIdMeta = const VerificationMeta(
    'originalId',
  );
  @override
  late final GeneratedColumn<String> originalId = GeneratedColumn<String>(
    'original_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  @override
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
    'title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _urlMeta = const VerificationMeta('url');
  @override
  late final GeneratedColumn<String> url = GeneratedColumn<String>(
    'url',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _thumbnailUrlMeta = const VerificationMeta(
    'thumbnailUrl',
  );
  @override
  late final GeneratedColumn<String> thumbnailUrl = GeneratedColumn<String>(
    'thumbnail_url',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _positionMeta = const VerificationMeta(
    'position',
  );
  @override
  late final GeneratedColumn<int> position = GeneratedColumn<int>(
    'position',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _addedAtMeta = const VerificationMeta(
    'addedAt',
  );
  @override
  late final GeneratedColumn<DateTime> addedAt = GeneratedColumn<DateTime>(
    'added_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
    defaultValue: currentDateAndTime,
  );
  @override
  List<GeneratedColumn> get $columns => [
    internalId,
    playlistId,
    sourceId,
    originalId,
    title,
    url,
    thumbnailUrl,
    position,
    addedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'local_playlist_item';
  @override
  VerificationContext validateIntegrity(
    Insertable<LocalPlaylistItemEntity> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('internal_id')) {
      context.handle(
        _internalIdMeta,
        internalId.isAcceptableOrUnknown(data['internal_id']!, _internalIdMeta),
      );
    }
    if (data.containsKey('playlist_id')) {
      context.handle(
        _playlistIdMeta,
        playlistId.isAcceptableOrUnknown(data['playlist_id']!, _playlistIdMeta),
      );
    } else if (isInserting) {
      context.missing(_playlistIdMeta);
    }
    if (data.containsKey('source_id')) {
      context.handle(
        _sourceIdMeta,
        sourceId.isAcceptableOrUnknown(data['source_id']!, _sourceIdMeta),
      );
    } else if (isInserting) {
      context.missing(_sourceIdMeta);
    }
    if (data.containsKey('original_id')) {
      context.handle(
        _originalIdMeta,
        originalId.isAcceptableOrUnknown(data['original_id']!, _originalIdMeta),
      );
    } else if (isInserting) {
      context.missing(_originalIdMeta);
    }
    if (data.containsKey('title')) {
      context.handle(
        _titleMeta,
        title.isAcceptableOrUnknown(data['title']!, _titleMeta),
      );
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('url')) {
      context.handle(
        _urlMeta,
        url.isAcceptableOrUnknown(data['url']!, _urlMeta),
      );
    } else if (isInserting) {
      context.missing(_urlMeta);
    }
    if (data.containsKey('thumbnail_url')) {
      context.handle(
        _thumbnailUrlMeta,
        thumbnailUrl.isAcceptableOrUnknown(
          data['thumbnail_url']!,
          _thumbnailUrlMeta,
        ),
      );
    }
    if (data.containsKey('position')) {
      context.handle(
        _positionMeta,
        position.isAcceptableOrUnknown(data['position']!, _positionMeta),
      );
    } else if (isInserting) {
      context.missing(_positionMeta);
    }
    if (data.containsKey('added_at')) {
      context.handle(
        _addedAtMeta,
        addedAt.isAcceptableOrUnknown(data['added_at']!, _addedAtMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {internalId};
  @override
  LocalPlaylistItemEntity map(
    Map<String, dynamic> data, {
    String? tablePrefix,
  }) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return LocalPlaylistItemEntity(
      internalId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}internal_id'],
      )!,
      playlistId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}playlist_id'],
      )!,
      sourceId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}source_id'],
      )!,
      originalId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}original_id'],
      )!,
      title: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}title'],
      )!,
      url: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}url'],
      )!,
      thumbnailUrl: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}thumbnail_url'],
      ),
      position: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}position'],
      )!,
      addedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}added_at'],
      )!,
    );
  }

  @override
  $LocalPlaylistItemTable createAlias(String alias) {
    return $LocalPlaylistItemTable(attachedDatabase, alias);
  }
}

class LocalPlaylistItemEntity extends DataClass
    implements Insertable<LocalPlaylistItemEntity> {
  final int internalId;
  final int playlistId;
  final String sourceId;
  final String originalId;
  final String title;
  final String url;
  final String? thumbnailUrl;
  final int position;
  final DateTime addedAt;
  const LocalPlaylistItemEntity({
    required this.internalId,
    required this.playlistId,
    required this.sourceId,
    required this.originalId,
    required this.title,
    required this.url,
    this.thumbnailUrl,
    required this.position,
    required this.addedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['internal_id'] = Variable<int>(internalId);
    map['playlist_id'] = Variable<int>(playlistId);
    map['source_id'] = Variable<String>(sourceId);
    map['original_id'] = Variable<String>(originalId);
    map['title'] = Variable<String>(title);
    map['url'] = Variable<String>(url);
    if (!nullToAbsent || thumbnailUrl != null) {
      map['thumbnail_url'] = Variable<String>(thumbnailUrl);
    }
    map['position'] = Variable<int>(position);
    map['added_at'] = Variable<DateTime>(addedAt);
    return map;
  }

  LocalPlaylistItemCompanion toCompanion(bool nullToAbsent) {
    return LocalPlaylistItemCompanion(
      internalId: Value(internalId),
      playlistId: Value(playlistId),
      sourceId: Value(sourceId),
      originalId: Value(originalId),
      title: Value(title),
      url: Value(url),
      thumbnailUrl: thumbnailUrl == null && nullToAbsent
          ? const Value.absent()
          : Value(thumbnailUrl),
      position: Value(position),
      addedAt: Value(addedAt),
    );
  }

  factory LocalPlaylistItemEntity.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return LocalPlaylistItemEntity(
      internalId: serializer.fromJson<int>(json['internalId']),
      playlistId: serializer.fromJson<int>(json['playlistId']),
      sourceId: serializer.fromJson<String>(json['sourceId']),
      originalId: serializer.fromJson<String>(json['originalId']),
      title: serializer.fromJson<String>(json['title']),
      url: serializer.fromJson<String>(json['url']),
      thumbnailUrl: serializer.fromJson<String?>(json['thumbnailUrl']),
      position: serializer.fromJson<int>(json['position']),
      addedAt: serializer.fromJson<DateTime>(json['addedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'internalId': serializer.toJson<int>(internalId),
      'playlistId': serializer.toJson<int>(playlistId),
      'sourceId': serializer.toJson<String>(sourceId),
      'originalId': serializer.toJson<String>(originalId),
      'title': serializer.toJson<String>(title),
      'url': serializer.toJson<String>(url),
      'thumbnailUrl': serializer.toJson<String?>(thumbnailUrl),
      'position': serializer.toJson<int>(position),
      'addedAt': serializer.toJson<DateTime>(addedAt),
    };
  }

  LocalPlaylistItemEntity copyWith({
    int? internalId,
    int? playlistId,
    String? sourceId,
    String? originalId,
    String? title,
    String? url,
    Value<String?> thumbnailUrl = const Value.absent(),
    int? position,
    DateTime? addedAt,
  }) => LocalPlaylistItemEntity(
    internalId: internalId ?? this.internalId,
    playlistId: playlistId ?? this.playlistId,
    sourceId: sourceId ?? this.sourceId,
    originalId: originalId ?? this.originalId,
    title: title ?? this.title,
    url: url ?? this.url,
    thumbnailUrl: thumbnailUrl.present ? thumbnailUrl.value : this.thumbnailUrl,
    position: position ?? this.position,
    addedAt: addedAt ?? this.addedAt,
  );
  LocalPlaylistItemEntity copyWithCompanion(LocalPlaylistItemCompanion data) {
    return LocalPlaylistItemEntity(
      internalId: data.internalId.present
          ? data.internalId.value
          : this.internalId,
      playlistId: data.playlistId.present
          ? data.playlistId.value
          : this.playlistId,
      sourceId: data.sourceId.present ? data.sourceId.value : this.sourceId,
      originalId: data.originalId.present
          ? data.originalId.value
          : this.originalId,
      title: data.title.present ? data.title.value : this.title,
      url: data.url.present ? data.url.value : this.url,
      thumbnailUrl: data.thumbnailUrl.present
          ? data.thumbnailUrl.value
          : this.thumbnailUrl,
      position: data.position.present ? data.position.value : this.position,
      addedAt: data.addedAt.present ? data.addedAt.value : this.addedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('LocalPlaylistItemEntity(')
          ..write('internalId: $internalId, ')
          ..write('playlistId: $playlistId, ')
          ..write('sourceId: $sourceId, ')
          ..write('originalId: $originalId, ')
          ..write('title: $title, ')
          ..write('url: $url, ')
          ..write('thumbnailUrl: $thumbnailUrl, ')
          ..write('position: $position, ')
          ..write('addedAt: $addedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    internalId,
    playlistId,
    sourceId,
    originalId,
    title,
    url,
    thumbnailUrl,
    position,
    addedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LocalPlaylistItemEntity &&
          other.internalId == this.internalId &&
          other.playlistId == this.playlistId &&
          other.sourceId == this.sourceId &&
          other.originalId == this.originalId &&
          other.title == this.title &&
          other.url == this.url &&
          other.thumbnailUrl == this.thumbnailUrl &&
          other.position == this.position &&
          other.addedAt == this.addedAt);
}

class LocalPlaylistItemCompanion
    extends UpdateCompanion<LocalPlaylistItemEntity> {
  final Value<int> internalId;
  final Value<int> playlistId;
  final Value<String> sourceId;
  final Value<String> originalId;
  final Value<String> title;
  final Value<String> url;
  final Value<String?> thumbnailUrl;
  final Value<int> position;
  final Value<DateTime> addedAt;
  const LocalPlaylistItemCompanion({
    this.internalId = const Value.absent(),
    this.playlistId = const Value.absent(),
    this.sourceId = const Value.absent(),
    this.originalId = const Value.absent(),
    this.title = const Value.absent(),
    this.url = const Value.absent(),
    this.thumbnailUrl = const Value.absent(),
    this.position = const Value.absent(),
    this.addedAt = const Value.absent(),
  });
  LocalPlaylistItemCompanion.insert({
    this.internalId = const Value.absent(),
    required int playlistId,
    required String sourceId,
    required String originalId,
    required String title,
    required String url,
    this.thumbnailUrl = const Value.absent(),
    required int position,
    this.addedAt = const Value.absent(),
  }) : playlistId = Value(playlistId),
       sourceId = Value(sourceId),
       originalId = Value(originalId),
       title = Value(title),
       url = Value(url),
       position = Value(position);
  static Insertable<LocalPlaylistItemEntity> custom({
    Expression<int>? internalId,
    Expression<int>? playlistId,
    Expression<String>? sourceId,
    Expression<String>? originalId,
    Expression<String>? title,
    Expression<String>? url,
    Expression<String>? thumbnailUrl,
    Expression<int>? position,
    Expression<DateTime>? addedAt,
  }) {
    return RawValuesInsertable({
      if (internalId != null) 'internal_id': internalId,
      if (playlistId != null) 'playlist_id': playlistId,
      if (sourceId != null) 'source_id': sourceId,
      if (originalId != null) 'original_id': originalId,
      if (title != null) 'title': title,
      if (url != null) 'url': url,
      if (thumbnailUrl != null) 'thumbnail_url': thumbnailUrl,
      if (position != null) 'position': position,
      if (addedAt != null) 'added_at': addedAt,
    });
  }

  LocalPlaylistItemCompanion copyWith({
    Value<int>? internalId,
    Value<int>? playlistId,
    Value<String>? sourceId,
    Value<String>? originalId,
    Value<String>? title,
    Value<String>? url,
    Value<String?>? thumbnailUrl,
    Value<int>? position,
    Value<DateTime>? addedAt,
  }) {
    return LocalPlaylistItemCompanion(
      internalId: internalId ?? this.internalId,
      playlistId: playlistId ?? this.playlistId,
      sourceId: sourceId ?? this.sourceId,
      originalId: originalId ?? this.originalId,
      title: title ?? this.title,
      url: url ?? this.url,
      thumbnailUrl: thumbnailUrl ?? this.thumbnailUrl,
      position: position ?? this.position,
      addedAt: addedAt ?? this.addedAt,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (internalId.present) {
      map['internal_id'] = Variable<int>(internalId.value);
    }
    if (playlistId.present) {
      map['playlist_id'] = Variable<int>(playlistId.value);
    }
    if (sourceId.present) {
      map['source_id'] = Variable<String>(sourceId.value);
    }
    if (originalId.present) {
      map['original_id'] = Variable<String>(originalId.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (url.present) {
      map['url'] = Variable<String>(url.value);
    }
    if (thumbnailUrl.present) {
      map['thumbnail_url'] = Variable<String>(thumbnailUrl.value);
    }
    if (position.present) {
      map['position'] = Variable<int>(position.value);
    }
    if (addedAt.present) {
      map['added_at'] = Variable<DateTime>(addedAt.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LocalPlaylistItemCompanion(')
          ..write('internalId: $internalId, ')
          ..write('playlistId: $playlistId, ')
          ..write('sourceId: $sourceId, ')
          ..write('originalId: $originalId, ')
          ..write('title: $title, ')
          ..write('url: $url, ')
          ..write('thumbnailUrl: $thumbnailUrl, ')
          ..write('position: $position, ')
          ..write('addedAt: $addedAt')
          ..write(')'))
        .toString();
  }
}

class $LocalSubscriptionTable extends LocalSubscription
    with TableInfo<$LocalSubscriptionTable, LocalSubscriptionEntity> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LocalSubscriptionTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _internalIdMeta = const VerificationMeta(
    'internalId',
  );
  @override
  late final GeneratedColumn<int> internalId = GeneratedColumn<int>(
    'internal_id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _sourceIdMeta = const VerificationMeta(
    'sourceId',
  );
  @override
  late final GeneratedColumn<String> sourceId = GeneratedColumn<String>(
    'source_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _originalIdMeta = const VerificationMeta(
    'originalId',
  );
  @override
  late final GeneratedColumn<String> originalId = GeneratedColumn<String>(
    'original_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _thumbnailUrlMeta = const VerificationMeta(
    'thumbnailUrl',
  );
  @override
  late final GeneratedColumn<String> thumbnailUrl = GeneratedColumn<String>(
    'thumbnail_url',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _groupNameMeta = const VerificationMeta(
    'groupName',
  );
  @override
  late final GeneratedColumn<String> groupName = GeneratedColumn<String>(
    'group_name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _subscribedAtMeta = const VerificationMeta(
    'subscribedAt',
  );
  @override
  late final GeneratedColumn<DateTime> subscribedAt = GeneratedColumn<DateTime>(
    'subscribed_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
    defaultValue: currentDateAndTime,
  );
  static const VerificationMeta _initialSyncCompletedAtMeta =
      const VerificationMeta('initialSyncCompletedAt');
  @override
  late final GeneratedColumn<DateTime> initialSyncCompletedAt =
      GeneratedColumn<DateTime>(
        'initial_sync_completed_at',
        aliasedName,
        true,
        type: DriftSqlType.dateTime,
        requiredDuringInsert: false,
      );
  @override
  List<GeneratedColumn> get $columns => [
    internalId,
    sourceId,
    originalId,
    name,
    thumbnailUrl,
    groupName,
    subscribedAt,
    initialSyncCompletedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'local_subscription';
  @override
  VerificationContext validateIntegrity(
    Insertable<LocalSubscriptionEntity> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('internal_id')) {
      context.handle(
        _internalIdMeta,
        internalId.isAcceptableOrUnknown(data['internal_id']!, _internalIdMeta),
      );
    }
    if (data.containsKey('source_id')) {
      context.handle(
        _sourceIdMeta,
        sourceId.isAcceptableOrUnknown(data['source_id']!, _sourceIdMeta),
      );
    } else if (isInserting) {
      context.missing(_sourceIdMeta);
    }
    if (data.containsKey('original_id')) {
      context.handle(
        _originalIdMeta,
        originalId.isAcceptableOrUnknown(data['original_id']!, _originalIdMeta),
      );
    } else if (isInserting) {
      context.missing(_originalIdMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('thumbnail_url')) {
      context.handle(
        _thumbnailUrlMeta,
        thumbnailUrl.isAcceptableOrUnknown(
          data['thumbnail_url']!,
          _thumbnailUrlMeta,
        ),
      );
    }
    if (data.containsKey('group_name')) {
      context.handle(
        _groupNameMeta,
        groupName.isAcceptableOrUnknown(data['group_name']!, _groupNameMeta),
      );
    }
    if (data.containsKey('subscribed_at')) {
      context.handle(
        _subscribedAtMeta,
        subscribedAt.isAcceptableOrUnknown(
          data['subscribed_at']!,
          _subscribedAtMeta,
        ),
      );
    }
    if (data.containsKey('initial_sync_completed_at')) {
      context.handle(
        _initialSyncCompletedAtMeta,
        initialSyncCompletedAt.isAcceptableOrUnknown(
          data['initial_sync_completed_at']!,
          _initialSyncCompletedAtMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {internalId};
  @override
  List<Set<GeneratedColumn>> get uniqueKeys => [
    {sourceId, originalId},
  ];
  @override
  LocalSubscriptionEntity map(
    Map<String, dynamic> data, {
    String? tablePrefix,
  }) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return LocalSubscriptionEntity(
      internalId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}internal_id'],
      )!,
      sourceId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}source_id'],
      )!,
      originalId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}original_id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      thumbnailUrl: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}thumbnail_url'],
      ),
      groupName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}group_name'],
      )!,
      subscribedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}subscribed_at'],
      )!,
      initialSyncCompletedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}initial_sync_completed_at'],
      ),
    );
  }

  @override
  $LocalSubscriptionTable createAlias(String alias) {
    return $LocalSubscriptionTable(attachedDatabase, alias);
  }
}

class LocalSubscriptionEntity extends DataClass
    implements Insertable<LocalSubscriptionEntity> {
  final int internalId;
  final String sourceId;
  final String originalId;
  final String name;
  final String? thumbnailUrl;
  final String groupName;
  final DateTime subscribedAt;
  final DateTime? initialSyncCompletedAt;
  const LocalSubscriptionEntity({
    required this.internalId,
    required this.sourceId,
    required this.originalId,
    required this.name,
    this.thumbnailUrl,
    required this.groupName,
    required this.subscribedAt,
    this.initialSyncCompletedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['internal_id'] = Variable<int>(internalId);
    map['source_id'] = Variable<String>(sourceId);
    map['original_id'] = Variable<String>(originalId);
    map['name'] = Variable<String>(name);
    if (!nullToAbsent || thumbnailUrl != null) {
      map['thumbnail_url'] = Variable<String>(thumbnailUrl);
    }
    map['group_name'] = Variable<String>(groupName);
    map['subscribed_at'] = Variable<DateTime>(subscribedAt);
    if (!nullToAbsent || initialSyncCompletedAt != null) {
      map['initial_sync_completed_at'] = Variable<DateTime>(
        initialSyncCompletedAt,
      );
    }
    return map;
  }

  LocalSubscriptionCompanion toCompanion(bool nullToAbsent) {
    return LocalSubscriptionCompanion(
      internalId: Value(internalId),
      sourceId: Value(sourceId),
      originalId: Value(originalId),
      name: Value(name),
      thumbnailUrl: thumbnailUrl == null && nullToAbsent
          ? const Value.absent()
          : Value(thumbnailUrl),
      groupName: Value(groupName),
      subscribedAt: Value(subscribedAt),
      initialSyncCompletedAt: initialSyncCompletedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(initialSyncCompletedAt),
    );
  }

  factory LocalSubscriptionEntity.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return LocalSubscriptionEntity(
      internalId: serializer.fromJson<int>(json['internalId']),
      sourceId: serializer.fromJson<String>(json['sourceId']),
      originalId: serializer.fromJson<String>(json['originalId']),
      name: serializer.fromJson<String>(json['name']),
      thumbnailUrl: serializer.fromJson<String?>(json['thumbnailUrl']),
      groupName: serializer.fromJson<String>(json['groupName']),
      subscribedAt: serializer.fromJson<DateTime>(json['subscribedAt']),
      initialSyncCompletedAt: serializer.fromJson<DateTime?>(
        json['initialSyncCompletedAt'],
      ),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'internalId': serializer.toJson<int>(internalId),
      'sourceId': serializer.toJson<String>(sourceId),
      'originalId': serializer.toJson<String>(originalId),
      'name': serializer.toJson<String>(name),
      'thumbnailUrl': serializer.toJson<String?>(thumbnailUrl),
      'groupName': serializer.toJson<String>(groupName),
      'subscribedAt': serializer.toJson<DateTime>(subscribedAt),
      'initialSyncCompletedAt': serializer.toJson<DateTime?>(
        initialSyncCompletedAt,
      ),
    };
  }

  LocalSubscriptionEntity copyWith({
    int? internalId,
    String? sourceId,
    String? originalId,
    String? name,
    Value<String?> thumbnailUrl = const Value.absent(),
    String? groupName,
    DateTime? subscribedAt,
    Value<DateTime?> initialSyncCompletedAt = const Value.absent(),
  }) => LocalSubscriptionEntity(
    internalId: internalId ?? this.internalId,
    sourceId: sourceId ?? this.sourceId,
    originalId: originalId ?? this.originalId,
    name: name ?? this.name,
    thumbnailUrl: thumbnailUrl.present ? thumbnailUrl.value : this.thumbnailUrl,
    groupName: groupName ?? this.groupName,
    subscribedAt: subscribedAt ?? this.subscribedAt,
    initialSyncCompletedAt: initialSyncCompletedAt.present
        ? initialSyncCompletedAt.value
        : this.initialSyncCompletedAt,
  );
  LocalSubscriptionEntity copyWithCompanion(LocalSubscriptionCompanion data) {
    return LocalSubscriptionEntity(
      internalId: data.internalId.present
          ? data.internalId.value
          : this.internalId,
      sourceId: data.sourceId.present ? data.sourceId.value : this.sourceId,
      originalId: data.originalId.present
          ? data.originalId.value
          : this.originalId,
      name: data.name.present ? data.name.value : this.name,
      thumbnailUrl: data.thumbnailUrl.present
          ? data.thumbnailUrl.value
          : this.thumbnailUrl,
      groupName: data.groupName.present ? data.groupName.value : this.groupName,
      subscribedAt: data.subscribedAt.present
          ? data.subscribedAt.value
          : this.subscribedAt,
      initialSyncCompletedAt: data.initialSyncCompletedAt.present
          ? data.initialSyncCompletedAt.value
          : this.initialSyncCompletedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('LocalSubscriptionEntity(')
          ..write('internalId: $internalId, ')
          ..write('sourceId: $sourceId, ')
          ..write('originalId: $originalId, ')
          ..write('name: $name, ')
          ..write('thumbnailUrl: $thumbnailUrl, ')
          ..write('groupName: $groupName, ')
          ..write('subscribedAt: $subscribedAt, ')
          ..write('initialSyncCompletedAt: $initialSyncCompletedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    internalId,
    sourceId,
    originalId,
    name,
    thumbnailUrl,
    groupName,
    subscribedAt,
    initialSyncCompletedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LocalSubscriptionEntity &&
          other.internalId == this.internalId &&
          other.sourceId == this.sourceId &&
          other.originalId == this.originalId &&
          other.name == this.name &&
          other.thumbnailUrl == this.thumbnailUrl &&
          other.groupName == this.groupName &&
          other.subscribedAt == this.subscribedAt &&
          other.initialSyncCompletedAt == this.initialSyncCompletedAt);
}

class LocalSubscriptionCompanion
    extends UpdateCompanion<LocalSubscriptionEntity> {
  final Value<int> internalId;
  final Value<String> sourceId;
  final Value<String> originalId;
  final Value<String> name;
  final Value<String?> thumbnailUrl;
  final Value<String> groupName;
  final Value<DateTime> subscribedAt;
  final Value<DateTime?> initialSyncCompletedAt;
  const LocalSubscriptionCompanion({
    this.internalId = const Value.absent(),
    this.sourceId = const Value.absent(),
    this.originalId = const Value.absent(),
    this.name = const Value.absent(),
    this.thumbnailUrl = const Value.absent(),
    this.groupName = const Value.absent(),
    this.subscribedAt = const Value.absent(),
    this.initialSyncCompletedAt = const Value.absent(),
  });
  LocalSubscriptionCompanion.insert({
    this.internalId = const Value.absent(),
    required String sourceId,
    required String originalId,
    required String name,
    this.thumbnailUrl = const Value.absent(),
    this.groupName = const Value.absent(),
    this.subscribedAt = const Value.absent(),
    this.initialSyncCompletedAt = const Value.absent(),
  }) : sourceId = Value(sourceId),
       originalId = Value(originalId),
       name = Value(name);
  static Insertable<LocalSubscriptionEntity> custom({
    Expression<int>? internalId,
    Expression<String>? sourceId,
    Expression<String>? originalId,
    Expression<String>? name,
    Expression<String>? thumbnailUrl,
    Expression<String>? groupName,
    Expression<DateTime>? subscribedAt,
    Expression<DateTime>? initialSyncCompletedAt,
  }) {
    return RawValuesInsertable({
      if (internalId != null) 'internal_id': internalId,
      if (sourceId != null) 'source_id': sourceId,
      if (originalId != null) 'original_id': originalId,
      if (name != null) 'name': name,
      if (thumbnailUrl != null) 'thumbnail_url': thumbnailUrl,
      if (groupName != null) 'group_name': groupName,
      if (subscribedAt != null) 'subscribed_at': subscribedAt,
      if (initialSyncCompletedAt != null)
        'initial_sync_completed_at': initialSyncCompletedAt,
    });
  }

  LocalSubscriptionCompanion copyWith({
    Value<int>? internalId,
    Value<String>? sourceId,
    Value<String>? originalId,
    Value<String>? name,
    Value<String?>? thumbnailUrl,
    Value<String>? groupName,
    Value<DateTime>? subscribedAt,
    Value<DateTime?>? initialSyncCompletedAt,
  }) {
    return LocalSubscriptionCompanion(
      internalId: internalId ?? this.internalId,
      sourceId: sourceId ?? this.sourceId,
      originalId: originalId ?? this.originalId,
      name: name ?? this.name,
      thumbnailUrl: thumbnailUrl ?? this.thumbnailUrl,
      groupName: groupName ?? this.groupName,
      subscribedAt: subscribedAt ?? this.subscribedAt,
      initialSyncCompletedAt:
          initialSyncCompletedAt ?? this.initialSyncCompletedAt,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (internalId.present) {
      map['internal_id'] = Variable<int>(internalId.value);
    }
    if (sourceId.present) {
      map['source_id'] = Variable<String>(sourceId.value);
    }
    if (originalId.present) {
      map['original_id'] = Variable<String>(originalId.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (thumbnailUrl.present) {
      map['thumbnail_url'] = Variable<String>(thumbnailUrl.value);
    }
    if (groupName.present) {
      map['group_name'] = Variable<String>(groupName.value);
    }
    if (subscribedAt.present) {
      map['subscribed_at'] = Variable<DateTime>(subscribedAt.value);
    }
    if (initialSyncCompletedAt.present) {
      map['initial_sync_completed_at'] = Variable<DateTime>(
        initialSyncCompletedAt.value,
      );
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LocalSubscriptionCompanion(')
          ..write('internalId: $internalId, ')
          ..write('sourceId: $sourceId, ')
          ..write('originalId: $originalId, ')
          ..write('name: $name, ')
          ..write('thumbnailUrl: $thumbnailUrl, ')
          ..write('groupName: $groupName, ')
          ..write('subscribedAt: $subscribedAt, ')
          ..write('initialSyncCompletedAt: $initialSyncCompletedAt')
          ..write(')'))
        .toString();
  }
}

class $LocalWatchLaterTable extends LocalWatchLater
    with TableInfo<$LocalWatchLaterTable, LocalWatchLaterEntity> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LocalWatchLaterTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _internalIdMeta = const VerificationMeta(
    'internalId',
  );
  @override
  late final GeneratedColumn<int> internalId = GeneratedColumn<int>(
    'internal_id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _sourceIdMeta = const VerificationMeta(
    'sourceId',
  );
  @override
  late final GeneratedColumn<String> sourceId = GeneratedColumn<String>(
    'source_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _originalIdMeta = const VerificationMeta(
    'originalId',
  );
  @override
  late final GeneratedColumn<String> originalId = GeneratedColumn<String>(
    'original_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  @override
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
    'title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _urlMeta = const VerificationMeta('url');
  @override
  late final GeneratedColumn<String> url = GeneratedColumn<String>(
    'url',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _thumbnailUrlMeta = const VerificationMeta(
    'thumbnailUrl',
  );
  @override
  late final GeneratedColumn<String> thumbnailUrl = GeneratedColumn<String>(
    'thumbnail_url',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _creatorProfileIdMeta = const VerificationMeta(
    'creatorProfileId',
  );
  @override
  late final GeneratedColumn<String> creatorProfileId = GeneratedColumn<String>(
    'creator_profile_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _creatorProfileNameMeta =
      const VerificationMeta('creatorProfileName');
  @override
  late final GeneratedColumn<String> creatorProfileName =
      GeneratedColumn<String>(
        'creator_profile_name',
        aliasedName,
        true,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _savedAtMeta = const VerificationMeta(
    'savedAt',
  );
  @override
  late final GeneratedColumn<DateTime> savedAt = GeneratedColumn<DateTime>(
    'saved_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
    defaultValue: currentDateAndTime,
  );
  @override
  List<GeneratedColumn> get $columns => [
    internalId,
    sourceId,
    originalId,
    title,
    url,
    thumbnailUrl,
    creatorProfileId,
    creatorProfileName,
    savedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'local_watch_later';
  @override
  VerificationContext validateIntegrity(
    Insertable<LocalWatchLaterEntity> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('internal_id')) {
      context.handle(
        _internalIdMeta,
        internalId.isAcceptableOrUnknown(data['internal_id']!, _internalIdMeta),
      );
    }
    if (data.containsKey('source_id')) {
      context.handle(
        _sourceIdMeta,
        sourceId.isAcceptableOrUnknown(data['source_id']!, _sourceIdMeta),
      );
    } else if (isInserting) {
      context.missing(_sourceIdMeta);
    }
    if (data.containsKey('original_id')) {
      context.handle(
        _originalIdMeta,
        originalId.isAcceptableOrUnknown(data['original_id']!, _originalIdMeta),
      );
    } else if (isInserting) {
      context.missing(_originalIdMeta);
    }
    if (data.containsKey('title')) {
      context.handle(
        _titleMeta,
        title.isAcceptableOrUnknown(data['title']!, _titleMeta),
      );
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('url')) {
      context.handle(
        _urlMeta,
        url.isAcceptableOrUnknown(data['url']!, _urlMeta),
      );
    } else if (isInserting) {
      context.missing(_urlMeta);
    }
    if (data.containsKey('thumbnail_url')) {
      context.handle(
        _thumbnailUrlMeta,
        thumbnailUrl.isAcceptableOrUnknown(
          data['thumbnail_url']!,
          _thumbnailUrlMeta,
        ),
      );
    }
    if (data.containsKey('creator_profile_id')) {
      context.handle(
        _creatorProfileIdMeta,
        creatorProfileId.isAcceptableOrUnknown(
          data['creator_profile_id']!,
          _creatorProfileIdMeta,
        ),
      );
    }
    if (data.containsKey('creator_profile_name')) {
      context.handle(
        _creatorProfileNameMeta,
        creatorProfileName.isAcceptableOrUnknown(
          data['creator_profile_name']!,
          _creatorProfileNameMeta,
        ),
      );
    }
    if (data.containsKey('saved_at')) {
      context.handle(
        _savedAtMeta,
        savedAt.isAcceptableOrUnknown(data['saved_at']!, _savedAtMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {internalId};
  @override
  List<Set<GeneratedColumn>> get uniqueKeys => [
    {sourceId, originalId},
  ];
  @override
  LocalWatchLaterEntity map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return LocalWatchLaterEntity(
      internalId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}internal_id'],
      )!,
      sourceId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}source_id'],
      )!,
      originalId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}original_id'],
      )!,
      title: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}title'],
      )!,
      url: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}url'],
      )!,
      thumbnailUrl: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}thumbnail_url'],
      ),
      creatorProfileId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}creator_profile_id'],
      ),
      creatorProfileName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}creator_profile_name'],
      ),
      savedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}saved_at'],
      )!,
    );
  }

  @override
  $LocalWatchLaterTable createAlias(String alias) {
    return $LocalWatchLaterTable(attachedDatabase, alias);
  }
}

class LocalWatchLaterEntity extends DataClass
    implements Insertable<LocalWatchLaterEntity> {
  final int internalId;
  final String sourceId;
  final String originalId;
  final String title;
  final String url;
  final String? thumbnailUrl;
  final String? creatorProfileId;
  final String? creatorProfileName;
  final DateTime savedAt;
  const LocalWatchLaterEntity({
    required this.internalId,
    required this.sourceId,
    required this.originalId,
    required this.title,
    required this.url,
    this.thumbnailUrl,
    this.creatorProfileId,
    this.creatorProfileName,
    required this.savedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['internal_id'] = Variable<int>(internalId);
    map['source_id'] = Variable<String>(sourceId);
    map['original_id'] = Variable<String>(originalId);
    map['title'] = Variable<String>(title);
    map['url'] = Variable<String>(url);
    if (!nullToAbsent || thumbnailUrl != null) {
      map['thumbnail_url'] = Variable<String>(thumbnailUrl);
    }
    if (!nullToAbsent || creatorProfileId != null) {
      map['creator_profile_id'] = Variable<String>(creatorProfileId);
    }
    if (!nullToAbsent || creatorProfileName != null) {
      map['creator_profile_name'] = Variable<String>(creatorProfileName);
    }
    map['saved_at'] = Variable<DateTime>(savedAt);
    return map;
  }

  LocalWatchLaterCompanion toCompanion(bool nullToAbsent) {
    return LocalWatchLaterCompanion(
      internalId: Value(internalId),
      sourceId: Value(sourceId),
      originalId: Value(originalId),
      title: Value(title),
      url: Value(url),
      thumbnailUrl: thumbnailUrl == null && nullToAbsent
          ? const Value.absent()
          : Value(thumbnailUrl),
      creatorProfileId: creatorProfileId == null && nullToAbsent
          ? const Value.absent()
          : Value(creatorProfileId),
      creatorProfileName: creatorProfileName == null && nullToAbsent
          ? const Value.absent()
          : Value(creatorProfileName),
      savedAt: Value(savedAt),
    );
  }

  factory LocalWatchLaterEntity.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return LocalWatchLaterEntity(
      internalId: serializer.fromJson<int>(json['internalId']),
      sourceId: serializer.fromJson<String>(json['sourceId']),
      originalId: serializer.fromJson<String>(json['originalId']),
      title: serializer.fromJson<String>(json['title']),
      url: serializer.fromJson<String>(json['url']),
      thumbnailUrl: serializer.fromJson<String?>(json['thumbnailUrl']),
      creatorProfileId: serializer.fromJson<String?>(json['creatorProfileId']),
      creatorProfileName: serializer.fromJson<String?>(
        json['creatorProfileName'],
      ),
      savedAt: serializer.fromJson<DateTime>(json['savedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'internalId': serializer.toJson<int>(internalId),
      'sourceId': serializer.toJson<String>(sourceId),
      'originalId': serializer.toJson<String>(originalId),
      'title': serializer.toJson<String>(title),
      'url': serializer.toJson<String>(url),
      'thumbnailUrl': serializer.toJson<String?>(thumbnailUrl),
      'creatorProfileId': serializer.toJson<String?>(creatorProfileId),
      'creatorProfileName': serializer.toJson<String?>(creatorProfileName),
      'savedAt': serializer.toJson<DateTime>(savedAt),
    };
  }

  LocalWatchLaterEntity copyWith({
    int? internalId,
    String? sourceId,
    String? originalId,
    String? title,
    String? url,
    Value<String?> thumbnailUrl = const Value.absent(),
    Value<String?> creatorProfileId = const Value.absent(),
    Value<String?> creatorProfileName = const Value.absent(),
    DateTime? savedAt,
  }) => LocalWatchLaterEntity(
    internalId: internalId ?? this.internalId,
    sourceId: sourceId ?? this.sourceId,
    originalId: originalId ?? this.originalId,
    title: title ?? this.title,
    url: url ?? this.url,
    thumbnailUrl: thumbnailUrl.present ? thumbnailUrl.value : this.thumbnailUrl,
    creatorProfileId: creatorProfileId.present
        ? creatorProfileId.value
        : this.creatorProfileId,
    creatorProfileName: creatorProfileName.present
        ? creatorProfileName.value
        : this.creatorProfileName,
    savedAt: savedAt ?? this.savedAt,
  );
  LocalWatchLaterEntity copyWithCompanion(LocalWatchLaterCompanion data) {
    return LocalWatchLaterEntity(
      internalId: data.internalId.present
          ? data.internalId.value
          : this.internalId,
      sourceId: data.sourceId.present ? data.sourceId.value : this.sourceId,
      originalId: data.originalId.present
          ? data.originalId.value
          : this.originalId,
      title: data.title.present ? data.title.value : this.title,
      url: data.url.present ? data.url.value : this.url,
      thumbnailUrl: data.thumbnailUrl.present
          ? data.thumbnailUrl.value
          : this.thumbnailUrl,
      creatorProfileId: data.creatorProfileId.present
          ? data.creatorProfileId.value
          : this.creatorProfileId,
      creatorProfileName: data.creatorProfileName.present
          ? data.creatorProfileName.value
          : this.creatorProfileName,
      savedAt: data.savedAt.present ? data.savedAt.value : this.savedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('LocalWatchLaterEntity(')
          ..write('internalId: $internalId, ')
          ..write('sourceId: $sourceId, ')
          ..write('originalId: $originalId, ')
          ..write('title: $title, ')
          ..write('url: $url, ')
          ..write('thumbnailUrl: $thumbnailUrl, ')
          ..write('creatorProfileId: $creatorProfileId, ')
          ..write('creatorProfileName: $creatorProfileName, ')
          ..write('savedAt: $savedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    internalId,
    sourceId,
    originalId,
    title,
    url,
    thumbnailUrl,
    creatorProfileId,
    creatorProfileName,
    savedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LocalWatchLaterEntity &&
          other.internalId == this.internalId &&
          other.sourceId == this.sourceId &&
          other.originalId == this.originalId &&
          other.title == this.title &&
          other.url == this.url &&
          other.thumbnailUrl == this.thumbnailUrl &&
          other.creatorProfileId == this.creatorProfileId &&
          other.creatorProfileName == this.creatorProfileName &&
          other.savedAt == this.savedAt);
}

class LocalWatchLaterCompanion extends UpdateCompanion<LocalWatchLaterEntity> {
  final Value<int> internalId;
  final Value<String> sourceId;
  final Value<String> originalId;
  final Value<String> title;
  final Value<String> url;
  final Value<String?> thumbnailUrl;
  final Value<String?> creatorProfileId;
  final Value<String?> creatorProfileName;
  final Value<DateTime> savedAt;
  const LocalWatchLaterCompanion({
    this.internalId = const Value.absent(),
    this.sourceId = const Value.absent(),
    this.originalId = const Value.absent(),
    this.title = const Value.absent(),
    this.url = const Value.absent(),
    this.thumbnailUrl = const Value.absent(),
    this.creatorProfileId = const Value.absent(),
    this.creatorProfileName = const Value.absent(),
    this.savedAt = const Value.absent(),
  });
  LocalWatchLaterCompanion.insert({
    this.internalId = const Value.absent(),
    required String sourceId,
    required String originalId,
    required String title,
    required String url,
    this.thumbnailUrl = const Value.absent(),
    this.creatorProfileId = const Value.absent(),
    this.creatorProfileName = const Value.absent(),
    this.savedAt = const Value.absent(),
  }) : sourceId = Value(sourceId),
       originalId = Value(originalId),
       title = Value(title),
       url = Value(url);
  static Insertable<LocalWatchLaterEntity> custom({
    Expression<int>? internalId,
    Expression<String>? sourceId,
    Expression<String>? originalId,
    Expression<String>? title,
    Expression<String>? url,
    Expression<String>? thumbnailUrl,
    Expression<String>? creatorProfileId,
    Expression<String>? creatorProfileName,
    Expression<DateTime>? savedAt,
  }) {
    return RawValuesInsertable({
      if (internalId != null) 'internal_id': internalId,
      if (sourceId != null) 'source_id': sourceId,
      if (originalId != null) 'original_id': originalId,
      if (title != null) 'title': title,
      if (url != null) 'url': url,
      if (thumbnailUrl != null) 'thumbnail_url': thumbnailUrl,
      if (creatorProfileId != null) 'creator_profile_id': creatorProfileId,
      if (creatorProfileName != null)
        'creator_profile_name': creatorProfileName,
      if (savedAt != null) 'saved_at': savedAt,
    });
  }

  LocalWatchLaterCompanion copyWith({
    Value<int>? internalId,
    Value<String>? sourceId,
    Value<String>? originalId,
    Value<String>? title,
    Value<String>? url,
    Value<String?>? thumbnailUrl,
    Value<String?>? creatorProfileId,
    Value<String?>? creatorProfileName,
    Value<DateTime>? savedAt,
  }) {
    return LocalWatchLaterCompanion(
      internalId: internalId ?? this.internalId,
      sourceId: sourceId ?? this.sourceId,
      originalId: originalId ?? this.originalId,
      title: title ?? this.title,
      url: url ?? this.url,
      thumbnailUrl: thumbnailUrl ?? this.thumbnailUrl,
      creatorProfileId: creatorProfileId ?? this.creatorProfileId,
      creatorProfileName: creatorProfileName ?? this.creatorProfileName,
      savedAt: savedAt ?? this.savedAt,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (internalId.present) {
      map['internal_id'] = Variable<int>(internalId.value);
    }
    if (sourceId.present) {
      map['source_id'] = Variable<String>(sourceId.value);
    }
    if (originalId.present) {
      map['original_id'] = Variable<String>(originalId.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (url.present) {
      map['url'] = Variable<String>(url.value);
    }
    if (thumbnailUrl.present) {
      map['thumbnail_url'] = Variable<String>(thumbnailUrl.value);
    }
    if (creatorProfileId.present) {
      map['creator_profile_id'] = Variable<String>(creatorProfileId.value);
    }
    if (creatorProfileName.present) {
      map['creator_profile_name'] = Variable<String>(creatorProfileName.value);
    }
    if (savedAt.present) {
      map['saved_at'] = Variable<DateTime>(savedAt.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LocalWatchLaterCompanion(')
          ..write('internalId: $internalId, ')
          ..write('sourceId: $sourceId, ')
          ..write('originalId: $originalId, ')
          ..write('title: $title, ')
          ..write('url: $url, ')
          ..write('thumbnailUrl: $thumbnailUrl, ')
          ..write('creatorProfileId: $creatorProfileId, ')
          ..write('creatorProfileName: $creatorProfileName, ')
          ..write('savedAt: $savedAt')
          ..write(')'))
        .toString();
  }
}

class $FeedEntryTable extends FeedEntry
    with TableInfo<$FeedEntryTable, FeedEntryEntity> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $FeedEntryTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _internalIdMeta = const VerificationMeta(
    'internalId',
  );
  @override
  late final GeneratedColumn<int> internalId = GeneratedColumn<int>(
    'internal_id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _sourceIdMeta = const VerificationMeta(
    'sourceId',
  );
  @override
  late final GeneratedColumn<String> sourceId = GeneratedColumn<String>(
    'source_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _channelIdMeta = const VerificationMeta(
    'channelId',
  );
  @override
  late final GeneratedColumn<String> channelId = GeneratedColumn<String>(
    'channel_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _entryIdMeta = const VerificationMeta(
    'entryId',
  );
  @override
  late final GeneratedColumn<String> entryId = GeneratedColumn<String>(
    'entry_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _entryTypeMeta = const VerificationMeta(
    'entryType',
  );
  @override
  late final GeneratedColumn<String> entryType = GeneratedColumn<String>(
    'entry_type',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  @override
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
    'title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _summaryMeta = const VerificationMeta(
    'summary',
  );
  @override
  late final GeneratedColumn<String> summary = GeneratedColumn<String>(
    'summary',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _urlMeta = const VerificationMeta('url');
  @override
  late final GeneratedColumn<String> url = GeneratedColumn<String>(
    'url',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _thumbnailUrlMeta = const VerificationMeta(
    'thumbnailUrl',
  );
  @override
  late final GeneratedColumn<String> thumbnailUrl = GeneratedColumn<String>(
    'thumbnail_url',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _creatorProfileIdMeta = const VerificationMeta(
    'creatorProfileId',
  );
  @override
  late final GeneratedColumn<String> creatorProfileId = GeneratedColumn<String>(
    'creator_profile_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _creatorProfileNameMeta =
      const VerificationMeta('creatorProfileName');
  @override
  late final GeneratedColumn<String> creatorProfileName =
      GeneratedColumn<String>(
        'creator_profile_name',
        aliasedName,
        true,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _publishedAtMeta = const VerificationMeta(
    'publishedAt',
  );
  @override
  late final GeneratedColumn<DateTime> publishedAt = GeneratedColumn<DateTime>(
    'published_at',
    aliasedName,
    true,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _isReadMeta = const VerificationMeta('isRead');
  @override
  late final GeneratedColumn<bool> isRead = GeneratedColumn<bool>(
    'is_read',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_read" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _insertedAtMeta = const VerificationMeta(
    'insertedAt',
  );
  @override
  late final GeneratedColumn<DateTime> insertedAt = GeneratedColumn<DateTime>(
    'inserted_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
    defaultValue: currentDateAndTime,
  );
  @override
  List<GeneratedColumn> get $columns => [
    internalId,
    sourceId,
    channelId,
    entryId,
    entryType,
    title,
    summary,
    url,
    thumbnailUrl,
    creatorProfileId,
    creatorProfileName,
    publishedAt,
    isRead,
    insertedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'feed_entry';
  @override
  VerificationContext validateIntegrity(
    Insertable<FeedEntryEntity> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('internal_id')) {
      context.handle(
        _internalIdMeta,
        internalId.isAcceptableOrUnknown(data['internal_id']!, _internalIdMeta),
      );
    }
    if (data.containsKey('source_id')) {
      context.handle(
        _sourceIdMeta,
        sourceId.isAcceptableOrUnknown(data['source_id']!, _sourceIdMeta),
      );
    } else if (isInserting) {
      context.missing(_sourceIdMeta);
    }
    if (data.containsKey('channel_id')) {
      context.handle(
        _channelIdMeta,
        channelId.isAcceptableOrUnknown(data['channel_id']!, _channelIdMeta),
      );
    } else if (isInserting) {
      context.missing(_channelIdMeta);
    }
    if (data.containsKey('entry_id')) {
      context.handle(
        _entryIdMeta,
        entryId.isAcceptableOrUnknown(data['entry_id']!, _entryIdMeta),
      );
    } else if (isInserting) {
      context.missing(_entryIdMeta);
    }
    if (data.containsKey('entry_type')) {
      context.handle(
        _entryTypeMeta,
        entryType.isAcceptableOrUnknown(data['entry_type']!, _entryTypeMeta),
      );
    } else if (isInserting) {
      context.missing(_entryTypeMeta);
    }
    if (data.containsKey('title')) {
      context.handle(
        _titleMeta,
        title.isAcceptableOrUnknown(data['title']!, _titleMeta),
      );
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('summary')) {
      context.handle(
        _summaryMeta,
        summary.isAcceptableOrUnknown(data['summary']!, _summaryMeta),
      );
    }
    if (data.containsKey('url')) {
      context.handle(
        _urlMeta,
        url.isAcceptableOrUnknown(data['url']!, _urlMeta),
      );
    } else if (isInserting) {
      context.missing(_urlMeta);
    }
    if (data.containsKey('thumbnail_url')) {
      context.handle(
        _thumbnailUrlMeta,
        thumbnailUrl.isAcceptableOrUnknown(
          data['thumbnail_url']!,
          _thumbnailUrlMeta,
        ),
      );
    }
    if (data.containsKey('creator_profile_id')) {
      context.handle(
        _creatorProfileIdMeta,
        creatorProfileId.isAcceptableOrUnknown(
          data['creator_profile_id']!,
          _creatorProfileIdMeta,
        ),
      );
    }
    if (data.containsKey('creator_profile_name')) {
      context.handle(
        _creatorProfileNameMeta,
        creatorProfileName.isAcceptableOrUnknown(
          data['creator_profile_name']!,
          _creatorProfileNameMeta,
        ),
      );
    }
    if (data.containsKey('published_at')) {
      context.handle(
        _publishedAtMeta,
        publishedAt.isAcceptableOrUnknown(
          data['published_at']!,
          _publishedAtMeta,
        ),
      );
    }
    if (data.containsKey('is_read')) {
      context.handle(
        _isReadMeta,
        isRead.isAcceptableOrUnknown(data['is_read']!, _isReadMeta),
      );
    }
    if (data.containsKey('inserted_at')) {
      context.handle(
        _insertedAtMeta,
        insertedAt.isAcceptableOrUnknown(data['inserted_at']!, _insertedAtMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {internalId};
  @override
  List<Set<GeneratedColumn>> get uniqueKeys => [
    {sourceId, channelId, entryId},
  ];
  @override
  FeedEntryEntity map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return FeedEntryEntity(
      internalId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}internal_id'],
      )!,
      sourceId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}source_id'],
      )!,
      channelId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}channel_id'],
      )!,
      entryId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}entry_id'],
      )!,
      entryType: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}entry_type'],
      )!,
      title: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}title'],
      )!,
      summary: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}summary'],
      ),
      url: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}url'],
      )!,
      thumbnailUrl: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}thumbnail_url'],
      ),
      creatorProfileId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}creator_profile_id'],
      ),
      creatorProfileName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}creator_profile_name'],
      ),
      publishedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}published_at'],
      ),
      isRead: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_read'],
      )!,
      insertedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}inserted_at'],
      )!,
    );
  }

  @override
  $FeedEntryTable createAlias(String alias) {
    return $FeedEntryTable(attachedDatabase, alias);
  }
}

class FeedEntryEntity extends DataClass implements Insertable<FeedEntryEntity> {
  final int internalId;
  final String sourceId;
  final String channelId;

  /// Platform-local original id (for example a video bvid or an article `cv`
  /// id); not unique across sources or channels.
  final String entryId;

  /// Stable content type: one of [typeVideo], [typeArticle], [typePost].
  final String entryType;
  final String title;

  /// Platform-provided plain-text excerpt; null when the platform has none.
  final String? summary;
  final String url;
  final String? thumbnailUrl;
  final String? creatorProfileId;
  final String? creatorProfileName;

  /// Publication time on the platform; null when the platform omits it.
  final DateTime? publishedAt;
  final bool isRead;

  /// Local first-insert time; unchanged by later metadata refreshes.
  final DateTime insertedAt;
  const FeedEntryEntity({
    required this.internalId,
    required this.sourceId,
    required this.channelId,
    required this.entryId,
    required this.entryType,
    required this.title,
    this.summary,
    required this.url,
    this.thumbnailUrl,
    this.creatorProfileId,
    this.creatorProfileName,
    this.publishedAt,
    required this.isRead,
    required this.insertedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['internal_id'] = Variable<int>(internalId);
    map['source_id'] = Variable<String>(sourceId);
    map['channel_id'] = Variable<String>(channelId);
    map['entry_id'] = Variable<String>(entryId);
    map['entry_type'] = Variable<String>(entryType);
    map['title'] = Variable<String>(title);
    if (!nullToAbsent || summary != null) {
      map['summary'] = Variable<String>(summary);
    }
    map['url'] = Variable<String>(url);
    if (!nullToAbsent || thumbnailUrl != null) {
      map['thumbnail_url'] = Variable<String>(thumbnailUrl);
    }
    if (!nullToAbsent || creatorProfileId != null) {
      map['creator_profile_id'] = Variable<String>(creatorProfileId);
    }
    if (!nullToAbsent || creatorProfileName != null) {
      map['creator_profile_name'] = Variable<String>(creatorProfileName);
    }
    if (!nullToAbsent || publishedAt != null) {
      map['published_at'] = Variable<DateTime>(publishedAt);
    }
    map['is_read'] = Variable<bool>(isRead);
    map['inserted_at'] = Variable<DateTime>(insertedAt);
    return map;
  }

  FeedEntryCompanion toCompanion(bool nullToAbsent) {
    return FeedEntryCompanion(
      internalId: Value(internalId),
      sourceId: Value(sourceId),
      channelId: Value(channelId),
      entryId: Value(entryId),
      entryType: Value(entryType),
      title: Value(title),
      summary: summary == null && nullToAbsent
          ? const Value.absent()
          : Value(summary),
      url: Value(url),
      thumbnailUrl: thumbnailUrl == null && nullToAbsent
          ? const Value.absent()
          : Value(thumbnailUrl),
      creatorProfileId: creatorProfileId == null && nullToAbsent
          ? const Value.absent()
          : Value(creatorProfileId),
      creatorProfileName: creatorProfileName == null && nullToAbsent
          ? const Value.absent()
          : Value(creatorProfileName),
      publishedAt: publishedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(publishedAt),
      isRead: Value(isRead),
      insertedAt: Value(insertedAt),
    );
  }

  factory FeedEntryEntity.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return FeedEntryEntity(
      internalId: serializer.fromJson<int>(json['internalId']),
      sourceId: serializer.fromJson<String>(json['sourceId']),
      channelId: serializer.fromJson<String>(json['channelId']),
      entryId: serializer.fromJson<String>(json['entryId']),
      entryType: serializer.fromJson<String>(json['entryType']),
      title: serializer.fromJson<String>(json['title']),
      summary: serializer.fromJson<String?>(json['summary']),
      url: serializer.fromJson<String>(json['url']),
      thumbnailUrl: serializer.fromJson<String?>(json['thumbnailUrl']),
      creatorProfileId: serializer.fromJson<String?>(json['creatorProfileId']),
      creatorProfileName: serializer.fromJson<String?>(
        json['creatorProfileName'],
      ),
      publishedAt: serializer.fromJson<DateTime?>(json['publishedAt']),
      isRead: serializer.fromJson<bool>(json['isRead']),
      insertedAt: serializer.fromJson<DateTime>(json['insertedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'internalId': serializer.toJson<int>(internalId),
      'sourceId': serializer.toJson<String>(sourceId),
      'channelId': serializer.toJson<String>(channelId),
      'entryId': serializer.toJson<String>(entryId),
      'entryType': serializer.toJson<String>(entryType),
      'title': serializer.toJson<String>(title),
      'summary': serializer.toJson<String?>(summary),
      'url': serializer.toJson<String>(url),
      'thumbnailUrl': serializer.toJson<String?>(thumbnailUrl),
      'creatorProfileId': serializer.toJson<String?>(creatorProfileId),
      'creatorProfileName': serializer.toJson<String?>(creatorProfileName),
      'publishedAt': serializer.toJson<DateTime?>(publishedAt),
      'isRead': serializer.toJson<bool>(isRead),
      'insertedAt': serializer.toJson<DateTime>(insertedAt),
    };
  }

  FeedEntryEntity copyWith({
    int? internalId,
    String? sourceId,
    String? channelId,
    String? entryId,
    String? entryType,
    String? title,
    Value<String?> summary = const Value.absent(),
    String? url,
    Value<String?> thumbnailUrl = const Value.absent(),
    Value<String?> creatorProfileId = const Value.absent(),
    Value<String?> creatorProfileName = const Value.absent(),
    Value<DateTime?> publishedAt = const Value.absent(),
    bool? isRead,
    DateTime? insertedAt,
  }) => FeedEntryEntity(
    internalId: internalId ?? this.internalId,
    sourceId: sourceId ?? this.sourceId,
    channelId: channelId ?? this.channelId,
    entryId: entryId ?? this.entryId,
    entryType: entryType ?? this.entryType,
    title: title ?? this.title,
    summary: summary.present ? summary.value : this.summary,
    url: url ?? this.url,
    thumbnailUrl: thumbnailUrl.present ? thumbnailUrl.value : this.thumbnailUrl,
    creatorProfileId: creatorProfileId.present
        ? creatorProfileId.value
        : this.creatorProfileId,
    creatorProfileName: creatorProfileName.present
        ? creatorProfileName.value
        : this.creatorProfileName,
    publishedAt: publishedAt.present ? publishedAt.value : this.publishedAt,
    isRead: isRead ?? this.isRead,
    insertedAt: insertedAt ?? this.insertedAt,
  );
  FeedEntryEntity copyWithCompanion(FeedEntryCompanion data) {
    return FeedEntryEntity(
      internalId: data.internalId.present
          ? data.internalId.value
          : this.internalId,
      sourceId: data.sourceId.present ? data.sourceId.value : this.sourceId,
      channelId: data.channelId.present ? data.channelId.value : this.channelId,
      entryId: data.entryId.present ? data.entryId.value : this.entryId,
      entryType: data.entryType.present ? data.entryType.value : this.entryType,
      title: data.title.present ? data.title.value : this.title,
      summary: data.summary.present ? data.summary.value : this.summary,
      url: data.url.present ? data.url.value : this.url,
      thumbnailUrl: data.thumbnailUrl.present
          ? data.thumbnailUrl.value
          : this.thumbnailUrl,
      creatorProfileId: data.creatorProfileId.present
          ? data.creatorProfileId.value
          : this.creatorProfileId,
      creatorProfileName: data.creatorProfileName.present
          ? data.creatorProfileName.value
          : this.creatorProfileName,
      publishedAt: data.publishedAt.present
          ? data.publishedAt.value
          : this.publishedAt,
      isRead: data.isRead.present ? data.isRead.value : this.isRead,
      insertedAt: data.insertedAt.present
          ? data.insertedAt.value
          : this.insertedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('FeedEntryEntity(')
          ..write('internalId: $internalId, ')
          ..write('sourceId: $sourceId, ')
          ..write('channelId: $channelId, ')
          ..write('entryId: $entryId, ')
          ..write('entryType: $entryType, ')
          ..write('title: $title, ')
          ..write('summary: $summary, ')
          ..write('url: $url, ')
          ..write('thumbnailUrl: $thumbnailUrl, ')
          ..write('creatorProfileId: $creatorProfileId, ')
          ..write('creatorProfileName: $creatorProfileName, ')
          ..write('publishedAt: $publishedAt, ')
          ..write('isRead: $isRead, ')
          ..write('insertedAt: $insertedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    internalId,
    sourceId,
    channelId,
    entryId,
    entryType,
    title,
    summary,
    url,
    thumbnailUrl,
    creatorProfileId,
    creatorProfileName,
    publishedAt,
    isRead,
    insertedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is FeedEntryEntity &&
          other.internalId == this.internalId &&
          other.sourceId == this.sourceId &&
          other.channelId == this.channelId &&
          other.entryId == this.entryId &&
          other.entryType == this.entryType &&
          other.title == this.title &&
          other.summary == this.summary &&
          other.url == this.url &&
          other.thumbnailUrl == this.thumbnailUrl &&
          other.creatorProfileId == this.creatorProfileId &&
          other.creatorProfileName == this.creatorProfileName &&
          other.publishedAt == this.publishedAt &&
          other.isRead == this.isRead &&
          other.insertedAt == this.insertedAt);
}

class FeedEntryCompanion extends UpdateCompanion<FeedEntryEntity> {
  final Value<int> internalId;
  final Value<String> sourceId;
  final Value<String> channelId;
  final Value<String> entryId;
  final Value<String> entryType;
  final Value<String> title;
  final Value<String?> summary;
  final Value<String> url;
  final Value<String?> thumbnailUrl;
  final Value<String?> creatorProfileId;
  final Value<String?> creatorProfileName;
  final Value<DateTime?> publishedAt;
  final Value<bool> isRead;
  final Value<DateTime> insertedAt;
  const FeedEntryCompanion({
    this.internalId = const Value.absent(),
    this.sourceId = const Value.absent(),
    this.channelId = const Value.absent(),
    this.entryId = const Value.absent(),
    this.entryType = const Value.absent(),
    this.title = const Value.absent(),
    this.summary = const Value.absent(),
    this.url = const Value.absent(),
    this.thumbnailUrl = const Value.absent(),
    this.creatorProfileId = const Value.absent(),
    this.creatorProfileName = const Value.absent(),
    this.publishedAt = const Value.absent(),
    this.isRead = const Value.absent(),
    this.insertedAt = const Value.absent(),
  });
  FeedEntryCompanion.insert({
    this.internalId = const Value.absent(),
    required String sourceId,
    required String channelId,
    required String entryId,
    required String entryType,
    required String title,
    this.summary = const Value.absent(),
    required String url,
    this.thumbnailUrl = const Value.absent(),
    this.creatorProfileId = const Value.absent(),
    this.creatorProfileName = const Value.absent(),
    this.publishedAt = const Value.absent(),
    this.isRead = const Value.absent(),
    this.insertedAt = const Value.absent(),
  }) : sourceId = Value(sourceId),
       channelId = Value(channelId),
       entryId = Value(entryId),
       entryType = Value(entryType),
       title = Value(title),
       url = Value(url);
  static Insertable<FeedEntryEntity> custom({
    Expression<int>? internalId,
    Expression<String>? sourceId,
    Expression<String>? channelId,
    Expression<String>? entryId,
    Expression<String>? entryType,
    Expression<String>? title,
    Expression<String>? summary,
    Expression<String>? url,
    Expression<String>? thumbnailUrl,
    Expression<String>? creatorProfileId,
    Expression<String>? creatorProfileName,
    Expression<DateTime>? publishedAt,
    Expression<bool>? isRead,
    Expression<DateTime>? insertedAt,
  }) {
    return RawValuesInsertable({
      if (internalId != null) 'internal_id': internalId,
      if (sourceId != null) 'source_id': sourceId,
      if (channelId != null) 'channel_id': channelId,
      if (entryId != null) 'entry_id': entryId,
      if (entryType != null) 'entry_type': entryType,
      if (title != null) 'title': title,
      if (summary != null) 'summary': summary,
      if (url != null) 'url': url,
      if (thumbnailUrl != null) 'thumbnail_url': thumbnailUrl,
      if (creatorProfileId != null) 'creator_profile_id': creatorProfileId,
      if (creatorProfileName != null)
        'creator_profile_name': creatorProfileName,
      if (publishedAt != null) 'published_at': publishedAt,
      if (isRead != null) 'is_read': isRead,
      if (insertedAt != null) 'inserted_at': insertedAt,
    });
  }

  FeedEntryCompanion copyWith({
    Value<int>? internalId,
    Value<String>? sourceId,
    Value<String>? channelId,
    Value<String>? entryId,
    Value<String>? entryType,
    Value<String>? title,
    Value<String?>? summary,
    Value<String>? url,
    Value<String?>? thumbnailUrl,
    Value<String?>? creatorProfileId,
    Value<String?>? creatorProfileName,
    Value<DateTime?>? publishedAt,
    Value<bool>? isRead,
    Value<DateTime>? insertedAt,
  }) {
    return FeedEntryCompanion(
      internalId: internalId ?? this.internalId,
      sourceId: sourceId ?? this.sourceId,
      channelId: channelId ?? this.channelId,
      entryId: entryId ?? this.entryId,
      entryType: entryType ?? this.entryType,
      title: title ?? this.title,
      summary: summary ?? this.summary,
      url: url ?? this.url,
      thumbnailUrl: thumbnailUrl ?? this.thumbnailUrl,
      creatorProfileId: creatorProfileId ?? this.creatorProfileId,
      creatorProfileName: creatorProfileName ?? this.creatorProfileName,
      publishedAt: publishedAt ?? this.publishedAt,
      isRead: isRead ?? this.isRead,
      insertedAt: insertedAt ?? this.insertedAt,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (internalId.present) {
      map['internal_id'] = Variable<int>(internalId.value);
    }
    if (sourceId.present) {
      map['source_id'] = Variable<String>(sourceId.value);
    }
    if (channelId.present) {
      map['channel_id'] = Variable<String>(channelId.value);
    }
    if (entryId.present) {
      map['entry_id'] = Variable<String>(entryId.value);
    }
    if (entryType.present) {
      map['entry_type'] = Variable<String>(entryType.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (summary.present) {
      map['summary'] = Variable<String>(summary.value);
    }
    if (url.present) {
      map['url'] = Variable<String>(url.value);
    }
    if (thumbnailUrl.present) {
      map['thumbnail_url'] = Variable<String>(thumbnailUrl.value);
    }
    if (creatorProfileId.present) {
      map['creator_profile_id'] = Variable<String>(creatorProfileId.value);
    }
    if (creatorProfileName.present) {
      map['creator_profile_name'] = Variable<String>(creatorProfileName.value);
    }
    if (publishedAt.present) {
      map['published_at'] = Variable<DateTime>(publishedAt.value);
    }
    if (isRead.present) {
      map['is_read'] = Variable<bool>(isRead.value);
    }
    if (insertedAt.present) {
      map['inserted_at'] = Variable<DateTime>(insertedAt.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('FeedEntryCompanion(')
          ..write('internalId: $internalId, ')
          ..write('sourceId: $sourceId, ')
          ..write('channelId: $channelId, ')
          ..write('entryId: $entryId, ')
          ..write('entryType: $entryType, ')
          ..write('title: $title, ')
          ..write('summary: $summary, ')
          ..write('url: $url, ')
          ..write('thumbnailUrl: $thumbnailUrl, ')
          ..write('creatorProfileId: $creatorProfileId, ')
          ..write('creatorProfileName: $creatorProfileName, ')
          ..write('publishedAt: $publishedAt, ')
          ..write('isRead: $isRead, ')
          ..write('insertedAt: $insertedAt')
          ..write(')'))
        .toString();
  }
}

abstract class _$AppDatabase extends GeneratedDatabase {
  _$AppDatabase(QueryExecutor e) : super(e);
  $AppDatabaseManager get managers => $AppDatabaseManager(this);
  late final $RecentSearchQueryTable recentSearchQuery =
      $RecentSearchQueryTable(this);
  late final $MediaTable media = $MediaTable(this);
  late final $MediaHistoryTable mediaHistory = $MediaHistoryTable(this);
  late final $VideoTable video = $VideoTable(this);
  late final $CreatorProfileTable creatorProfile = $CreatorProfileTable(this);
  late final $ArticleTable article = $ArticleTable(this);
  late final $PostTable post = $PostTable(this);
  late final $LocalBookmarkTable localBookmark = $LocalBookmarkTable(this);
  late final $LocalPlaylistTable localPlaylist = $LocalPlaylistTable(this);
  late final $LocalPlaylistItemTable localPlaylistItem =
      $LocalPlaylistItemTable(this);
  late final $LocalSubscriptionTable localSubscription =
      $LocalSubscriptionTable(this);
  late final $LocalWatchLaterTable localWatchLater = $LocalWatchLaterTable(
    this,
  );
  late final $FeedEntryTable feedEntry = $FeedEntryTable(this);
  late final Index localPlaylistItemOrder = Index(
    'local_playlist_item_order',
    'CREATE INDEX local_playlist_item_order ON local_playlist_item (playlist_id, position, internal_id)',
  );
  late final Index feedEntryChannelTime = Index(
    'feed_entry_channel_time',
    'CREATE INDEX feed_entry_channel_time ON feed_entry (source_id, channel_id, published_at)',
  );
  late final RecentSearchQueryDao recentSearchQueryDao = RecentSearchQueryDao(
    this as AppDatabase,
  );
  late final MediaHistoryDao mediaHistoryDao = MediaHistoryDao(
    this as AppDatabase,
  );
  late final VideoDao videoDao = VideoDao(this as AppDatabase);
  late final CreatorProfileDao creatorProfileDao = CreatorProfileDao(
    this as AppDatabase,
  );
  late final ArticleDao articleDao = ArticleDao(this as AppDatabase);
  late final PostDao postDao = PostDao(this as AppDatabase);
  late final BookmarksDao bookmarksDao = BookmarksDao(this as AppDatabase);
  late final WatchLaterDao watchLaterDao = WatchLaterDao(this as AppDatabase);
  late final SubscriptionsDao subscriptionsDao = SubscriptionsDao(
    this as AppDatabase,
  );
  late final PlaylistsDao playlistsDao = PlaylistsDao(this as AppDatabase);
  late final FeedDao feedDao = FeedDao(this as AppDatabase);
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    recentSearchQuery,
    media,
    mediaHistory,
    video,
    creatorProfile,
    article,
    post,
    localBookmark,
    localPlaylist,
    localPlaylistItem,
    localSubscription,
    localWatchLater,
    feedEntry,
    localPlaylistItemOrder,
    feedEntryChannelTime,
  ];
  @override
  StreamQueryUpdateRules get streamUpdateRules => const StreamQueryUpdateRules([
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'media',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('media_history', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'media',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('video', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'media',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('article', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'media',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('post', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'local_playlist',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('local_playlist_item', kind: UpdateKind.delete)],
    ),
  ]);
  @override
  DriftDatabaseOptions get options =>
      const DriftDatabaseOptions(storeDateTimeAsText: true);
}

typedef $$RecentSearchQueryTableCreateCompanionBuilder =
    RecentSearchQueryCompanion Function({
      required String query,
      Value<DateTime> queriedDate,
      Value<int> rowid,
    });
typedef $$RecentSearchQueryTableUpdateCompanionBuilder =
    RecentSearchQueryCompanion Function({
      Value<String> query,
      Value<DateTime> queriedDate,
      Value<int> rowid,
    });

class $$RecentSearchQueryTableFilterComposer
    extends Composer<_$AppDatabase, $RecentSearchQueryTable> {
  $$RecentSearchQueryTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get query => $composableBuilder(
    column: $table.query,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get queriedDate => $composableBuilder(
    column: $table.queriedDate,
    builder: (column) => ColumnFilters(column),
  );
}

class $$RecentSearchQueryTableOrderingComposer
    extends Composer<_$AppDatabase, $RecentSearchQueryTable> {
  $$RecentSearchQueryTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get query => $composableBuilder(
    column: $table.query,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get queriedDate => $composableBuilder(
    column: $table.queriedDate,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$RecentSearchQueryTableAnnotationComposer
    extends Composer<_$AppDatabase, $RecentSearchQueryTable> {
  $$RecentSearchQueryTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get query =>
      $composableBuilder(column: $table.query, builder: (column) => column);

  GeneratedColumn<DateTime> get queriedDate => $composableBuilder(
    column: $table.queriedDate,
    builder: (column) => column,
  );
}

class $$RecentSearchQueryTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $RecentSearchQueryTable,
          RecentSearchQueryEntity,
          $$RecentSearchQueryTableFilterComposer,
          $$RecentSearchQueryTableOrderingComposer,
          $$RecentSearchQueryTableAnnotationComposer,
          $$RecentSearchQueryTableCreateCompanionBuilder,
          $$RecentSearchQueryTableUpdateCompanionBuilder,
          (
            RecentSearchQueryEntity,
            BaseReferences<
              _$AppDatabase,
              $RecentSearchQueryTable,
              RecentSearchQueryEntity
            >,
          ),
          RecentSearchQueryEntity,
          PrefetchHooks Function()
        > {
  $$RecentSearchQueryTableTableManager(
    _$AppDatabase db,
    $RecentSearchQueryTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$RecentSearchQueryTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$RecentSearchQueryTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$RecentSearchQueryTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> query = const Value.absent(),
                Value<DateTime> queriedDate = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => RecentSearchQueryCompanion(
                query: query,
                queriedDate: queriedDate,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String query,
                Value<DateTime> queriedDate = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => RecentSearchQueryCompanion.insert(
                query: query,
                queriedDate: queriedDate,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$RecentSearchQueryTable, RecentSearchQueryEntity>(
                    table,
                  ),
                  BaseReferences<
                    _$AppDatabase,
                    $RecentSearchQueryTable,
                    RecentSearchQueryEntity
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$RecentSearchQueryTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $RecentSearchQueryTable,
      RecentSearchQueryEntity,
      $$RecentSearchQueryTableFilterComposer,
      $$RecentSearchQueryTableOrderingComposer,
      $$RecentSearchQueryTableAnnotationComposer,
      $$RecentSearchQueryTableCreateCompanionBuilder,
      $$RecentSearchQueryTableUpdateCompanionBuilder,
      (
        RecentSearchQueryEntity,
        BaseReferences<
          _$AppDatabase,
          $RecentSearchQueryTable,
          RecentSearchQueryEntity
        >,
      ),
      RecentSearchQueryEntity,
      PrefetchHooks Function()
    >;
typedef $$MediaTableCreateCompanionBuilder = MediaCompanion Function({
  Value<int> internalId,
  required String sourceId,
  required String originalId,
  required String title,
  required String url,
  Value<String?> thumbnailUrl,
  Value<String?> creatorProfileName,
  Value<String?> creatorProfileId,
  Value<DateTime?> uploadDate,
  required String type,
});
typedef $$MediaTableUpdateCompanionBuilder = MediaCompanion Function({
  Value<int> internalId,
  Value<String> sourceId,
  Value<String> originalId,
  Value<String> title,
  Value<String> url,
  Value<String?> thumbnailUrl,
  Value<String?> creatorProfileName,
  Value<String?> creatorProfileId,
  Value<DateTime?> uploadDate,
  Value<String> type,
});

final class $$MediaTableReferences
    extends BaseReferences<_$AppDatabase, $MediaTable, MediaEntity> {
  $$MediaTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static MultiTypedResultKey<$MediaHistoryTable, List<MediaHistoryEntity>>
  _mediaHistoryRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.mediaHistory,
    aliasName: 'media__internal_id__media_history__media_id',
  );

  $$MediaHistoryTableProcessedTableManager get mediaHistoryRefs {
    final manager = $$MediaHistoryTableTableManager($_db, $_db.mediaHistory)
        .filter(
          (f) =>
              f.mediaId.internalId.sqlEquals($_itemColumn<int>('internal_id')!),
        );

    final cache = $_typedResult.readTableOrNull(_mediaHistoryRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$VideoTable, List<VideoEntity>> _videoRefsTable(
    _$AppDatabase db,
  ) => MultiTypedResultKey.fromTable(
    db.video,
    aliasName: 'media__internal_id__video__media_id',
  );

  $$VideoTableProcessedTableManager get videoRefs {
    final manager = $$VideoTableTableManager($_db, $_db.video).filter(
      (f) => f.mediaId.internalId.sqlEquals($_itemColumn<int>('internal_id')!),
    );

    final cache = $_typedResult.readTableOrNull(_videoRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$ArticleTable, List<ArticleEntity>>
  _articleRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.article,
    aliasName: 'media__internal_id__article__media_id',
  );

  $$ArticleTableProcessedTableManager get articleRefs {
    final manager = $$ArticleTableTableManager($_db, $_db.article).filter(
      (f) => f.mediaId.internalId.sqlEquals($_itemColumn<int>('internal_id')!),
    );

    final cache = $_typedResult.readTableOrNull(_articleRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$PostTable, List<PostEntity>> _postRefsTable(
    _$AppDatabase db,
  ) => MultiTypedResultKey.fromTable(
    db.post,
    aliasName: 'media__internal_id__post__media_id',
  );

  $$PostTableProcessedTableManager get postRefs {
    final manager = $$PostTableTableManager($_db, $_db.post).filter(
      (f) => f.mediaId.internalId.sqlEquals($_itemColumn<int>('internal_id')!),
    );

    final cache = $_typedResult.readTableOrNull(_postRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$MediaTableFilterComposer extends Composer<_$AppDatabase, $MediaTable> {
  $$MediaTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get internalId => $composableBuilder(
    column: $table.internalId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get sourceId => $composableBuilder(
    column: $table.sourceId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get originalId => $composableBuilder(
    column: $table.originalId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get url => $composableBuilder(
    column: $table.url,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get thumbnailUrl => $composableBuilder(
    column: $table.thumbnailUrl,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get creatorProfileName => $composableBuilder(
    column: $table.creatorProfileName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get creatorProfileId => $composableBuilder(
    column: $table.creatorProfileId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get uploadDate => $composableBuilder(
    column: $table.uploadDate,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get type => $composableBuilder(
    column: $table.type,
    builder: (column) => ColumnFilters(column),
  );

  Expression<bool> mediaHistoryRefs(
    Expression<bool> Function($$MediaHistoryTableFilterComposer f) f,
  ) {
    final $$MediaHistoryTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.internalId,
      referencedTable: $db.mediaHistory,
      getReferencedColumn: (t) => t.mediaId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MediaHistoryTableFilterComposer(
            $db: $db,
            $table: $db.mediaHistory,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> videoRefs(
    Expression<bool> Function($$VideoTableFilterComposer f) f,
  ) {
    final $$VideoTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.internalId,
      referencedTable: $db.video,
      getReferencedColumn: (t) => t.mediaId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$VideoTableFilterComposer(
            $db: $db,
            $table: $db.video,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> articleRefs(
    Expression<bool> Function($$ArticleTableFilterComposer f) f,
  ) {
    final $$ArticleTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.internalId,
      referencedTable: $db.article,
      getReferencedColumn: (t) => t.mediaId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ArticleTableFilterComposer(
            $db: $db,
            $table: $db.article,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> postRefs(
    Expression<bool> Function($$PostTableFilterComposer f) f,
  ) {
    final $$PostTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.internalId,
      referencedTable: $db.post,
      getReferencedColumn: (t) => t.mediaId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PostTableFilterComposer(
            $db: $db,
            $table: $db.post,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$MediaTableOrderingComposer
    extends Composer<_$AppDatabase, $MediaTable> {
  $$MediaTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get internalId => $composableBuilder(
    column: $table.internalId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get sourceId => $composableBuilder(
    column: $table.sourceId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get originalId => $composableBuilder(
    column: $table.originalId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get url => $composableBuilder(
    column: $table.url,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get thumbnailUrl => $composableBuilder(
    column: $table.thumbnailUrl,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get creatorProfileName => $composableBuilder(
    column: $table.creatorProfileName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get creatorProfileId => $composableBuilder(
    column: $table.creatorProfileId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get uploadDate => $composableBuilder(
    column: $table.uploadDate,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get type => $composableBuilder(
    column: $table.type,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$MediaTableAnnotationComposer
    extends Composer<_$AppDatabase, $MediaTable> {
  $$MediaTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get internalId => $composableBuilder(
    column: $table.internalId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get sourceId =>
      $composableBuilder(column: $table.sourceId, builder: (column) => column);

  GeneratedColumn<String> get originalId => $composableBuilder(
    column: $table.originalId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get url =>
      $composableBuilder(column: $table.url, builder: (column) => column);

  GeneratedColumn<String> get thumbnailUrl => $composableBuilder(
    column: $table.thumbnailUrl,
    builder: (column) => column,
  );

  GeneratedColumn<String> get creatorProfileName => $composableBuilder(
    column: $table.creatorProfileName,
    builder: (column) => column,
  );

  GeneratedColumn<String> get creatorProfileId => $composableBuilder(
    column: $table.creatorProfileId,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get uploadDate => $composableBuilder(
    column: $table.uploadDate,
    builder: (column) => column,
  );

  GeneratedColumn<String> get type =>
      $composableBuilder(column: $table.type, builder: (column) => column);

  Expression<T> mediaHistoryRefs<T extends Object>(
    Expression<T> Function($$MediaHistoryTableAnnotationComposer a) f,
  ) {
    final $$MediaHistoryTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.internalId,
      referencedTable: $db.mediaHistory,
      getReferencedColumn: (t) => t.mediaId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MediaHistoryTableAnnotationComposer(
            $db: $db,
            $table: $db.mediaHistory,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> videoRefs<T extends Object>(
    Expression<T> Function($$VideoTableAnnotationComposer a) f,
  ) {
    final $$VideoTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.internalId,
      referencedTable: $db.video,
      getReferencedColumn: (t) => t.mediaId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$VideoTableAnnotationComposer(
            $db: $db,
            $table: $db.video,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> articleRefs<T extends Object>(
    Expression<T> Function($$ArticleTableAnnotationComposer a) f,
  ) {
    final $$ArticleTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.internalId,
      referencedTable: $db.article,
      getReferencedColumn: (t) => t.mediaId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ArticleTableAnnotationComposer(
            $db: $db,
            $table: $db.article,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> postRefs<T extends Object>(
    Expression<T> Function($$PostTableAnnotationComposer a) f,
  ) {
    final $$PostTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.internalId,
      referencedTable: $db.post,
      getReferencedColumn: (t) => t.mediaId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PostTableAnnotationComposer(
            $db: $db,
            $table: $db.post,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$MediaTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $MediaTable,
          MediaEntity,
          $$MediaTableFilterComposer,
          $$MediaTableOrderingComposer,
          $$MediaTableAnnotationComposer,
          $$MediaTableCreateCompanionBuilder,
          $$MediaTableUpdateCompanionBuilder,
          (MediaEntity, $$MediaTableReferences),
          MediaEntity,
          PrefetchHooks Function({
            bool mediaHistoryRefs,
            bool videoRefs,
            bool articleRefs,
            bool postRefs,
          })
        > {
  $$MediaTableTableManager(_$AppDatabase db, $MediaTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$MediaTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$MediaTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$MediaTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> internalId = const Value.absent(),
                Value<String> sourceId = const Value.absent(),
                Value<String> originalId = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<String> url = const Value.absent(),
                Value<String?> thumbnailUrl = const Value.absent(),
                Value<String?> creatorProfileName = const Value.absent(),
                Value<String?> creatorProfileId = const Value.absent(),
                Value<DateTime?> uploadDate = const Value.absent(),
                Value<String> type = const Value.absent(),
              }) => MediaCompanion(
                internalId: internalId,
                sourceId: sourceId,
                originalId: originalId,
                title: title,
                url: url,
                thumbnailUrl: thumbnailUrl,
                creatorProfileName: creatorProfileName,
                creatorProfileId: creatorProfileId,
                uploadDate: uploadDate,
                type: type,
              ),
          createCompanionCallback:
              ({
                Value<int> internalId = const Value.absent(),
                required String sourceId,
                required String originalId,
                required String title,
                required String url,
                Value<String?> thumbnailUrl = const Value.absent(),
                Value<String?> creatorProfileName = const Value.absent(),
                Value<String?> creatorProfileId = const Value.absent(),
                Value<DateTime?> uploadDate = const Value.absent(),
                required String type,
              }) => MediaCompanion.insert(
                internalId: internalId,
                sourceId: sourceId,
                originalId: originalId,
                title: title,
                url: url,
                thumbnailUrl: thumbnailUrl,
                creatorProfileName: creatorProfileName,
                creatorProfileId: creatorProfileId,
                uploadDate: uploadDate,
                type: type,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$MediaTable, MediaEntity>(table),
                  $$MediaTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({
                mediaHistoryRefs = false,
                videoRefs = false,
                articleRefs = false,
                postRefs = false,
              }) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (mediaHistoryRefs) db.mediaHistory,
                    if (videoRefs) db.video,
                    if (articleRefs) db.article,
                    if (postRefs) db.post,
                  ],
                  addJoins: null,
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (mediaHistoryRefs)
                        await $_getPrefetchedDataByColumns<
                          MediaEntity,
                          $MediaTable,
                          MediaHistoryEntity,
                          $MediaHistoryTable
                        >(
                          currentTable: table,
                          referencedTable: $$MediaTableReferences
                              ._mediaHistoryRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$MediaTableReferences(
                                db,
                                table,
                                p0,
                              ).mediaHistoryRefs,
                          currentColumn: 'internal_id',
                          referencedColumn: 'media_id',
                          typedResults: items,
                        ),
                      if (videoRefs)
                        await $_getPrefetchedDataByColumns<
                          MediaEntity,
                          $MediaTable,
                          VideoEntity,
                          $VideoTable
                        >(
                          currentTable: table,
                          referencedTable: $$MediaTableReferences
                              ._videoRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$MediaTableReferences(db, table, p0).videoRefs,
                          currentColumn: 'internal_id',
                          referencedColumn: 'media_id',
                          typedResults: items,
                        ),
                      if (articleRefs)
                        await $_getPrefetchedDataByColumns<
                          MediaEntity,
                          $MediaTable,
                          ArticleEntity,
                          $ArticleTable
                        >(
                          currentTable: table,
                          referencedTable: $$MediaTableReferences
                              ._articleRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$MediaTableReferences(db, table, p0).articleRefs,
                          currentColumn: 'internal_id',
                          referencedColumn: 'media_id',
                          typedResults: items,
                        ),
                      if (postRefs)
                        await $_getPrefetchedDataByColumns<
                          MediaEntity,
                          $MediaTable,
                          PostEntity,
                          $PostTable
                        >(
                          currentTable: table,
                          referencedTable: $$MediaTableReferences
                              ._postRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$MediaTableReferences(db, table, p0).postRefs,
                          currentColumn: 'internal_id',
                          referencedColumn: 'media_id',
                          typedResults: items,
                        ),
                    ];
                  },
                );
              },
        ),
      );
}

typedef $$MediaTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $MediaTable,
      MediaEntity,
      $$MediaTableFilterComposer,
      $$MediaTableOrderingComposer,
      $$MediaTableAnnotationComposer,
      $$MediaTableCreateCompanionBuilder,
      $$MediaTableUpdateCompanionBuilder,
      (MediaEntity, $$MediaTableReferences),
      MediaEntity,
      PrefetchHooks Function({
        bool mediaHistoryRefs,
        bool videoRefs,
        bool articleRefs,
        bool postRefs,
      })
    >;
typedef $$MediaHistoryTableCreateCompanionBuilder =
    MediaHistoryCompanion Function({
      Value<int> internalId,
      required int mediaId,
      Value<DateTime> accessedAt,
      Value<BigInt?> progressSeconds,
      Value<bool> completed,
    });
typedef $$MediaHistoryTableUpdateCompanionBuilder =
    MediaHistoryCompanion Function({
      Value<int> internalId,
      Value<int> mediaId,
      Value<DateTime> accessedAt,
      Value<BigInt?> progressSeconds,
      Value<bool> completed,
    });

final class $$MediaHistoryTableReferences
    extends
        BaseReferences<_$AppDatabase, $MediaHistoryTable, MediaHistoryEntity> {
  $$MediaHistoryTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $MediaTable _mediaIdTable(_$AppDatabase db) =>
      db.media.createAlias('media_history__media_id__media__internal_id');

  $$MediaTableProcessedTableManager get mediaId {
    final $_column = $_itemColumn<int>('media_id')!;

    final manager = $$MediaTableTableManager(
      $_db,
      $_db.media,
    ).filter((f) => f.internalId.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_mediaIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$MediaHistoryTableFilterComposer
    extends Composer<_$AppDatabase, $MediaHistoryTable> {
  $$MediaHistoryTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get internalId => $composableBuilder(
    column: $table.internalId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get accessedAt => $composableBuilder(
    column: $table.accessedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<BigInt> get progressSeconds => $composableBuilder(
    column: $table.progressSeconds,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get completed => $composableBuilder(
    column: $table.completed,
    builder: (column) => ColumnFilters(column),
  );

  $$MediaTableFilterComposer get mediaId {
    final $$MediaTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.mediaId,
      referencedTable: $db.media,
      getReferencedColumn: (t) => t.internalId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MediaTableFilterComposer(
            $db: $db,
            $table: $db.media,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$MediaHistoryTableOrderingComposer
    extends Composer<_$AppDatabase, $MediaHistoryTable> {
  $$MediaHistoryTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get internalId => $composableBuilder(
    column: $table.internalId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get accessedAt => $composableBuilder(
    column: $table.accessedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<BigInt> get progressSeconds => $composableBuilder(
    column: $table.progressSeconds,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get completed => $composableBuilder(
    column: $table.completed,
    builder: (column) => ColumnOrderings(column),
  );

  $$MediaTableOrderingComposer get mediaId {
    final $$MediaTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.mediaId,
      referencedTable: $db.media,
      getReferencedColumn: (t) => t.internalId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MediaTableOrderingComposer(
            $db: $db,
            $table: $db.media,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$MediaHistoryTableAnnotationComposer
    extends Composer<_$AppDatabase, $MediaHistoryTable> {
  $$MediaHistoryTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get internalId => $composableBuilder(
    column: $table.internalId,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get accessedAt => $composableBuilder(
    column: $table.accessedAt,
    builder: (column) => column,
  );

  GeneratedColumn<BigInt> get progressSeconds => $composableBuilder(
    column: $table.progressSeconds,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get completed =>
      $composableBuilder(column: $table.completed, builder: (column) => column);

  $$MediaTableAnnotationComposer get mediaId {
    final $$MediaTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.mediaId,
      referencedTable: $db.media,
      getReferencedColumn: (t) => t.internalId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MediaTableAnnotationComposer(
            $db: $db,
            $table: $db.media,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$MediaHistoryTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $MediaHistoryTable,
          MediaHistoryEntity,
          $$MediaHistoryTableFilterComposer,
          $$MediaHistoryTableOrderingComposer,
          $$MediaHistoryTableAnnotationComposer,
          $$MediaHistoryTableCreateCompanionBuilder,
          $$MediaHistoryTableUpdateCompanionBuilder,
          (MediaHistoryEntity, $$MediaHistoryTableReferences),
          MediaHistoryEntity,
          PrefetchHooks Function({bool mediaId})
        > {
  $$MediaHistoryTableTableManager(_$AppDatabase db, $MediaHistoryTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$MediaHistoryTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$MediaHistoryTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$MediaHistoryTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> internalId = const Value.absent(),
                Value<int> mediaId = const Value.absent(),
                Value<DateTime> accessedAt = const Value.absent(),
                Value<BigInt?> progressSeconds = const Value.absent(),
                Value<bool> completed = const Value.absent(),
              }) => MediaHistoryCompanion(
                internalId: internalId,
                mediaId: mediaId,
                accessedAt: accessedAt,
                progressSeconds: progressSeconds,
                completed: completed,
              ),
          createCompanionCallback:
              ({
                Value<int> internalId = const Value.absent(),
                required int mediaId,
                Value<DateTime> accessedAt = const Value.absent(),
                Value<BigInt?> progressSeconds = const Value.absent(),
                Value<bool> completed = const Value.absent(),
              }) => MediaHistoryCompanion.insert(
                internalId: internalId,
                mediaId: mediaId,
                accessedAt: accessedAt,
                progressSeconds: progressSeconds,
                completed: completed,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$MediaHistoryTable, MediaHistoryEntity>(table),
                  $$MediaHistoryTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({mediaId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (mediaId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.mediaId,
                        referencedTable: $$MediaHistoryTableReferences
                            ._mediaIdTable(db),
                        referencedColumn: $$MediaHistoryTableReferences
                            ._mediaIdTable(db)
                            .internalId,
                      ) as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$MediaHistoryTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $MediaHistoryTable,
      MediaHistoryEntity,
      $$MediaHistoryTableFilterComposer,
      $$MediaHistoryTableOrderingComposer,
      $$MediaHistoryTableAnnotationComposer,
      $$MediaHistoryTableCreateCompanionBuilder,
      $$MediaHistoryTableUpdateCompanionBuilder,
      (MediaHistoryEntity, $$MediaHistoryTableReferences),
      MediaHistoryEntity,
      PrefetchHooks Function({bool mediaId})
    >;
typedef $$VideoTableCreateCompanionBuilder = VideoCompanion Function({
  Value<int> mediaId,
  required BigInt duration,
  Value<BigInt?> viewCount,
});
typedef $$VideoTableUpdateCompanionBuilder = VideoCompanion Function({
  Value<int> mediaId,
  Value<BigInt> duration,
  Value<BigInt?> viewCount,
});

final class $$VideoTableReferences
    extends BaseReferences<_$AppDatabase, $VideoTable, VideoEntity> {
  $$VideoTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $MediaTable _mediaIdTable(_$AppDatabase db) =>
      db.media.createAlias('video__media_id__media__internal_id');

  $$MediaTableProcessedTableManager get mediaId {
    final $_column = $_itemColumn<int>('media_id')!;

    final manager = $$MediaTableTableManager(
      $_db,
      $_db.media,
    ).filter((f) => f.internalId.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_mediaIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$VideoTableFilterComposer extends Composer<_$AppDatabase, $VideoTable> {
  $$VideoTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<BigInt> get duration => $composableBuilder(
    column: $table.duration,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<BigInt> get viewCount => $composableBuilder(
    column: $table.viewCount,
    builder: (column) => ColumnFilters(column),
  );

  $$MediaTableFilterComposer get mediaId {
    final $$MediaTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.mediaId,
      referencedTable: $db.media,
      getReferencedColumn: (t) => t.internalId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MediaTableFilterComposer(
            $db: $db,
            $table: $db.media,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$VideoTableOrderingComposer
    extends Composer<_$AppDatabase, $VideoTable> {
  $$VideoTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<BigInt> get duration => $composableBuilder(
    column: $table.duration,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<BigInt> get viewCount => $composableBuilder(
    column: $table.viewCount,
    builder: (column) => ColumnOrderings(column),
  );

  $$MediaTableOrderingComposer get mediaId {
    final $$MediaTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.mediaId,
      referencedTable: $db.media,
      getReferencedColumn: (t) => t.internalId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MediaTableOrderingComposer(
            $db: $db,
            $table: $db.media,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$VideoTableAnnotationComposer
    extends Composer<_$AppDatabase, $VideoTable> {
  $$VideoTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<BigInt> get duration =>
      $composableBuilder(column: $table.duration, builder: (column) => column);

  GeneratedColumn<BigInt> get viewCount =>
      $composableBuilder(column: $table.viewCount, builder: (column) => column);

  $$MediaTableAnnotationComposer get mediaId {
    final $$MediaTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.mediaId,
      referencedTable: $db.media,
      getReferencedColumn: (t) => t.internalId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MediaTableAnnotationComposer(
            $db: $db,
            $table: $db.media,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$VideoTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $VideoTable,
          VideoEntity,
          $$VideoTableFilterComposer,
          $$VideoTableOrderingComposer,
          $$VideoTableAnnotationComposer,
          $$VideoTableCreateCompanionBuilder,
          $$VideoTableUpdateCompanionBuilder,
          (VideoEntity, $$VideoTableReferences),
          VideoEntity,
          PrefetchHooks Function({bool mediaId})
        > {
  $$VideoTableTableManager(_$AppDatabase db, $VideoTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$VideoTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$VideoTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$VideoTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> mediaId = const Value.absent(),
                Value<BigInt> duration = const Value.absent(),
                Value<BigInt?> viewCount = const Value.absent(),
              }) => VideoCompanion(
                mediaId: mediaId,
                duration: duration,
                viewCount: viewCount,
              ),
          createCompanionCallback:
              ({
                Value<int> mediaId = const Value.absent(),
                required BigInt duration,
                Value<BigInt?> viewCount = const Value.absent(),
              }) => VideoCompanion.insert(
                mediaId: mediaId,
                duration: duration,
                viewCount: viewCount,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$VideoTable, VideoEntity>(table),
                  $$VideoTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({mediaId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (mediaId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.mediaId,
                        referencedTable: $$VideoTableReferences._mediaIdTable(
                          db,
                        ),
                        referencedColumn: $$VideoTableReferences
                            ._mediaIdTable(db)
                            .internalId,
                      ) as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$VideoTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $VideoTable,
      VideoEntity,
      $$VideoTableFilterComposer,
      $$VideoTableOrderingComposer,
      $$VideoTableAnnotationComposer,
      $$VideoTableCreateCompanionBuilder,
      $$VideoTableUpdateCompanionBuilder,
      (VideoEntity, $$VideoTableReferences),
      VideoEntity,
      PrefetchHooks Function({bool mediaId})
    >;
typedef $$CreatorProfileTableCreateCompanionBuilder =
    CreatorProfileCompanion Function({
      Value<int> internalId,
      required String serviceId,
      required String id,
      required String url,
      required String name,
      Value<String?> thumbnailUrl,
      Value<String?> description,
      Value<int?> subscribers,
      Value<int?> videos,
      Value<String?> handle,
      Value<String?> profileUrl,
    });
typedef $$CreatorProfileTableUpdateCompanionBuilder =
    CreatorProfileCompanion Function({
      Value<int> internalId,
      Value<String> serviceId,
      Value<String> id,
      Value<String> url,
      Value<String> name,
      Value<String?> thumbnailUrl,
      Value<String?> description,
      Value<int?> subscribers,
      Value<int?> videos,
      Value<String?> handle,
      Value<String?> profileUrl,
    });

class $$CreatorProfileTableFilterComposer
    extends Composer<_$AppDatabase, $CreatorProfileTable> {
  $$CreatorProfileTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get internalId => $composableBuilder(
    column: $table.internalId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get serviceId => $composableBuilder(
    column: $table.serviceId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get url => $composableBuilder(
    column: $table.url,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get thumbnailUrl => $composableBuilder(
    column: $table.thumbnailUrl,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get description => $composableBuilder(
    column: $table.description,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get subscribers => $composableBuilder(
    column: $table.subscribers,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get videos => $composableBuilder(
    column: $table.videos,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get handle => $composableBuilder(
    column: $table.handle,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get profileUrl => $composableBuilder(
    column: $table.profileUrl,
    builder: (column) => ColumnFilters(column),
  );
}

class $$CreatorProfileTableOrderingComposer
    extends Composer<_$AppDatabase, $CreatorProfileTable> {
  $$CreatorProfileTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get internalId => $composableBuilder(
    column: $table.internalId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get serviceId => $composableBuilder(
    column: $table.serviceId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get url => $composableBuilder(
    column: $table.url,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get thumbnailUrl => $composableBuilder(
    column: $table.thumbnailUrl,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get description => $composableBuilder(
    column: $table.description,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get subscribers => $composableBuilder(
    column: $table.subscribers,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get videos => $composableBuilder(
    column: $table.videos,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get handle => $composableBuilder(
    column: $table.handle,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get profileUrl => $composableBuilder(
    column: $table.profileUrl,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$CreatorProfileTableAnnotationComposer
    extends Composer<_$AppDatabase, $CreatorProfileTable> {
  $$CreatorProfileTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get internalId => $composableBuilder(
    column: $table.internalId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get serviceId =>
      $composableBuilder(column: $table.serviceId, builder: (column) => column);

  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get url =>
      $composableBuilder(column: $table.url, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get thumbnailUrl => $composableBuilder(
    column: $table.thumbnailUrl,
    builder: (column) => column,
  );

  GeneratedColumn<String> get description => $composableBuilder(
    column: $table.description,
    builder: (column) => column,
  );

  GeneratedColumn<int> get subscribers => $composableBuilder(
    column: $table.subscribers,
    builder: (column) => column,
  );

  GeneratedColumn<int> get videos =>
      $composableBuilder(column: $table.videos, builder: (column) => column);

  GeneratedColumn<String> get handle =>
      $composableBuilder(column: $table.handle, builder: (column) => column);

  GeneratedColumn<String> get profileUrl => $composableBuilder(
    column: $table.profileUrl,
    builder: (column) => column,
  );
}

class $$CreatorProfileTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $CreatorProfileTable,
          CreatorProfileEntity,
          $$CreatorProfileTableFilterComposer,
          $$CreatorProfileTableOrderingComposer,
          $$CreatorProfileTableAnnotationComposer,
          $$CreatorProfileTableCreateCompanionBuilder,
          $$CreatorProfileTableUpdateCompanionBuilder,
          (
            CreatorProfileEntity,
            BaseReferences<
              _$AppDatabase,
              $CreatorProfileTable,
              CreatorProfileEntity
            >,
          ),
          CreatorProfileEntity,
          PrefetchHooks Function()
        > {
  $$CreatorProfileTableTableManager(
    _$AppDatabase db,
    $CreatorProfileTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$CreatorProfileTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$CreatorProfileTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$CreatorProfileTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> internalId = const Value.absent(),
                Value<String> serviceId = const Value.absent(),
                Value<String> id = const Value.absent(),
                Value<String> url = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String?> thumbnailUrl = const Value.absent(),
                Value<String?> description = const Value.absent(),
                Value<int?> subscribers = const Value.absent(),
                Value<int?> videos = const Value.absent(),
                Value<String?> handle = const Value.absent(),
                Value<String?> profileUrl = const Value.absent(),
              }) => CreatorProfileCompanion(
                internalId: internalId,
                serviceId: serviceId,
                id: id,
                url: url,
                name: name,
                thumbnailUrl: thumbnailUrl,
                description: description,
                subscribers: subscribers,
                videos: videos,
                handle: handle,
                profileUrl: profileUrl,
              ),
          createCompanionCallback:
              ({
                Value<int> internalId = const Value.absent(),
                required String serviceId,
                required String id,
                required String url,
                required String name,
                Value<String?> thumbnailUrl = const Value.absent(),
                Value<String?> description = const Value.absent(),
                Value<int?> subscribers = const Value.absent(),
                Value<int?> videos = const Value.absent(),
                Value<String?> handle = const Value.absent(),
                Value<String?> profileUrl = const Value.absent(),
              }) => CreatorProfileCompanion.insert(
                internalId: internalId,
                serviceId: serviceId,
                id: id,
                url: url,
                name: name,
                thumbnailUrl: thumbnailUrl,
                description: description,
                subscribers: subscribers,
                videos: videos,
                handle: handle,
                profileUrl: profileUrl,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$CreatorProfileTable, CreatorProfileEntity>(
                    table,
                  ),
                  BaseReferences<
                    _$AppDatabase,
                    $CreatorProfileTable,
                    CreatorProfileEntity
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$CreatorProfileTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $CreatorProfileTable,
      CreatorProfileEntity,
      $$CreatorProfileTableFilterComposer,
      $$CreatorProfileTableOrderingComposer,
      $$CreatorProfileTableAnnotationComposer,
      $$CreatorProfileTableCreateCompanionBuilder,
      $$CreatorProfileTableUpdateCompanionBuilder,
      (
        CreatorProfileEntity,
        BaseReferences<
          _$AppDatabase,
          $CreatorProfileTable,
          CreatorProfileEntity
        >,
      ),
      CreatorProfileEntity,
      PrefetchHooks Function()
    >;
typedef $$ArticleTableCreateCompanionBuilder = ArticleCompanion Function({
  Value<int> mediaId,
  required String content,
  Value<String?> author,
  Value<BigInt?> wordCount,
});
typedef $$ArticleTableUpdateCompanionBuilder = ArticleCompanion Function({
  Value<int> mediaId,
  Value<String> content,
  Value<String?> author,
  Value<BigInt?> wordCount,
});

final class $$ArticleTableReferences
    extends BaseReferences<_$AppDatabase, $ArticleTable, ArticleEntity> {
  $$ArticleTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $MediaTable _mediaIdTable(_$AppDatabase db) =>
      db.media.createAlias('article__media_id__media__internal_id');

  $$MediaTableProcessedTableManager get mediaId {
    final $_column = $_itemColumn<int>('media_id')!;

    final manager = $$MediaTableTableManager(
      $_db,
      $_db.media,
    ).filter((f) => f.internalId.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_mediaIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$ArticleTableFilterComposer
    extends Composer<_$AppDatabase, $ArticleTable> {
  $$ArticleTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get content => $composableBuilder(
    column: $table.content,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get author => $composableBuilder(
    column: $table.author,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<BigInt> get wordCount => $composableBuilder(
    column: $table.wordCount,
    builder: (column) => ColumnFilters(column),
  );

  $$MediaTableFilterComposer get mediaId {
    final $$MediaTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.mediaId,
      referencedTable: $db.media,
      getReferencedColumn: (t) => t.internalId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MediaTableFilterComposer(
            $db: $db,
            $table: $db.media,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ArticleTableOrderingComposer
    extends Composer<_$AppDatabase, $ArticleTable> {
  $$ArticleTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get content => $composableBuilder(
    column: $table.content,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get author => $composableBuilder(
    column: $table.author,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<BigInt> get wordCount => $composableBuilder(
    column: $table.wordCount,
    builder: (column) => ColumnOrderings(column),
  );

  $$MediaTableOrderingComposer get mediaId {
    final $$MediaTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.mediaId,
      referencedTable: $db.media,
      getReferencedColumn: (t) => t.internalId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MediaTableOrderingComposer(
            $db: $db,
            $table: $db.media,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ArticleTableAnnotationComposer
    extends Composer<_$AppDatabase, $ArticleTable> {
  $$ArticleTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get content =>
      $composableBuilder(column: $table.content, builder: (column) => column);

  GeneratedColumn<String> get author =>
      $composableBuilder(column: $table.author, builder: (column) => column);

  GeneratedColumn<BigInt> get wordCount =>
      $composableBuilder(column: $table.wordCount, builder: (column) => column);

  $$MediaTableAnnotationComposer get mediaId {
    final $$MediaTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.mediaId,
      referencedTable: $db.media,
      getReferencedColumn: (t) => t.internalId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MediaTableAnnotationComposer(
            $db: $db,
            $table: $db.media,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ArticleTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ArticleTable,
          ArticleEntity,
          $$ArticleTableFilterComposer,
          $$ArticleTableOrderingComposer,
          $$ArticleTableAnnotationComposer,
          $$ArticleTableCreateCompanionBuilder,
          $$ArticleTableUpdateCompanionBuilder,
          (ArticleEntity, $$ArticleTableReferences),
          ArticleEntity,
          PrefetchHooks Function({bool mediaId})
        > {
  $$ArticleTableTableManager(_$AppDatabase db, $ArticleTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ArticleTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ArticleTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ArticleTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> mediaId = const Value.absent(),
                Value<String> content = const Value.absent(),
                Value<String?> author = const Value.absent(),
                Value<BigInt?> wordCount = const Value.absent(),
              }) => ArticleCompanion(
                mediaId: mediaId,
                content: content,
                author: author,
                wordCount: wordCount,
              ),
          createCompanionCallback:
              ({
                Value<int> mediaId = const Value.absent(),
                required String content,
                Value<String?> author = const Value.absent(),
                Value<BigInt?> wordCount = const Value.absent(),
              }) => ArticleCompanion.insert(
                mediaId: mediaId,
                content: content,
                author: author,
                wordCount: wordCount,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ArticleTable, ArticleEntity>(table),
                  $$ArticleTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({mediaId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (mediaId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.mediaId,
                        referencedTable: $$ArticleTableReferences._mediaIdTable(
                          db,
                        ),
                        referencedColumn: $$ArticleTableReferences
                            ._mediaIdTable(db)
                            .internalId,
                      ) as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$ArticleTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ArticleTable,
      ArticleEntity,
      $$ArticleTableFilterComposer,
      $$ArticleTableOrderingComposer,
      $$ArticleTableAnnotationComposer,
      $$ArticleTableCreateCompanionBuilder,
      $$ArticleTableUpdateCompanionBuilder,
      (ArticleEntity, $$ArticleTableReferences),
      ArticleEntity,
      PrefetchHooks Function({bool mediaId})
    >;
typedef $$PostTableCreateCompanionBuilder = PostCompanion Function({
  Value<int> mediaId,
  required String content,
  required String imageUrlsJson,
});
typedef $$PostTableUpdateCompanionBuilder = PostCompanion Function({
  Value<int> mediaId,
  Value<String> content,
  Value<String> imageUrlsJson,
});

final class $$PostTableReferences
    extends BaseReferences<_$AppDatabase, $PostTable, PostEntity> {
  $$PostTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $MediaTable _mediaIdTable(_$AppDatabase db) =>
      db.media.createAlias('post__media_id__media__internal_id');

  $$MediaTableProcessedTableManager get mediaId {
    final $_column = $_itemColumn<int>('media_id')!;

    final manager = $$MediaTableTableManager(
      $_db,
      $_db.media,
    ).filter((f) => f.internalId.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_mediaIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$PostTableFilterComposer extends Composer<_$AppDatabase, $PostTable> {
  $$PostTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get content => $composableBuilder(
    column: $table.content,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get imageUrlsJson => $composableBuilder(
    column: $table.imageUrlsJson,
    builder: (column) => ColumnFilters(column),
  );

  $$MediaTableFilterComposer get mediaId {
    final $$MediaTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.mediaId,
      referencedTable: $db.media,
      getReferencedColumn: (t) => t.internalId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MediaTableFilterComposer(
            $db: $db,
            $table: $db.media,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$PostTableOrderingComposer extends Composer<_$AppDatabase, $PostTable> {
  $$PostTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get content => $composableBuilder(
    column: $table.content,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get imageUrlsJson => $composableBuilder(
    column: $table.imageUrlsJson,
    builder: (column) => ColumnOrderings(column),
  );

  $$MediaTableOrderingComposer get mediaId {
    final $$MediaTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.mediaId,
      referencedTable: $db.media,
      getReferencedColumn: (t) => t.internalId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MediaTableOrderingComposer(
            $db: $db,
            $table: $db.media,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$PostTableAnnotationComposer
    extends Composer<_$AppDatabase, $PostTable> {
  $$PostTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get content =>
      $composableBuilder(column: $table.content, builder: (column) => column);

  GeneratedColumn<String> get imageUrlsJson => $composableBuilder(
    column: $table.imageUrlsJson,
    builder: (column) => column,
  );

  $$MediaTableAnnotationComposer get mediaId {
    final $$MediaTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.mediaId,
      referencedTable: $db.media,
      getReferencedColumn: (t) => t.internalId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MediaTableAnnotationComposer(
            $db: $db,
            $table: $db.media,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$PostTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $PostTable,
          PostEntity,
          $$PostTableFilterComposer,
          $$PostTableOrderingComposer,
          $$PostTableAnnotationComposer,
          $$PostTableCreateCompanionBuilder,
          $$PostTableUpdateCompanionBuilder,
          (PostEntity, $$PostTableReferences),
          PostEntity,
          PrefetchHooks Function({bool mediaId})
        > {
  $$PostTableTableManager(_$AppDatabase db, $PostTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$PostTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$PostTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$PostTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> mediaId = const Value.absent(),
                Value<String> content = const Value.absent(),
                Value<String> imageUrlsJson = const Value.absent(),
              }) => PostCompanion(
                mediaId: mediaId,
                content: content,
                imageUrlsJson: imageUrlsJson,
              ),
          createCompanionCallback:
              ({
                Value<int> mediaId = const Value.absent(),
                required String content,
                required String imageUrlsJson,
              }) => PostCompanion.insert(
                mediaId: mediaId,
                content: content,
                imageUrlsJson: imageUrlsJson,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$PostTable, PostEntity>(table),
                  $$PostTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({mediaId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (mediaId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.mediaId,
                        referencedTable: $$PostTableReferences._mediaIdTable(
                          db,
                        ),
                        referencedColumn: $$PostTableReferences
                            ._mediaIdTable(db)
                            .internalId,
                      ) as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$PostTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $PostTable,
      PostEntity,
      $$PostTableFilterComposer,
      $$PostTableOrderingComposer,
      $$PostTableAnnotationComposer,
      $$PostTableCreateCompanionBuilder,
      $$PostTableUpdateCompanionBuilder,
      (PostEntity, $$PostTableReferences),
      PostEntity,
      PrefetchHooks Function({bool mediaId})
    >;
typedef $$LocalBookmarkTableCreateCompanionBuilder =
    LocalBookmarkCompanion Function({
      Value<int> internalId,
      required String sourceId,
      required String originalId,
      required String title,
      required String url,
      Value<String?> thumbnailUrl,
      Value<String?> creatorProfileId,
      Value<String?> creatorProfileName,
      Value<DateTime> createdAt,
    });
typedef $$LocalBookmarkTableUpdateCompanionBuilder =
    LocalBookmarkCompanion Function({
      Value<int> internalId,
      Value<String> sourceId,
      Value<String> originalId,
      Value<String> title,
      Value<String> url,
      Value<String?> thumbnailUrl,
      Value<String?> creatorProfileId,
      Value<String?> creatorProfileName,
      Value<DateTime> createdAt,
    });

class $$LocalBookmarkTableFilterComposer
    extends Composer<_$AppDatabase, $LocalBookmarkTable> {
  $$LocalBookmarkTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get internalId => $composableBuilder(
    column: $table.internalId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get sourceId => $composableBuilder(
    column: $table.sourceId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get originalId => $composableBuilder(
    column: $table.originalId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get url => $composableBuilder(
    column: $table.url,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get thumbnailUrl => $composableBuilder(
    column: $table.thumbnailUrl,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get creatorProfileId => $composableBuilder(
    column: $table.creatorProfileId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get creatorProfileName => $composableBuilder(
    column: $table.creatorProfileName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$LocalBookmarkTableOrderingComposer
    extends Composer<_$AppDatabase, $LocalBookmarkTable> {
  $$LocalBookmarkTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get internalId => $composableBuilder(
    column: $table.internalId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get sourceId => $composableBuilder(
    column: $table.sourceId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get originalId => $composableBuilder(
    column: $table.originalId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get url => $composableBuilder(
    column: $table.url,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get thumbnailUrl => $composableBuilder(
    column: $table.thumbnailUrl,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get creatorProfileId => $composableBuilder(
    column: $table.creatorProfileId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get creatorProfileName => $composableBuilder(
    column: $table.creatorProfileName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$LocalBookmarkTableAnnotationComposer
    extends Composer<_$AppDatabase, $LocalBookmarkTable> {
  $$LocalBookmarkTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get internalId => $composableBuilder(
    column: $table.internalId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get sourceId =>
      $composableBuilder(column: $table.sourceId, builder: (column) => column);

  GeneratedColumn<String> get originalId => $composableBuilder(
    column: $table.originalId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get url =>
      $composableBuilder(column: $table.url, builder: (column) => column);

  GeneratedColumn<String> get thumbnailUrl => $composableBuilder(
    column: $table.thumbnailUrl,
    builder: (column) => column,
  );

  GeneratedColumn<String> get creatorProfileId => $composableBuilder(
    column: $table.creatorProfileId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get creatorProfileName => $composableBuilder(
    column: $table.creatorProfileName,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);
}

class $$LocalBookmarkTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $LocalBookmarkTable,
          LocalBookmarkEntity,
          $$LocalBookmarkTableFilterComposer,
          $$LocalBookmarkTableOrderingComposer,
          $$LocalBookmarkTableAnnotationComposer,
          $$LocalBookmarkTableCreateCompanionBuilder,
          $$LocalBookmarkTableUpdateCompanionBuilder,
          (
            LocalBookmarkEntity,
            BaseReferences<
              _$AppDatabase,
              $LocalBookmarkTable,
              LocalBookmarkEntity
            >,
          ),
          LocalBookmarkEntity,
          PrefetchHooks Function()
        > {
  $$LocalBookmarkTableTableManager(_$AppDatabase db, $LocalBookmarkTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$LocalBookmarkTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$LocalBookmarkTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$LocalBookmarkTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> internalId = const Value.absent(),
                Value<String> sourceId = const Value.absent(),
                Value<String> originalId = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<String> url = const Value.absent(),
                Value<String?> thumbnailUrl = const Value.absent(),
                Value<String?> creatorProfileId = const Value.absent(),
                Value<String?> creatorProfileName = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
              }) => LocalBookmarkCompanion(
                internalId: internalId,
                sourceId: sourceId,
                originalId: originalId,
                title: title,
                url: url,
                thumbnailUrl: thumbnailUrl,
                creatorProfileId: creatorProfileId,
                creatorProfileName: creatorProfileName,
                createdAt: createdAt,
              ),
          createCompanionCallback:
              ({
                Value<int> internalId = const Value.absent(),
                required String sourceId,
                required String originalId,
                required String title,
                required String url,
                Value<String?> thumbnailUrl = const Value.absent(),
                Value<String?> creatorProfileId = const Value.absent(),
                Value<String?> creatorProfileName = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
              }) => LocalBookmarkCompanion.insert(
                internalId: internalId,
                sourceId: sourceId,
                originalId: originalId,
                title: title,
                url: url,
                thumbnailUrl: thumbnailUrl,
                creatorProfileId: creatorProfileId,
                creatorProfileName: creatorProfileName,
                createdAt: createdAt,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$LocalBookmarkTable, LocalBookmarkEntity>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $LocalBookmarkTable,
                    LocalBookmarkEntity
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$LocalBookmarkTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $LocalBookmarkTable,
      LocalBookmarkEntity,
      $$LocalBookmarkTableFilterComposer,
      $$LocalBookmarkTableOrderingComposer,
      $$LocalBookmarkTableAnnotationComposer,
      $$LocalBookmarkTableCreateCompanionBuilder,
      $$LocalBookmarkTableUpdateCompanionBuilder,
      (
        LocalBookmarkEntity,
        BaseReferences<_$AppDatabase, $LocalBookmarkTable, LocalBookmarkEntity>,
      ),
      LocalBookmarkEntity,
      PrefetchHooks Function()
    >;
typedef $$LocalPlaylistTableCreateCompanionBuilder =
    LocalPlaylistCompanion Function({
      Value<int> internalId,
      required String sourceId,
      required String name,
      Value<DateTime> createdAt,
      Value<DateTime> updatedAt,
    });
typedef $$LocalPlaylistTableUpdateCompanionBuilder =
    LocalPlaylistCompanion Function({
      Value<int> internalId,
      Value<String> sourceId,
      Value<String> name,
      Value<DateTime> createdAt,
      Value<DateTime> updatedAt,
    });

final class $$LocalPlaylistTableReferences
    extends
        BaseReferences<
          _$AppDatabase,
          $LocalPlaylistTable,
          LocalPlaylistEntity
        > {
  $$LocalPlaylistTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static MultiTypedResultKey<
    $LocalPlaylistItemTable,
    List<LocalPlaylistItemEntity>
  >
  _localPlaylistItemRefsTable(_$AppDatabase db) =>
      MultiTypedResultKey.fromTable(
        db.localPlaylistItem,
        aliasName:
            'local_playlist__internal_id__local_playlist_item__playlist_id',
      );

  $$LocalPlaylistItemTableProcessedTableManager get localPlaylistItemRefs {
    final manager =
        $$LocalPlaylistItemTableTableManager(
          $_db,
          $_db.localPlaylistItem,
        ).filter(
          (f) => f.playlistId.internalId.sqlEquals(
            $_itemColumn<int>('internal_id')!,
          ),
        );

    final cache = $_typedResult.readTableOrNull(
      _localPlaylistItemRefsTable($_db),
    );
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$LocalPlaylistTableFilterComposer
    extends Composer<_$AppDatabase, $LocalPlaylistTable> {
  $$LocalPlaylistTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get internalId => $composableBuilder(
    column: $table.internalId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get sourceId => $composableBuilder(
    column: $table.sourceId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  Expression<bool> localPlaylistItemRefs(
    Expression<bool> Function($$LocalPlaylistItemTableFilterComposer f) f,
  ) {
    final $$LocalPlaylistItemTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.internalId,
      referencedTable: $db.localPlaylistItem,
      getReferencedColumn: (t) => t.playlistId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$LocalPlaylistItemTableFilterComposer(
            $db: $db,
            $table: $db.localPlaylistItem,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$LocalPlaylistTableOrderingComposer
    extends Composer<_$AppDatabase, $LocalPlaylistTable> {
  $$LocalPlaylistTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get internalId => $composableBuilder(
    column: $table.internalId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get sourceId => $composableBuilder(
    column: $table.sourceId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$LocalPlaylistTableAnnotationComposer
    extends Composer<_$AppDatabase, $LocalPlaylistTable> {
  $$LocalPlaylistTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get internalId => $composableBuilder(
    column: $table.internalId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get sourceId =>
      $composableBuilder(column: $table.sourceId, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  Expression<T> localPlaylistItemRefs<T extends Object>(
    Expression<T> Function($$LocalPlaylistItemTableAnnotationComposer a) f,
  ) {
    final $$LocalPlaylistItemTableAnnotationComposer composer =
        $composerBuilder(
          composer: this,
          getCurrentColumn: (t) => t.internalId,
          referencedTable: $db.localPlaylistItem,
          getReferencedColumn: (t) => t.playlistId,
          builder:
              (
                joinBuilder, {
                $addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer,
              }) => $$LocalPlaylistItemTableAnnotationComposer(
                $db: $db,
                $table: $db.localPlaylistItem,
                $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
                joinBuilder: joinBuilder,
                $removeJoinBuilderFromRootComposer:
                    $removeJoinBuilderFromRootComposer,
              ),
        );
    return f(composer);
  }
}

class $$LocalPlaylistTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $LocalPlaylistTable,
          LocalPlaylistEntity,
          $$LocalPlaylistTableFilterComposer,
          $$LocalPlaylistTableOrderingComposer,
          $$LocalPlaylistTableAnnotationComposer,
          $$LocalPlaylistTableCreateCompanionBuilder,
          $$LocalPlaylistTableUpdateCompanionBuilder,
          (LocalPlaylistEntity, $$LocalPlaylistTableReferences),
          LocalPlaylistEntity,
          PrefetchHooks Function({bool localPlaylistItemRefs})
        > {
  $$LocalPlaylistTableTableManager(_$AppDatabase db, $LocalPlaylistTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$LocalPlaylistTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$LocalPlaylistTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$LocalPlaylistTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> internalId = const Value.absent(),
                Value<String> sourceId = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
              }) => LocalPlaylistCompanion(
                internalId: internalId,
                sourceId: sourceId,
                name: name,
                createdAt: createdAt,
                updatedAt: updatedAt,
              ),
          createCompanionCallback:
              ({
                Value<int> internalId = const Value.absent(),
                required String sourceId,
                required String name,
                Value<DateTime> createdAt = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
              }) => LocalPlaylistCompanion.insert(
                internalId: internalId,
                sourceId: sourceId,
                name: name,
                createdAt: createdAt,
                updatedAt: updatedAt,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$LocalPlaylistTable, LocalPlaylistEntity>(table),
                  $$LocalPlaylistTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({localPlaylistItemRefs = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [
                if (localPlaylistItemRefs) db.localPlaylistItem,
              ],
              addJoins: null,
              getPrefetchedDataCallback: (items) async {
                return [
                  if (localPlaylistItemRefs)
                    await $_getPrefetchedDataByColumns<
                      LocalPlaylistEntity,
                      $LocalPlaylistTable,
                      LocalPlaylistItemEntity,
                      $LocalPlaylistItemTable
                    >(
                      currentTable: table,
                      referencedTable: $$LocalPlaylistTableReferences
                          ._localPlaylistItemRefsTable(db),
                      managerFromTypedResult: (p0) =>
                          $$LocalPlaylistTableReferences(
                            db,
                            table,
                            p0,
                          ).localPlaylistItemRefs,
                      currentColumn: 'internal_id',
                      referencedColumn: 'playlist_id',
                      typedResults: items,
                    ),
                ];
              },
            );
          },
        ),
      );
}

typedef $$LocalPlaylistTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $LocalPlaylistTable,
      LocalPlaylistEntity,
      $$LocalPlaylistTableFilterComposer,
      $$LocalPlaylistTableOrderingComposer,
      $$LocalPlaylistTableAnnotationComposer,
      $$LocalPlaylistTableCreateCompanionBuilder,
      $$LocalPlaylistTableUpdateCompanionBuilder,
      (LocalPlaylistEntity, $$LocalPlaylistTableReferences),
      LocalPlaylistEntity,
      PrefetchHooks Function({bool localPlaylistItemRefs})
    >;
typedef $$LocalPlaylistItemTableCreateCompanionBuilder =
    LocalPlaylistItemCompanion Function({
      Value<int> internalId,
      required int playlistId,
      required String sourceId,
      required String originalId,
      required String title,
      required String url,
      Value<String?> thumbnailUrl,
      required int position,
      Value<DateTime> addedAt,
    });
typedef $$LocalPlaylistItemTableUpdateCompanionBuilder =
    LocalPlaylistItemCompanion Function({
      Value<int> internalId,
      Value<int> playlistId,
      Value<String> sourceId,
      Value<String> originalId,
      Value<String> title,
      Value<String> url,
      Value<String?> thumbnailUrl,
      Value<int> position,
      Value<DateTime> addedAt,
    });

final class $$LocalPlaylistItemTableReferences
    extends
        BaseReferences<
          _$AppDatabase,
          $LocalPlaylistItemTable,
          LocalPlaylistItemEntity
        > {
  $$LocalPlaylistItemTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static $LocalPlaylistTable _playlistIdTable(_$AppDatabase db) =>
      db.localPlaylist.createAlias(
        'local_playlist_item__playlist_id__local_playlist__internal_id',
      );

  $$LocalPlaylistTableProcessedTableManager get playlistId {
    final $_column = $_itemColumn<int>('playlist_id')!;

    final manager = $$LocalPlaylistTableTableManager(
      $_db,
      $_db.localPlaylist,
    ).filter((f) => f.internalId.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_playlistIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$LocalPlaylistItemTableFilterComposer
    extends Composer<_$AppDatabase, $LocalPlaylistItemTable> {
  $$LocalPlaylistItemTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get internalId => $composableBuilder(
    column: $table.internalId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get sourceId => $composableBuilder(
    column: $table.sourceId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get originalId => $composableBuilder(
    column: $table.originalId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get url => $composableBuilder(
    column: $table.url,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get thumbnailUrl => $composableBuilder(
    column: $table.thumbnailUrl,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get position => $composableBuilder(
    column: $table.position,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get addedAt => $composableBuilder(
    column: $table.addedAt,
    builder: (column) => ColumnFilters(column),
  );

  $$LocalPlaylistTableFilterComposer get playlistId {
    final $$LocalPlaylistTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.playlistId,
      referencedTable: $db.localPlaylist,
      getReferencedColumn: (t) => t.internalId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$LocalPlaylistTableFilterComposer(
            $db: $db,
            $table: $db.localPlaylist,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$LocalPlaylistItemTableOrderingComposer
    extends Composer<_$AppDatabase, $LocalPlaylistItemTable> {
  $$LocalPlaylistItemTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get internalId => $composableBuilder(
    column: $table.internalId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get sourceId => $composableBuilder(
    column: $table.sourceId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get originalId => $composableBuilder(
    column: $table.originalId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get url => $composableBuilder(
    column: $table.url,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get thumbnailUrl => $composableBuilder(
    column: $table.thumbnailUrl,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get position => $composableBuilder(
    column: $table.position,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get addedAt => $composableBuilder(
    column: $table.addedAt,
    builder: (column) => ColumnOrderings(column),
  );

  $$LocalPlaylistTableOrderingComposer get playlistId {
    final $$LocalPlaylistTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.playlistId,
      referencedTable: $db.localPlaylist,
      getReferencedColumn: (t) => t.internalId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$LocalPlaylistTableOrderingComposer(
            $db: $db,
            $table: $db.localPlaylist,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$LocalPlaylistItemTableAnnotationComposer
    extends Composer<_$AppDatabase, $LocalPlaylistItemTable> {
  $$LocalPlaylistItemTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get internalId => $composableBuilder(
    column: $table.internalId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get sourceId =>
      $composableBuilder(column: $table.sourceId, builder: (column) => column);

  GeneratedColumn<String> get originalId => $composableBuilder(
    column: $table.originalId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get url =>
      $composableBuilder(column: $table.url, builder: (column) => column);

  GeneratedColumn<String> get thumbnailUrl => $composableBuilder(
    column: $table.thumbnailUrl,
    builder: (column) => column,
  );

  GeneratedColumn<int> get position =>
      $composableBuilder(column: $table.position, builder: (column) => column);

  GeneratedColumn<DateTime> get addedAt =>
      $composableBuilder(column: $table.addedAt, builder: (column) => column);

  $$LocalPlaylistTableAnnotationComposer get playlistId {
    final $$LocalPlaylistTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.playlistId,
      referencedTable: $db.localPlaylist,
      getReferencedColumn: (t) => t.internalId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$LocalPlaylistTableAnnotationComposer(
            $db: $db,
            $table: $db.localPlaylist,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$LocalPlaylistItemTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $LocalPlaylistItemTable,
          LocalPlaylistItemEntity,
          $$LocalPlaylistItemTableFilterComposer,
          $$LocalPlaylistItemTableOrderingComposer,
          $$LocalPlaylistItemTableAnnotationComposer,
          $$LocalPlaylistItemTableCreateCompanionBuilder,
          $$LocalPlaylistItemTableUpdateCompanionBuilder,
          (LocalPlaylistItemEntity, $$LocalPlaylistItemTableReferences),
          LocalPlaylistItemEntity,
          PrefetchHooks Function({bool playlistId})
        > {
  $$LocalPlaylistItemTableTableManager(
    _$AppDatabase db,
    $LocalPlaylistItemTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$LocalPlaylistItemTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$LocalPlaylistItemTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$LocalPlaylistItemTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<int> internalId = const Value.absent(),
                Value<int> playlistId = const Value.absent(),
                Value<String> sourceId = const Value.absent(),
                Value<String> originalId = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<String> url = const Value.absent(),
                Value<String?> thumbnailUrl = const Value.absent(),
                Value<int> position = const Value.absent(),
                Value<DateTime> addedAt = const Value.absent(),
              }) => LocalPlaylistItemCompanion(
                internalId: internalId,
                playlistId: playlistId,
                sourceId: sourceId,
                originalId: originalId,
                title: title,
                url: url,
                thumbnailUrl: thumbnailUrl,
                position: position,
                addedAt: addedAt,
              ),
          createCompanionCallback:
              ({
                Value<int> internalId = const Value.absent(),
                required int playlistId,
                required String sourceId,
                required String originalId,
                required String title,
                required String url,
                Value<String?> thumbnailUrl = const Value.absent(),
                required int position,
                Value<DateTime> addedAt = const Value.absent(),
              }) => LocalPlaylistItemCompanion.insert(
                internalId: internalId,
                playlistId: playlistId,
                sourceId: sourceId,
                originalId: originalId,
                title: title,
                url: url,
                thumbnailUrl: thumbnailUrl,
                position: position,
                addedAt: addedAt,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$LocalPlaylistItemTable, LocalPlaylistItemEntity>(
                    table,
                  ),
                  $$LocalPlaylistItemTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({playlistId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (playlistId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.playlistId,
                        referencedTable: $$LocalPlaylistItemTableReferences
                            ._playlistIdTable(db),
                        referencedColumn: $$LocalPlaylistItemTableReferences
                            ._playlistIdTable(db)
                            .internalId,
                      ) as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$LocalPlaylistItemTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $LocalPlaylistItemTable,
      LocalPlaylistItemEntity,
      $$LocalPlaylistItemTableFilterComposer,
      $$LocalPlaylistItemTableOrderingComposer,
      $$LocalPlaylistItemTableAnnotationComposer,
      $$LocalPlaylistItemTableCreateCompanionBuilder,
      $$LocalPlaylistItemTableUpdateCompanionBuilder,
      (LocalPlaylistItemEntity, $$LocalPlaylistItemTableReferences),
      LocalPlaylistItemEntity,
      PrefetchHooks Function({bool playlistId})
    >;
typedef $$LocalSubscriptionTableCreateCompanionBuilder =
    LocalSubscriptionCompanion Function({
      Value<int> internalId,
      required String sourceId,
      required String originalId,
      required String name,
      Value<String?> thumbnailUrl,
      Value<String> groupName,
      Value<DateTime> subscribedAt,
      Value<DateTime?> initialSyncCompletedAt,
    });
typedef $$LocalSubscriptionTableUpdateCompanionBuilder =
    LocalSubscriptionCompanion Function({
      Value<int> internalId,
      Value<String> sourceId,
      Value<String> originalId,
      Value<String> name,
      Value<String?> thumbnailUrl,
      Value<String> groupName,
      Value<DateTime> subscribedAt,
      Value<DateTime?> initialSyncCompletedAt,
    });

class $$LocalSubscriptionTableFilterComposer
    extends Composer<_$AppDatabase, $LocalSubscriptionTable> {
  $$LocalSubscriptionTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get internalId => $composableBuilder(
    column: $table.internalId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get sourceId => $composableBuilder(
    column: $table.sourceId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get originalId => $composableBuilder(
    column: $table.originalId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get thumbnailUrl => $composableBuilder(
    column: $table.thumbnailUrl,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get groupName => $composableBuilder(
    column: $table.groupName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get subscribedAt => $composableBuilder(
    column: $table.subscribedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get initialSyncCompletedAt => $composableBuilder(
    column: $table.initialSyncCompletedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$LocalSubscriptionTableOrderingComposer
    extends Composer<_$AppDatabase, $LocalSubscriptionTable> {
  $$LocalSubscriptionTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get internalId => $composableBuilder(
    column: $table.internalId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get sourceId => $composableBuilder(
    column: $table.sourceId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get originalId => $composableBuilder(
    column: $table.originalId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get thumbnailUrl => $composableBuilder(
    column: $table.thumbnailUrl,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get groupName => $composableBuilder(
    column: $table.groupName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get subscribedAt => $composableBuilder(
    column: $table.subscribedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get initialSyncCompletedAt => $composableBuilder(
    column: $table.initialSyncCompletedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$LocalSubscriptionTableAnnotationComposer
    extends Composer<_$AppDatabase, $LocalSubscriptionTable> {
  $$LocalSubscriptionTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get internalId => $composableBuilder(
    column: $table.internalId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get sourceId =>
      $composableBuilder(column: $table.sourceId, builder: (column) => column);

  GeneratedColumn<String> get originalId => $composableBuilder(
    column: $table.originalId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get thumbnailUrl => $composableBuilder(
    column: $table.thumbnailUrl,
    builder: (column) => column,
  );

  GeneratedColumn<String> get groupName =>
      $composableBuilder(column: $table.groupName, builder: (column) => column);

  GeneratedColumn<DateTime> get subscribedAt => $composableBuilder(
    column: $table.subscribedAt,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get initialSyncCompletedAt => $composableBuilder(
    column: $table.initialSyncCompletedAt,
    builder: (column) => column,
  );
}

class $$LocalSubscriptionTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $LocalSubscriptionTable,
          LocalSubscriptionEntity,
          $$LocalSubscriptionTableFilterComposer,
          $$LocalSubscriptionTableOrderingComposer,
          $$LocalSubscriptionTableAnnotationComposer,
          $$LocalSubscriptionTableCreateCompanionBuilder,
          $$LocalSubscriptionTableUpdateCompanionBuilder,
          (
            LocalSubscriptionEntity,
            BaseReferences<
              _$AppDatabase,
              $LocalSubscriptionTable,
              LocalSubscriptionEntity
            >,
          ),
          LocalSubscriptionEntity,
          PrefetchHooks Function()
        > {
  $$LocalSubscriptionTableTableManager(
    _$AppDatabase db,
    $LocalSubscriptionTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$LocalSubscriptionTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$LocalSubscriptionTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$LocalSubscriptionTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<int> internalId = const Value.absent(),
                Value<String> sourceId = const Value.absent(),
                Value<String> originalId = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String?> thumbnailUrl = const Value.absent(),
                Value<String> groupName = const Value.absent(),
                Value<DateTime> subscribedAt = const Value.absent(),
                Value<DateTime?> initialSyncCompletedAt = const Value.absent(),
              }) => LocalSubscriptionCompanion(
                internalId: internalId,
                sourceId: sourceId,
                originalId: originalId,
                name: name,
                thumbnailUrl: thumbnailUrl,
                groupName: groupName,
                subscribedAt: subscribedAt,
                initialSyncCompletedAt: initialSyncCompletedAt,
              ),
          createCompanionCallback:
              ({
                Value<int> internalId = const Value.absent(),
                required String sourceId,
                required String originalId,
                required String name,
                Value<String?> thumbnailUrl = const Value.absent(),
                Value<String> groupName = const Value.absent(),
                Value<DateTime> subscribedAt = const Value.absent(),
                Value<DateTime?> initialSyncCompletedAt = const Value.absent(),
              }) => LocalSubscriptionCompanion.insert(
                internalId: internalId,
                sourceId: sourceId,
                originalId: originalId,
                name: name,
                thumbnailUrl: thumbnailUrl,
                groupName: groupName,
                subscribedAt: subscribedAt,
                initialSyncCompletedAt: initialSyncCompletedAt,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$LocalSubscriptionTable, LocalSubscriptionEntity>(
                    table,
                  ),
                  BaseReferences<
                    _$AppDatabase,
                    $LocalSubscriptionTable,
                    LocalSubscriptionEntity
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$LocalSubscriptionTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $LocalSubscriptionTable,
      LocalSubscriptionEntity,
      $$LocalSubscriptionTableFilterComposer,
      $$LocalSubscriptionTableOrderingComposer,
      $$LocalSubscriptionTableAnnotationComposer,
      $$LocalSubscriptionTableCreateCompanionBuilder,
      $$LocalSubscriptionTableUpdateCompanionBuilder,
      (
        LocalSubscriptionEntity,
        BaseReferences<
          _$AppDatabase,
          $LocalSubscriptionTable,
          LocalSubscriptionEntity
        >,
      ),
      LocalSubscriptionEntity,
      PrefetchHooks Function()
    >;
typedef $$LocalWatchLaterTableCreateCompanionBuilder =
    LocalWatchLaterCompanion Function({
      Value<int> internalId,
      required String sourceId,
      required String originalId,
      required String title,
      required String url,
      Value<String?> thumbnailUrl,
      Value<String?> creatorProfileId,
      Value<String?> creatorProfileName,
      Value<DateTime> savedAt,
    });
typedef $$LocalWatchLaterTableUpdateCompanionBuilder =
    LocalWatchLaterCompanion Function({
      Value<int> internalId,
      Value<String> sourceId,
      Value<String> originalId,
      Value<String> title,
      Value<String> url,
      Value<String?> thumbnailUrl,
      Value<String?> creatorProfileId,
      Value<String?> creatorProfileName,
      Value<DateTime> savedAt,
    });

class $$LocalWatchLaterTableFilterComposer
    extends Composer<_$AppDatabase, $LocalWatchLaterTable> {
  $$LocalWatchLaterTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get internalId => $composableBuilder(
    column: $table.internalId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get sourceId => $composableBuilder(
    column: $table.sourceId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get originalId => $composableBuilder(
    column: $table.originalId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get url => $composableBuilder(
    column: $table.url,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get thumbnailUrl => $composableBuilder(
    column: $table.thumbnailUrl,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get creatorProfileId => $composableBuilder(
    column: $table.creatorProfileId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get creatorProfileName => $composableBuilder(
    column: $table.creatorProfileName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get savedAt => $composableBuilder(
    column: $table.savedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$LocalWatchLaterTableOrderingComposer
    extends Composer<_$AppDatabase, $LocalWatchLaterTable> {
  $$LocalWatchLaterTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get internalId => $composableBuilder(
    column: $table.internalId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get sourceId => $composableBuilder(
    column: $table.sourceId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get originalId => $composableBuilder(
    column: $table.originalId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get url => $composableBuilder(
    column: $table.url,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get thumbnailUrl => $composableBuilder(
    column: $table.thumbnailUrl,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get creatorProfileId => $composableBuilder(
    column: $table.creatorProfileId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get creatorProfileName => $composableBuilder(
    column: $table.creatorProfileName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get savedAt => $composableBuilder(
    column: $table.savedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$LocalWatchLaterTableAnnotationComposer
    extends Composer<_$AppDatabase, $LocalWatchLaterTable> {
  $$LocalWatchLaterTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get internalId => $composableBuilder(
    column: $table.internalId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get sourceId =>
      $composableBuilder(column: $table.sourceId, builder: (column) => column);

  GeneratedColumn<String> get originalId => $composableBuilder(
    column: $table.originalId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get url =>
      $composableBuilder(column: $table.url, builder: (column) => column);

  GeneratedColumn<String> get thumbnailUrl => $composableBuilder(
    column: $table.thumbnailUrl,
    builder: (column) => column,
  );

  GeneratedColumn<String> get creatorProfileId => $composableBuilder(
    column: $table.creatorProfileId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get creatorProfileName => $composableBuilder(
    column: $table.creatorProfileName,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get savedAt =>
      $composableBuilder(column: $table.savedAt, builder: (column) => column);
}

class $$LocalWatchLaterTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $LocalWatchLaterTable,
          LocalWatchLaterEntity,
          $$LocalWatchLaterTableFilterComposer,
          $$LocalWatchLaterTableOrderingComposer,
          $$LocalWatchLaterTableAnnotationComposer,
          $$LocalWatchLaterTableCreateCompanionBuilder,
          $$LocalWatchLaterTableUpdateCompanionBuilder,
          (
            LocalWatchLaterEntity,
            BaseReferences<
              _$AppDatabase,
              $LocalWatchLaterTable,
              LocalWatchLaterEntity
            >,
          ),
          LocalWatchLaterEntity,
          PrefetchHooks Function()
        > {
  $$LocalWatchLaterTableTableManager(
    _$AppDatabase db,
    $LocalWatchLaterTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$LocalWatchLaterTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$LocalWatchLaterTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$LocalWatchLaterTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> internalId = const Value.absent(),
                Value<String> sourceId = const Value.absent(),
                Value<String> originalId = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<String> url = const Value.absent(),
                Value<String?> thumbnailUrl = const Value.absent(),
                Value<String?> creatorProfileId = const Value.absent(),
                Value<String?> creatorProfileName = const Value.absent(),
                Value<DateTime> savedAt = const Value.absent(),
              }) => LocalWatchLaterCompanion(
                internalId: internalId,
                sourceId: sourceId,
                originalId: originalId,
                title: title,
                url: url,
                thumbnailUrl: thumbnailUrl,
                creatorProfileId: creatorProfileId,
                creatorProfileName: creatorProfileName,
                savedAt: savedAt,
              ),
          createCompanionCallback:
              ({
                Value<int> internalId = const Value.absent(),
                required String sourceId,
                required String originalId,
                required String title,
                required String url,
                Value<String?> thumbnailUrl = const Value.absent(),
                Value<String?> creatorProfileId = const Value.absent(),
                Value<String?> creatorProfileName = const Value.absent(),
                Value<DateTime> savedAt = const Value.absent(),
              }) => LocalWatchLaterCompanion.insert(
                internalId: internalId,
                sourceId: sourceId,
                originalId: originalId,
                title: title,
                url: url,
                thumbnailUrl: thumbnailUrl,
                creatorProfileId: creatorProfileId,
                creatorProfileName: creatorProfileName,
                savedAt: savedAt,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$LocalWatchLaterTable, LocalWatchLaterEntity>(
                    table,
                  ),
                  BaseReferences<
                    _$AppDatabase,
                    $LocalWatchLaterTable,
                    LocalWatchLaterEntity
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$LocalWatchLaterTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $LocalWatchLaterTable,
      LocalWatchLaterEntity,
      $$LocalWatchLaterTableFilterComposer,
      $$LocalWatchLaterTableOrderingComposer,
      $$LocalWatchLaterTableAnnotationComposer,
      $$LocalWatchLaterTableCreateCompanionBuilder,
      $$LocalWatchLaterTableUpdateCompanionBuilder,
      (
        LocalWatchLaterEntity,
        BaseReferences<
          _$AppDatabase,
          $LocalWatchLaterTable,
          LocalWatchLaterEntity
        >,
      ),
      LocalWatchLaterEntity,
      PrefetchHooks Function()
    >;
typedef $$FeedEntryTableCreateCompanionBuilder = FeedEntryCompanion Function({
  Value<int> internalId,
  required String sourceId,
  required String channelId,
  required String entryId,
  required String entryType,
  required String title,
  Value<String?> summary,
  required String url,
  Value<String?> thumbnailUrl,
  Value<String?> creatorProfileId,
  Value<String?> creatorProfileName,
  Value<DateTime?> publishedAt,
  Value<bool> isRead,
  Value<DateTime> insertedAt,
});
typedef $$FeedEntryTableUpdateCompanionBuilder = FeedEntryCompanion Function({
  Value<int> internalId,
  Value<String> sourceId,
  Value<String> channelId,
  Value<String> entryId,
  Value<String> entryType,
  Value<String> title,
  Value<String?> summary,
  Value<String> url,
  Value<String?> thumbnailUrl,
  Value<String?> creatorProfileId,
  Value<String?> creatorProfileName,
  Value<DateTime?> publishedAt,
  Value<bool> isRead,
  Value<DateTime> insertedAt,
});

class $$FeedEntryTableFilterComposer
    extends Composer<_$AppDatabase, $FeedEntryTable> {
  $$FeedEntryTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get internalId => $composableBuilder(
    column: $table.internalId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get sourceId => $composableBuilder(
    column: $table.sourceId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get channelId => $composableBuilder(
    column: $table.channelId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get entryId => $composableBuilder(
    column: $table.entryId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get entryType => $composableBuilder(
    column: $table.entryType,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get summary => $composableBuilder(
    column: $table.summary,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get url => $composableBuilder(
    column: $table.url,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get thumbnailUrl => $composableBuilder(
    column: $table.thumbnailUrl,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get creatorProfileId => $composableBuilder(
    column: $table.creatorProfileId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get creatorProfileName => $composableBuilder(
    column: $table.creatorProfileName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get publishedAt => $composableBuilder(
    column: $table.publishedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isRead => $composableBuilder(
    column: $table.isRead,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get insertedAt => $composableBuilder(
    column: $table.insertedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$FeedEntryTableOrderingComposer
    extends Composer<_$AppDatabase, $FeedEntryTable> {
  $$FeedEntryTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get internalId => $composableBuilder(
    column: $table.internalId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get sourceId => $composableBuilder(
    column: $table.sourceId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get channelId => $composableBuilder(
    column: $table.channelId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get entryId => $composableBuilder(
    column: $table.entryId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get entryType => $composableBuilder(
    column: $table.entryType,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get summary => $composableBuilder(
    column: $table.summary,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get url => $composableBuilder(
    column: $table.url,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get thumbnailUrl => $composableBuilder(
    column: $table.thumbnailUrl,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get creatorProfileId => $composableBuilder(
    column: $table.creatorProfileId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get creatorProfileName => $composableBuilder(
    column: $table.creatorProfileName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get publishedAt => $composableBuilder(
    column: $table.publishedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isRead => $composableBuilder(
    column: $table.isRead,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get insertedAt => $composableBuilder(
    column: $table.insertedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$FeedEntryTableAnnotationComposer
    extends Composer<_$AppDatabase, $FeedEntryTable> {
  $$FeedEntryTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get internalId => $composableBuilder(
    column: $table.internalId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get sourceId =>
      $composableBuilder(column: $table.sourceId, builder: (column) => column);

  GeneratedColumn<String> get channelId =>
      $composableBuilder(column: $table.channelId, builder: (column) => column);

  GeneratedColumn<String> get entryId =>
      $composableBuilder(column: $table.entryId, builder: (column) => column);

  GeneratedColumn<String> get entryType =>
      $composableBuilder(column: $table.entryType, builder: (column) => column);

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get summary =>
      $composableBuilder(column: $table.summary, builder: (column) => column);

  GeneratedColumn<String> get url =>
      $composableBuilder(column: $table.url, builder: (column) => column);

  GeneratedColumn<String> get thumbnailUrl => $composableBuilder(
    column: $table.thumbnailUrl,
    builder: (column) => column,
  );

  GeneratedColumn<String> get creatorProfileId => $composableBuilder(
    column: $table.creatorProfileId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get creatorProfileName => $composableBuilder(
    column: $table.creatorProfileName,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get publishedAt => $composableBuilder(
    column: $table.publishedAt,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get isRead =>
      $composableBuilder(column: $table.isRead, builder: (column) => column);

  GeneratedColumn<DateTime> get insertedAt => $composableBuilder(
    column: $table.insertedAt,
    builder: (column) => column,
  );
}

class $$FeedEntryTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $FeedEntryTable,
          FeedEntryEntity,
          $$FeedEntryTableFilterComposer,
          $$FeedEntryTableOrderingComposer,
          $$FeedEntryTableAnnotationComposer,
          $$FeedEntryTableCreateCompanionBuilder,
          $$FeedEntryTableUpdateCompanionBuilder,
          (
            FeedEntryEntity,
            BaseReferences<_$AppDatabase, $FeedEntryTable, FeedEntryEntity>,
          ),
          FeedEntryEntity,
          PrefetchHooks Function()
        > {
  $$FeedEntryTableTableManager(_$AppDatabase db, $FeedEntryTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$FeedEntryTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$FeedEntryTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$FeedEntryTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> internalId = const Value.absent(),
                Value<String> sourceId = const Value.absent(),
                Value<String> channelId = const Value.absent(),
                Value<String> entryId = const Value.absent(),
                Value<String> entryType = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<String?> summary = const Value.absent(),
                Value<String> url = const Value.absent(),
                Value<String?> thumbnailUrl = const Value.absent(),
                Value<String?> creatorProfileId = const Value.absent(),
                Value<String?> creatorProfileName = const Value.absent(),
                Value<DateTime?> publishedAt = const Value.absent(),
                Value<bool> isRead = const Value.absent(),
                Value<DateTime> insertedAt = const Value.absent(),
              }) => FeedEntryCompanion(
                internalId: internalId,
                sourceId: sourceId,
                channelId: channelId,
                entryId: entryId,
                entryType: entryType,
                title: title,
                summary: summary,
                url: url,
                thumbnailUrl: thumbnailUrl,
                creatorProfileId: creatorProfileId,
                creatorProfileName: creatorProfileName,
                publishedAt: publishedAt,
                isRead: isRead,
                insertedAt: insertedAt,
              ),
          createCompanionCallback:
              ({
                Value<int> internalId = const Value.absent(),
                required String sourceId,
                required String channelId,
                required String entryId,
                required String entryType,
                required String title,
                Value<String?> summary = const Value.absent(),
                required String url,
                Value<String?> thumbnailUrl = const Value.absent(),
                Value<String?> creatorProfileId = const Value.absent(),
                Value<String?> creatorProfileName = const Value.absent(),
                Value<DateTime?> publishedAt = const Value.absent(),
                Value<bool> isRead = const Value.absent(),
                Value<DateTime> insertedAt = const Value.absent(),
              }) => FeedEntryCompanion.insert(
                internalId: internalId,
                sourceId: sourceId,
                channelId: channelId,
                entryId: entryId,
                entryType: entryType,
                title: title,
                summary: summary,
                url: url,
                thumbnailUrl: thumbnailUrl,
                creatorProfileId: creatorProfileId,
                creatorProfileName: creatorProfileName,
                publishedAt: publishedAt,
                isRead: isRead,
                insertedAt: insertedAt,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$FeedEntryTable, FeedEntryEntity>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $FeedEntryTable,
                    FeedEntryEntity
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$FeedEntryTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $FeedEntryTable,
      FeedEntryEntity,
      $$FeedEntryTableFilterComposer,
      $$FeedEntryTableOrderingComposer,
      $$FeedEntryTableAnnotationComposer,
      $$FeedEntryTableCreateCompanionBuilder,
      $$FeedEntryTableUpdateCompanionBuilder,
      (
        FeedEntryEntity,
        BaseReferences<_$AppDatabase, $FeedEntryTable, FeedEntryEntity>,
      ),
      FeedEntryEntity,
      PrefetchHooks Function()
    >;

class $AppDatabaseManager {
  final _$AppDatabase _db;
  $AppDatabaseManager(this._db);
  $$RecentSearchQueryTableTableManager get recentSearchQuery =>
      $$RecentSearchQueryTableTableManager(_db, _db.recentSearchQuery);
  $$MediaTableTableManager get media =>
      $$MediaTableTableManager(_db, _db.media);
  $$MediaHistoryTableTableManager get mediaHistory =>
      $$MediaHistoryTableTableManager(_db, _db.mediaHistory);
  $$VideoTableTableManager get video =>
      $$VideoTableTableManager(_db, _db.video);
  $$CreatorProfileTableTableManager get creatorProfile =>
      $$CreatorProfileTableTableManager(_db, _db.creatorProfile);
  $$ArticleTableTableManager get article =>
      $$ArticleTableTableManager(_db, _db.article);
  $$PostTableTableManager get post => $$PostTableTableManager(_db, _db.post);
  $$LocalBookmarkTableTableManager get localBookmark =>
      $$LocalBookmarkTableTableManager(_db, _db.localBookmark);
  $$LocalPlaylistTableTableManager get localPlaylist =>
      $$LocalPlaylistTableTableManager(_db, _db.localPlaylist);
  $$LocalPlaylistItemTableTableManager get localPlaylistItem =>
      $$LocalPlaylistItemTableTableManager(_db, _db.localPlaylistItem);
  $$LocalSubscriptionTableTableManager get localSubscription =>
      $$LocalSubscriptionTableTableManager(_db, _db.localSubscription);
  $$LocalWatchLaterTableTableManager get localWatchLater =>
      $$LocalWatchLaterTableTableManager(_db, _db.localWatchLater);
  $$FeedEntryTableTableManager get feedEntry =>
      $$FeedEntryTableTableManager(_db, _db.feedEntry);
}
