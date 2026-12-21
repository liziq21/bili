import 'package:material_ui/material_ui.dart';

import '../../design/design.dart';
import '../../l10n/localization_file/app_localizations.dart';
import '../../main.dart';
import '../../ui/common/loading_list_scaffold.dart';
import '../../ui/common/setting_tiles.dart';

/// 高级设置：低频但确实可用的维护动作。
///
/// 这里只放内存图片缓存的清理。弹幕设置不在应用设置里：它属于播放体验，
/// 完整入口只在播放器内的弹幕设置面板。没有磁盘缓存清理：仓库没有
/// `flutter_cache_manager` 依赖，能清的就只有内存里的解码图。
class const AdvancedSettingsScreen({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return LoadingListScaffold(
      title: l10n.settingsAdvanced,
      loading: false,
      children: [
        SettingActionTile(
          icon: AppIcons.deleteSweep,
          title: l10n.clearImageCache,
          subtitle: l10n.clearImageCacheSubtitle,
          onTap: () {
            // 先取 messenger：清缓存后列表会重建，发起调用的 context 可能
            // 已经不在树里。
            final messenger = ScaffoldMessenger.maybeOf(context);
            PaintingBinding.instance.imageCache
              ..clear()
              ..clearLiveImages();
            messenger?.showSnackBar(
              SnackBar(
                content: Text(l10n.imageCacheCleared),
                duration: $styles.snackBarDuration,
              ),
            );
          },
        ),
      ],
    );
  }
}
