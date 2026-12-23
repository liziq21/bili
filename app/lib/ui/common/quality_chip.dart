import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../design/design.dart';
import '../../main.dart';

/// 画质按钮外壳：显示当前清晰度，点击打开选择器。
///
/// 直播与点播的档位来源、切换流程和记忆方式不同，由调用方持有；这里只统一
/// Tooltip / Semantics / Material / InkWell 这层外观和无障碍语义，避免两处
/// 各写一遍后行为漂移。
class const QualityChip({
  super.key,
  required final String label,
  required final String currentLabel,
  required final bool isBusy,
  required final VoidCallback onOpen,

  /// 命中盒的最小高度；null 时命中盒等于药丸本身的高度。
  ///
  /// 药丸只有约 31dp 高，低于 48dp 触控目标。紧凑控制行把它撑到 48dp，
  /// 视觉尺寸不变，只是上下多出可点区域（#1216）。
  final double? minTapTargetHeight,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    // `excludeSemantics: true` drops the InkWell's tap action, so the same
    // callback has to be declared on the Semantics node as well.
    final openPicker = isBusy
        ? null
        : () {
            HapticFeedback.lightImpact();
            onOpen();
          };
    const borderRadius = BorderRadius.all(Radius.circular(12));
    final color = $styles.colors.scrim.withValues(alpha: 0.6);
    final pill = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      child: isBusy
          ? SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: $styles.colors.onScrim,
              ),
            )
          : Text(
              currentLabel,
              // 紧凑行里可用宽度不够时截断（完整标签仍在 tooltip 与语义节点里），
              // 不允许由长档位名把整行推出画面（#1216）。
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.ellipsis,
              style: $styles.text.bodySmall.copyWith(
                color: $styles.colors.onScrim,
              ),
            ),
    );
    final minHeight = minTapTargetHeight;

    // 截断后完整档位名只能在提示与读屏里拿到，两处用同一句话。
    final semanticsLabel = '$label $currentLabel';
    return Tooltip(
      message: semanticsLabel,
      child: Semantics(
        button: true,
        enabled: openPicker != null,
        label: semanticsLabel,
        onTap: openPicker,
        excludeSemantics: true,
        child: minHeight == null
            ? Material(
                color: color,
                shape: const RoundedRectangleBorder(borderRadius: borderRadius),
                child: InkWell(onTap: openPicker, child: pill),
              )
            : Material(
                type: MaterialType.transparency,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minWidth: minHeight,
                    minHeight: minHeight,
                  ),
                  child: InkWell(
                    onTap: openPicker,
                    customBorder: const RoundedRectangleBorder(
                      borderRadius: borderRadius,
                    ),
                    // 两个方向都按内容走：`Center` 会撑满可用空间，把药丸
                    // 居中到整段剩余宽度里（紧凑行里药丸与倍速之间会空出
                    // 50dp 以上），高度下限由外层 ConstrainedBox 保证。
                    child: Align(
                      widthFactor: 1,
                      heightFactor: 1,
                      child: Ink(
                        decoration: BoxDecoration(
                          color: color,
                          borderRadius: borderRadius,
                        ),
                        child: pill,
                      ),
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}

/// 画质选择器里的一档。
///
/// 选中态写进 [ListTile.selected]，读屏才能听出当前是哪一档；标题颜色钉回
/// 普通文本色，保持只有对勾高亮的既有视觉。切换流程由 [onSelected] 承担。
class const QualityOptionTile({
  super.key,
  required final String label,
  required final bool selected,
  required final VoidCallback onSelected,
  final String? subtitle,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) => ListTile(
    title: Text(label),
    subtitle: subtitle == null
        ? null
        : Text(
            subtitle!,
            style: $styles.text.bodySmall.copyWith(
              color: $styles.colors.onSurfaceVariant,
            ),
          ),
    selected: selected,
    selectedColor: $styles.colors.onSurface,
    trailing: selected
        ? Icon(AppIcons.check, color: $styles.colors.accentText)
        : null,
    onTap: () {
      HapticFeedback.selectionClick();
      onSelected();
    },
  );
}
