import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:material_ui/material_ui.dart';

import '../../l10n/localization_file/app_localizations.dart';
import '../../main.dart';
import '../../ui/common/scroll_safe_center.dart';
import 'fallback_home_button.dart';

class const NotFoundScreen({
  super.key,
  required final String uri,
  required final String path,

  /// 由调用方从 [AppLocalizations] 取好后注入，页面自身不查 context，
  /// 这样直接 pump 本页的 golden / widget 测试无需装配 l10n delegate。
  required final AppLocalizations l10n,

  /// 主操作的落点，由路由层注入（见 [FallbackHomeButton]）。
  required final VoidCallback onGoHome,
}) extends StatelessWidget {
  static final RegExp _controlChars = RegExp(r'[\x00-\x1F\x7F]');

  /// Sanitizes raw URI input for the 404 UI: control characters and user-info
  /// are stripped, query parameter values are masked, and the fragment is
  /// dropped. Fragments carry tokens in OAuth redirects (`#access_token=...`)
  /// and user-info carries credentials, so neither may reach the screen even
  /// though [sanitizedRoutingPath] already omits them from the log line.
  static String sanitizeUriString(String input) {
    final sanitized = input.replaceAll(_controlChars, '').trim();
    final parsed = Uri.tryParse(sanitized);
    if (parsed == null) return sanitized;

    final maskedQueryParams = <String, String>{
      for (final key in parsed.queryParameters.keys) key: 'REDACTED',
    };
    // 空的 scheme / host 必须传 null：传空串会让 Uri 拼出 `///path`，
    // 而 [sanitizedRoutingPath] 直接喂进来的是只有 path 的 location。
    return Uri(
      scheme: parsed.scheme.isEmpty ? null : parsed.scheme,
      host: parsed.host.isEmpty ? null : parsed.host,
      path: parsed.path,
      queryParameters: maskedQueryParams.isEmpty ? null : maskedQueryParams,
    ).toString();
  }

  @override
  Widget build(BuildContext context) {
    final sanitizedUri = sanitizeUriString(uri);
    final sanitizedPath = path.replaceAll(_controlChars, '');
    return Scaffold(
      appBar: AppBar(title: Text(l10n.notFoundTitle)),
      body: ScrollSafeCenter(
        padding: EdgeInsets.all($styles.insets.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(l10n.notFoundBody, textAlign: TextAlign.center),
            // 诊断信息只留给 debug 构建：普通用户看不懂 Host / Scheme，
            // 排查时仍然需要原始地址。
            if (kDebugMode) ...[
              SizedBox(height: $styles.insets.md),
              Text(
                l10n.notFoundDiagnostics(sanitizedUri, sanitizedPath),
                textAlign: TextAlign.center,
                // 取 Theme 而不是 `$styles.colors`：本页可能由根级
                // errorBuilder 渲染，冷启动时 AppScaffold 尚未构建，`$styles`
                // 还是亮色初始值，暗色下诊断文字会不可读。
                style: $styles.text.bodySmall.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            SizedBox(height: $styles.insets.lg),
            FallbackHomeButton(l10n: l10n, onGoHome: onGoHome),
          ],
        ),
      ),
    );
  }
}
