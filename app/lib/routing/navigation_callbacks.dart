// Copyright 2024 The bili Authors. All rights reserved.
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.

/// 导航回调类型定义
///
/// 设计原则：
/// - 页面只声明「发生了什么」，不决定「怎么跳转」
/// - 回调可为 null 表示无实现（no-op）
/// - 路由层提供默认实现，source 隐式从 ServiceSourceProviders 读取
library;

/// 视频导航回调
typedef VideoNavCallback = void Function(String videoId);

/// 直播导航回调
typedef LiveNavCallback = void Function(String roomId);

/// 空间导航回调
typedef SpaceNavCallback = void Function(String mid);

/// 搜索导航回调
typedef SearchNavCallback = void Function(String query);

/// 搜索结果页再次提交 / 换源后替换当前结果页的回调。
///
/// [source] 为空表示沿用当前结果页的来源。页面只声明「要以什么关键词、哪个
/// 来源重新搜索」，替换当前路由由路由层实现，页面因此不依赖 `router.dart`。
typedef ReplaceSearchResultCallback = void Function(
  String query, {
  String? source,
});

/// 播放列表导航回调
typedef PlaylistNavCallback = void Function(String playlistId);

/// 创作者导航回调（媒体库专用，需显式 sourceId）
typedef CreatorNavCallback = void Function(String sourceId, String creatorId);

/// 视频导航回调（媒体库专用，需显式 sourceId）
typedef MediaLibraryVideoNavCallback = void Function(
  String sourceId,
  String videoId,
);

/// 视频导航回调（跨来源时间线专用，需显式 sourceId）
///
/// 统一 Feed 里条目的来源不一定等于全局选中的来源，回调必须带上条目自己的
/// 来源，否则视频 id 会被交给错误的来源解析。
typedef SourceVideoNavCallback = void Function(String sourceId, String videoId);

/// 播放本地播放列表的回调（媒体库专用）。
///
/// [videoIds] 是已按播放列表顺序排好的条目，[startIndex] 是用户要求起播的
/// 下标。解析播放地址与打开队列属于视频路由的职责，页面只声明「播这个列表」。
typedef PlayPlaylistCallback = void Function(
  String sourceId,
  List<String> videoIds, {
  required int startIndex,
});
