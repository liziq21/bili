import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:internet_connection_checker/internet_connection_checker.dart';

/// 运行环境与 Flutter UI 目标平台的分类结果。
///
/// [isWeb] 与 [targetPlatform] 由调用方显式传入，因此 Web 分支可以在 VM 测试里
/// 覆盖：[kIsWeb] 是编译期常量，在 VM 恒为 `false`，直接断言 [PlatformInfo] 的
/// getter 永远执行不到 Web 分支。
///
/// Web 下 [targetPlatform] 仍是宿主浏览器的系统值（例如桌面 Linux），所以每个
/// 原生 OS 谓词都必须先排除 Web；否则 Web 会被误判成宿主系统对应的原生平台。
@immutable
class const PlatformTraits({
  /// 是否为 Web 运行环境，取值来自 [kIsWeb]。
  required final bool isWeb,

  /// Flutter UI 目标平台，取值来自 [defaultTargetPlatform]。
  required final TargetPlatform targetPlatform,
}) {
  /// 当前运行环境的分类结果。
  factory current() =>
      PlatformTraits(isWeb: kIsWeb, targetPlatform: defaultTargetPlatform);

  /// 是否为 Windows 原生平台。
  bool get isWindows => _isNativeOs(TargetPlatform.windows);

  /// 是否为 Linux 原生平台。
  bool get isLinux => _isNativeOs(TargetPlatform.linux);

  /// 是否为 macOS 原生平台。
  bool get isMacOS => _isNativeOs(TargetPlatform.macOS);

  /// 是否为 Android 原生平台。
  bool get isAndroid => _isNativeOs(TargetPlatform.android);

  /// 是否为 iOS 原生平台。
  bool get isIOS => _isNativeOs(TargetPlatform.iOS);

  /// 是否为桌面端原生平台（Windows、Linux、macOS）。
  bool get isDesktop => isWindows || isLinux || isMacOS;

  /// 是否为移动端原生平台（Android、iOS）。
  bool get isMobile => isAndroid || isIOS;

  /// 是否为桌面端原生平台或 Web 平台。
  bool get isDesktopOrWeb => isDesktop || isWeb;

  /// 未列出的目标平台（Fuchsia 与未来新增值）不属于任何分类，按「都不是」处理。
  bool _isNativeOs(TargetPlatform os) => !isWeb && targetPlatform == os;
}

/// 平台与网络环境工具类
///
/// App 层平台分类的唯一入口，按语义分三层，不要在业务代码里重新拼
/// [kIsWeb] 与 [defaultTargetPlatform]：
///
/// 1. 运行环境：[isWeb] 与非 Web。
/// 2. Flutter UI 目标平台：[TargetPlatform]，用于滚动、转场等 UI 适配。
/// 3. 原生 OS 分类：[isAndroid] 等谓词只在非 Web 环境成立。
///
/// 功能能力（通知、窗口管理）由各功能自己的适配器声明，不等同于平台名称。
/// 纯分类逻辑在 [PlatformTraits]，它把两个输入显式化以便测试 Web 分支。
abstract final class PlatformInfo() {
  /// 当前运行环境的分类结果。
  static PlatformTraits get traits => PlatformTraits.current();

  /// 是否为 Web 运行环境。
  static bool get isWeb => traits.isWeb;

  /// 是否为桌面端原生平台 (macOS, Windows, Linux)；Web 与移动端为 false。
  static bool get isDesktop => traits.isDesktop;

  /// 是否为桌面端原生平台或 Web 平台。
  static bool get isDesktopOrWeb => traits.isDesktopOrWeb;

  /// 是否为移动端原生平台 (Android, iOS)；Web 与桌面端为 false。
  static bool get isMobile => traits.isMobile;

  /// 是否为 Windows 原生平台；Web 下为 false。
  static bool get isWindows => traits.isWindows;

  /// 是否为 Linux 原生平台；Web 下为 false。
  static bool get isLinux => traits.isLinux;

  /// 是否为 macOS 原生平台；Web 下为 false。
  static bool get isMacOS => traits.isMacOS;

  /// 是否为 Android 原生平台；Web 下为 false。
  static bool get isAndroid => traits.isAndroid;

  /// 是否为 iOS 原生平台；Web 下为 false。
  static bool get isIOS => traits.isIOS;

  /// 获取当前首个视图的设备像素比率 (Device Pixel Ratio)
  static double get pixelRatio =>
      WidgetsBinding.instance.platformDispatcher.views.first.devicePixelRatio;

  /// 异步检测当前设备是否已联网
  static Future<bool> get isConnected async =>
      await InternetConnectionChecker.instance.hasConnection;

  /// 异步检测当前设备是否断网
  static Future<bool> get isDisconnected async => (await isConnected) == false;
}
