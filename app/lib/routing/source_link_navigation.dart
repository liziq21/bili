import 'package:data/data.dart';
import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_scaffold.dart';
import '../l10n/localization_file/app_localizations.dart';
import '../providers/media_sources_provider.dart';
import 'router.dart';

final _log = Logger('SourceLinkNavigation');

/// 打开一个用户提供链接的结果。
enum LinkOpenResult() {
  /// 已在应用内导航到来源的内容页。
  inApp,

  /// 已交给系统外部浏览器。
  external,

  /// 非法链接或跨来源歧义，没有导航。
  rejected,

  /// 外部浏览器拉起失败。
  failed,
}

/// 链接被拒绝的原因。
enum SourceLinkRejection() {
  /// 无法解析成 URI，或缺少 host。
  invalidUri,

  /// 不是 HTTP(S)，或带 user-info。
  unsupportedScheme,

  /// 多个来源都认领同一链接，且当前来源不能消歧。
  ambiguous,
}

/// 链接的解析结果。
sealed class const SourceLinkDecision();

/// 站内导航：来源由静态注册该 resolver 的 definition 决定。
final class const InAppSourceLinkDecision({
  required final String sourceId,
  required final SourceLinkTarget target,
}) extends SourceLinkDecision;

/// 交给系统浏览器打开。
final class const ExternalSourceLinkDecision(final Uri uri)
    extends SourceLinkDecision;

/// 不导航，由调用方提示用户。
final class const RejectedSourceLinkDecision(final SourceLinkRejection reason)
    extends SourceLinkDecision;

/// 用静态注册的 resolver 把链接解析成导航决策。
///
/// 只做纯计算：不创建来源实例、不发网络请求。多个来源都认领同一链接时，
/// 只有当前来源是其中之一才采用它，否则拒绝而不是按注册顺序随机选中。
@immutable
class const SourceLinkRouter(final MediaSourceCatalog catalog) {
  SourceLinkDecision resolve(String rawLink, {String? currentSourceId}) {
    final uri = Uri.tryParse(rawLink.trim());
    if (uri == null || uri.scheme.isEmpty) {
      return const RejectedSourceLinkDecision(SourceLinkRejection.invalidUri);
    }
    if ((uri.scheme != 'http' && uri.scheme != 'https') ||
        uri.userInfo.isNotEmpty) {
      return const RejectedSourceLinkDecision(
        SourceLinkRejection.unsupportedScheme,
      );
    }
    if (uri.host.isEmpty) {
      return const RejectedSourceLinkDecision(SourceLinkRejection.invalidUri);
    }

    final matches = <({String sourceId, SourceLinkTarget target})>[];
    for (final definition in catalog.definitions) {
      final resolver = definition.linkResolver;
      if (resolver == null) continue;
      try {
        final target = resolver.resolve(uri);
        if (target != null && target.id.trim().isNotEmpty) {
          matches.add((sourceId: definition.id, target: target));
        }
      } on Object catch (error) {
        // 一个来源的解析失败不能阻断其他来源。日志只记来源 ID 与错误类型：
        // 链接本身可能带敏感查询参数，异常消息也可能把原始 URL 拼进去。
        _log.warning(
          'Link resolver failed for source ${definition.id} '
          '(${error.runtimeType})',
        );
      }
    }

    if (matches.isEmpty) return ExternalSourceLinkDecision(uri);
    if (matches.length == 1) return _inApp(matches.single);

    final preferred = currentSourceId == null
        ? null
        : normalizeMediaSourceId(currentSourceId);
    final preferredMatches = matches
        .where((match) => match.sourceId == preferred)
        .toList();
    if (preferredMatches.length == 1) return _inApp(preferredMatches.single);

    _log.warning(
      'Ambiguous link claimed by ${matches.map((match) => match.sourceId).join(', ')}',
    );
    return const RejectedSourceLinkDecision(SourceLinkRejection.ambiguous);
  }

  static InAppSourceLinkDecision _inApp(
    ({String sourceId, SourceLinkTarget target}) match,
  ) => InAppSourceLinkDecision(sourceId: match.sourceId, target: match.target);
}

/// 系统外部浏览器的抽象。
///
/// 测试注入自己的实现，避免调用真实平台插件。
abstract interface class ExternalLinkLauncher() {
  /// 是否成功拉起。实现不抛异常，失败一律返回 `false`。
  Future<bool> openExternal(Uri uri);
}

/// `url_launcher` 实现：总是交给外部浏览器，不在应用内嵌 WebView。
///
/// [open] 默认是 `launchUrl`，测试注入自己的实现来覆盖 `PlatformException`
/// 与其他异常，不必拉起真实平台插件。
final class const UrlLauncherExternalLinkLauncher({
  final Future<bool> Function(Uri uri, {LaunchMode mode}) open = launchUrl,
}) implements ExternalLinkLauncher {
  @override
  Future<bool> openExternal(Uri uri) async {
    try {
      return await open(uri, mode: LaunchMode.externalApplication);
    } on Object {
      return false;
    }
  }
}

/// 应用内打开链接的统一入口。
extension BuildContextSourceLinks on BuildContext {
  /// 打开 [rawLink]。
  ///
  /// - 来源 resolver 命中：用注册项绑定的来源 ID 走现有类型化路由。
  /// - 合法 HTTP(S) 未命中：以 [LaunchMode.externalApplication] 交给系统浏览器。
  /// - 非法输入或歧义：不导航，提示用户。
  ///
  /// [currentSourceId] 是当前页面的来源提示，只在多个来源都认领同一链接时
  /// 用于消歧，不是硬限制。
  Future<LinkOpenResult> openSourceLink(
    String rawLink, {
    String? currentSourceId,
  }) async {
    final decision = SourceLinkRouter(read<MediaSourceCatalog>())
        .resolve(rawLink, currentSourceId: currentSourceId);
    // 删除类操作会让发起调用的 context 退出树，messenger 必须在第一个
    // await 之前取好。
    final messenger = ScaffoldMessenger.maybeOf(this);
    final l10n = AppLocalizations.of(this);

    switch (decision) {
      case InAppSourceLinkDecision(:final sourceId, :final target):
        _openInApp(target, sourceId: sourceId);
        return LinkOpenResult.inApp;
      case ExternalSourceLinkDecision(:final uri):
        final opened = await read<ExternalLinkLauncher>().openExternal(uri);
        if (opened) return LinkOpenResult.external;
        // 拉起是异步的：等待期间整棵树可能已销毁（例如会话回到加载态），
        // 向已销毁的 messenger 发提示会抛错，盖住「打不开链接」这个真实结果。
        if (messenger == null || !messenger.mounted) {
          return LinkOpenResult.failed;
        }
        _showMessage(
          messenger,
          l10n?.linkOpenFailed ?? 'Couldn\'t open the link',
        );
        return LinkOpenResult.failed;
      case RejectedSourceLinkDecision():
        _showMessage(
          messenger,
          l10n?.linkInvalid ?? 'This link can\'t be opened',
        );
        return LinkOpenResult.rejected;
    }
  }

  void _openInApp(SourceLinkTarget target, {required String sourceId}) {
    switch (target) {
      case VideoLinkTarget(:final id, :final pageIndex, :final startAtSeconds):
        navigateToVideo(
          id,
          source: sourceId,
          pageIndex: pageIndex,
          startAtSeconds: startAtSeconds,
        );
      case CreatorLinkTarget(:final id):
        navigateToSpace(id, source: sourceId);
      case LiveRoomLinkTarget(:final id):
        navigateToLive(id, source: sourceId);
      case PlaylistLinkTarget(:final id):
        navigateToPlaylist(id, source: sourceId);
    }
  }

  void _showMessage(ScaffoldMessengerState? messenger, String message) {
    messenger?.showSnackBar(
      SnackBar(content: Text(message), duration: $styles.snackBarDuration),
    );
  }
}
