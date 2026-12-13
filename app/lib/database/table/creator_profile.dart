import 'package:drift/drift.dart';

@DataClassName('CreatorProfileEntity')
class CreatorProfile() extends Table {
  IntColumn get internalId => integer().autoIncrement()(); // 全局唯一内部ID
  TextColumn get serviceId => text()(); // 服务标识
  TextColumn get id => text()(); // 服务内原始ID
  TextColumn get url => text()();
  TextColumn get name => text()();
  TextColumn get thumbnailUrl => text().nullable()();
  TextColumn get description => text().nullable()();
  IntColumn get subscribers => integer().nullable()();
  IntColumn get videos => integer().nullable()();
  // 平台对外账号名（YouTube `@NASA`）。没有该概念的来源留空，不能用内部 ID 顶替。
  TextColumn get handle => text().nullable()();
  // 来源给出的主页链接；缓存再读出来时要原样带回去，否则详情页会丢掉
  // 「复制主页链接」入口。
  TextColumn get profileUrl => text().nullable()();

  @override
  String get tableName => 'creator_profile';

  @override
  List<Set<Column>> get uniqueKeys => [
    {serviceId, id}, // 保证同一服务下ID唯一
  ];
}
