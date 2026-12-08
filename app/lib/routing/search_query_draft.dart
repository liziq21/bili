import 'package:flutter/foundation.dart';

/// 保存搜索入口页尚未提交的关键词。
///
/// 换源会让 `_ScopedSourceBuilder` 按新 key 重建整棵搜索子树，输入框随之
/// 重新挂载。草稿必须放在重建边界之上，否则用户先输入再切源会丢掉内容。
class SearchQueryDraft() extends ChangeNotifier {
  String _query = '';

  String get query => _query;

  void update(String value) {
    if (value == _query) return;
    _query = value;
    notifyListeners();
  }
}
