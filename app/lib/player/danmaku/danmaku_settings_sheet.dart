import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../datastore/preferences_data_source.dart';
import '../../l10n/localization_file/app_localizations.dart';
import '../../main.dart';
import 'danmaku_settings.dart';

/// 从播放器界面打开弹幕设置面板。
///
/// 弹幕配置属于播放体验，入口只在播放器里：视频控制行与直播控制行都调这里，
/// 不再有应用设置里的第二条路径。面板是模态的，关闭后回到原来的播放状态，
/// 不改变队列、播放位置与全屏状态。
Future<void> showDanmakuSettingsSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => const DanmakuSettingsSheet(),
  );
}

/// 播放器内的弹幕设置面板。
///
/// 滑块拖动过程中只更新面板内的数值，松手时才落盘，避免一次拖动写出几十次；
/// 落盘后浮层经偏好流重排，画面在松手时更新，不需要离开播放器。开关、密度
/// 档位与恢复默认是一次性选择，点击即落盘、即时生效。面板关闭时若仍有未落盘
/// 的数值（拖动中途被关掉），会补写一次，保证下次进入看到的是用户最后看到的
/// 值。
class const DanmakuSettingsSheet({super.key}) extends StatefulWidget {
  @override
  State<DanmakuSettingsSheet> createState() => _DanmakuSettingsSheetState();
}

class _DanmakuSettingsSheetState() extends State<DanmakuSettingsSheet> {
  DanmakuSettings _settings = const DanmakuSettings();
  DanmakuSettings _persisted = const DanmakuSettings();
  PreferencesDataSource? _preferences;
  bool _loading = true;
  bool _saveFailed = false;

  bool get _dirty => _settings != _persisted;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    // 拖动中途关闭面板（拖动手柄、点遮罩）不会触发 onChangeEnd，这里补写，
    // 否则面板里看到的预览值会丢。
    final preferences = _preferences;
    if (_dirty && preferences != null) {
      _settings.save(preferences).ignore();
    }
    super.dispose();
  }

  Future<void> _load() async {
    final preferences = context.read<PreferencesDataSource?>();
    if (preferences == null) {
      if (mounted) setState(() => _loading = false);
      return;
    }

    final settings = await DanmakuSettings.load(preferences);
    if (!mounted) return;
    setState(() {
      _preferences = preferences;
      _settings = settings;
      _persisted = settings;
      _loading = false;
    });
  }

  /// 只更新面板内的数值，不落盘；画面在松手落盘后更新。
  void _preview(DanmakuSettings settings) =>
      setState(() => _settings = settings);

  /// 更新预览并立即落盘。
  Future<void> _commit(DanmakuSettings settings) async {
    _preview(settings);
    final preferences = _preferences;
    if (preferences == null) return;
    try {
      await settings.save(preferences);
      if (!mounted) return;
      setState(() {
        _persisted = settings;
        _saveFailed = false;
      });
    } on Object {
      if (!mounted) return;
      // 失败提示画在面板里：SnackBar 交给底层页面的 Scaffold，会被模态面板
      // 与遮罩挡住，用户看不到。同时重新读一遍存储——画面跟着存储走，面板
      // 若继续显示没写进去的值，用户会以为已经生效；写入可能只成功了一部分，
      // 所以不能拿提交前的快照回填，要读实际落盘的结果。
      final stored = await DanmakuSettings.load(preferences);
      if (!mounted) return;
      setState(() {
        _settings = stored;
        _persisted = stored;
        _saveFailed = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * .85,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _SheetHeader(
              title: l10n?.danmakuSettingsTitle ?? 'Danmaku settings',
              restoreLabel: l10n?.danmakuRestoreDefaults ?? 'Restore defaults',
              onRestore: _loading
                  ? null
                  : () {
                      HapticFeedback.selectionClick();
                      unawaited(_commit(const DanmakuSettings()));
                    },
            ),
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 32),
                child: Center(child: CircularProgressIndicator()),
              )
            else
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  padding: EdgeInsets.only(
                    bottom:
                        $styles.insets.md +
                        MediaQuery.paddingOf(context).bottom,
                  ),
                  children: [
                    if (_saveFailed)
                      Padding(
                        padding: EdgeInsetsDirectional.only(
                          start: $styles.insets.md,
                          end: $styles.insets.md,
                          top: $styles.insets.sm,
                        ),
                        child: Semantics(
                          liveRegion: true,
                          child: Text(
                            l10n?.danmakuSettingsSaveFailed ??
                                'Could not save danmaku settings',
                            style: $styles.text.bodySmall.copyWith(
                              color: $styles.colors.errorText,
                            ),
                          ),
                        ),
                      ),
                    SwitchListTile(
                      title: Text(l10n?.showDanmaku ?? 'Show danmaku'),
                      value: _settings.enabled,
                      onChanged: (enabled) {
                        HapticFeedback.selectionClick();
                        unawaited(
                          _commit(_settings.copyWith(enabled: enabled)),
                        );
                      },
                    ),
                    _SliderSetting(
                      title: l10n?.fontSize ?? 'Font size',
                      value: _settings.fontSize,
                      min: 12,
                      max: 32,
                      divisions: 20,
                      valueLabel: '${_settings.fontSize.round()} px',
                      onChanged: (value) =>
                          _preview(_settings.copyWith(fontSize: value)),
                      onChangeEnd: (value) => unawaited(
                        _commit(_settings.copyWith(fontSize: value)),
                      ),
                    ),
                    _DensitySetting(
                      title: l10n?.danmakuDensity ?? 'Density',
                      value: _settings.density,
                      onChanged: (density) {
                        HapticFeedback.selectionClick();
                        unawaited(
                          _commit(_settings.copyWith(density: density)),
                        );
                      },
                    ),
                    _SliderSetting(
                      title:
                          l10n?.regularDanmakuDuration ??
                          'Scrolling danmaku duration',
                      value: _settings.regularDuration,
                      min: 4,
                      max: 16,
                      divisions: 12,
                      valueLabel:
                          l10n?.secondsValue(
                            _settings.regularDuration.toStringAsFixed(1),
                          ) ??
                          '',
                      onChanged: (value) =>
                          _preview(_settings.copyWith(regularDuration: value)),
                      onChangeEnd: (value) => unawaited(
                        _commit(_settings.copyWith(regularDuration: value)),
                      ),
                    ),
                    _SliderSetting(
                      title: l10n?.opacity ?? 'Opacity',
                      value: _settings.opacity,
                      min: .2,
                      max: 1,
                      divisions: 8,
                      valueLabel: '${(_settings.opacity * 100).round()}%',
                      onChanged: (value) =>
                          _preview(_settings.copyWith(opacity: value)),
                      onChangeEnd: (value) => unawaited(
                        _commit(_settings.copyWith(opacity: value)),
                      ),
                    ),
                    _SliderSetting(
                      title: l10n?.strokeRadius ?? 'Stroke radius',
                      value: _settings.outlineRadius,
                      min: 0,
                      max: 5,
                      divisions: 10,
                      valueLabel: _settings.outlineRadius.toStringAsFixed(1),
                      onChanged: (value) =>
                          _preview(_settings.copyWith(outlineRadius: value)),
                      onChangeEnd: (value) => unawaited(
                        _commit(_settings.copyWith(outlineRadius: value)),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class const _SheetHeader({
  required final String title,
  required final String restoreLabel,
  required final VoidCallback? onRestore,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsetsDirectional.only(
        start: $styles.insets.md,
        end: $styles.insets.sm,
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: $styles.text.bodyBold,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          TextButton(
            onPressed: onRestore,
            child: Text(restoreLabel, textAlign: TextAlign.end),
          ),
        ],
      ),
    );
  }
}

class const _DensitySetting({
  required final String title,
  required final DanmakuDensity value,
  required final ValueChanged<DanmakuDensity> onChanged,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    String label(DanmakuDensity density) => switch (density) {
      DanmakuDensity.sparse => l10n?.danmakuDensitySparse ?? 'Sparse',
      DanmakuDensity.standard => l10n?.danmakuDensityStandard ?? 'Standard',
      DanmakuDensity.dense => l10n?.danmakuDensityDense ?? 'Dense',
    };
    String hint(DanmakuDensity density) => switch (density) {
      DanmakuDensity.sparse =>
        l10n?.danmakuDensitySparseHint ?? 'Fewer lanes on screen, wider gaps',
      DanmakuDensity.standard =>
        l10n?.danmakuDensityStandardHint ?? 'Balanced lane count and spacing',
      DanmakuDensity.dense =>
        l10n?.danmakuDensityDenseHint ?? 'More lanes on screen, tighter gaps',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsetsDirectional.only(
            start: $styles.insets.md,
            end: $styles.insets.md,
            top: $styles.insets.sm,
          ),
          child: Text(title, style: $styles.text.body),
        ),
        Padding(
          padding: EdgeInsets.symmetric(
            horizontal: $styles.insets.md,
            vertical: $styles.insets.xs,
          ),
          child: SegmentedButton<DanmakuDensity>(
            showSelectedIcon: false,
            segments: [
              for (final density in DanmakuDensity.values)
                ButtonSegment(value: density, label: Text(label(density))),
            ],
            selected: {value},
            onSelectionChanged: (selection) => onChanged(selection.single),
          ),
        ),
        // 档位名本身看不出差别，用一行说明当前档位实际改变了什么。
        Padding(
          padding: EdgeInsetsDirectional.only(
            start: $styles.insets.md,
            end: $styles.insets.md,
            top: $styles.insets.xxs,
          ),
          child: Text(
            hint(value),
            style: $styles.text.bodySmall.copyWith(
              color: $styles.colors.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }
}

class const _SliderSetting({
  required final String title,
  required final double value,
  required final double min,
  required final double max,
  required final int divisions,
  required final String valueLabel,
  required final ValueChanged<double> onChanged,
  required final ValueChanged<double> onChangeEnd,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: '$title: $valueLabel',
      child: ListTile(
        // The merged slider node already carries the title and current value.
        // Exclude the visible copies so a screen reader announces the setting
        // once, together with its increase/decrease actions.
        title: ExcludeSemantics(child: Text(title)),
        subtitle: MergeSemantics(
          child: Semantics(
            label: title,
            child: Slider(
              value: value.clamp(min, max).toDouble(),
              min: min,
              max: max,
              divisions: divisions,
              semanticFormatterCallback: (double _) => valueLabel,
              onChanged: onChanged,
              onChangeEnd: onChangeEnd,
            ),
          ),
        ),
        trailing: ExcludeSemantics(
          child: Text(
            valueLabel,
            style: $styles.text.bodySmall.copyWith(
              color: $styles.colors.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
}
