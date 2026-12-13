import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:model/model.dart';

import '../../datastore/preferences_data_source.dart';
import '../../l10n/localization_file/app_localizations.dart';
import '../../ui/common/loading_list_scaffold.dart';
import '../../domain/app_settings.dart';
import '../../ui/common/setting_tiles.dart';

/// 字体缩放可选档位（系统字号的倍率）。
const List<double> kFontScaleOptions = [0.85, 1.0, 1.15, 1.3];

class const AppearanceSettingsScreen({super.key}) extends StatefulWidget {
  @override
  State<AppearanceSettingsScreen> createState() =>
      _AppearanceSettingsScreenState();
}

class _AppearanceSettingsScreenState() extends State<AppearanceSettingsScreen> {
  ThemeConfig _themeConfig = ThemeConfig.followSystem;
  double _fontScale = 1.0;
  PreferencesDataSource? _preferences;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final preferences = context.read<PreferencesDataSource?>();
    if (preferences == null) {
      if (mounted) setState(() => _loading = false);
      return;
    }

    final themeConfigJson = await readSetting(
      preferences,
      PreferencesKey.themeConfig,
      'FOLLOW_SYSTEM',
    );
    final fontScale = await readSetting(
      preferences,
      PreferencesKey.fontScale,
      1.0,
    );
    if (!mounted) return;
    setState(() {
      _preferences = preferences;
      _themeConfig = ThemeConfig.fromJson(themeConfigJson);
      _fontScale = fontScale;
      _loading = false;
    });
  }

  Future<void> _updateTheme(ThemeConfig config) async {
    setState(() => _themeConfig = config);
    final preferences = _preferences;
    if (preferences != null) {
      await preferences.set(PreferencesKey.themeConfig, config.toJson());
    }
  }

  Future<void> _updateFontScale(double scale) async {
    setState(() => _fontScale = scale);
    final preferences = _preferences;
    if (preferences != null) {
      await preferences.set(PreferencesKey.fontScale, scale);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return LoadingListScaffold(
      title: l10n.settingsAppearance,
      loading: _loading,
      children: [
        SettingValueTile(
          title: l10n.appearanceTheme,
          subtitle: l10n.appearanceThemeSubtitle,
          value: _themeLabel(l10n),
          onTap: () => _showThemePicker(context),
        ),
        SettingValueTile(
          title: l10n.appearanceFontSize,
          subtitle: l10n.appearanceFontSizeSubtitle,
          value: _fontScaleLabel(l10n),
          onTap: () => _showFontScalePicker(context),
        ),
      ],
    );
  }

  String _themeLabel(AppLocalizations l10n) => switch (_themeConfig) {
    .followSystem => l10n.appearanceThemeSystem,
    .light => l10n.appearanceThemeLight,
    .dark => l10n.appearanceThemeDark,
  };

  String _fontScaleLabel(AppLocalizations l10n) => switch (_fontScale) {
    0.85 => l10n.appearanceFontSizeSmall,
    1.0 => l10n.appearanceFontSizeStandard,
    1.15 => l10n.appearanceFontSizeLarge,
    1.3 => l10n.appearanceFontSizeXLarge,
    _ => '${_fontScale}x',
  };

  void _showThemePicker(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    unawaited(
      showSettingPicker<ThemeConfig>(
        context: context,
        title: l10n.appearanceTheme,
        selected: _themeConfig,
        choices: [
          for (final config in ThemeConfig.values)
            SettingPickerChoice(config, switch (config) {
              .followSystem => l10n.appearanceThemeSystem,
              .light => l10n.appearanceThemeLight,
              .dark => l10n.appearanceThemeDark,
            }),
        ],
        onSelected: (config) => unawaited(_updateTheme(config)),
      ),
    );
  }

  void _showFontScalePicker(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    unawaited(
      showSettingPicker<double>(
        context: context,
        title: l10n.appearanceFontSize,
        selected: _fontScale,
        choices: [
          for (final scale in kFontScaleOptions)
            SettingPickerChoice(scale, switch (scale) {
              0.85 => l10n.appearanceFontSizeSmall,
              1.0 => l10n.appearanceFontSizeStandard,
              1.15 => l10n.appearanceFontSizeLarge,
              1.3 => l10n.appearanceFontSizeXLarge,
              _ => '${scale}x',
            }),
        ],
        onSelected: (scale) => unawaited(_updateFontScale(scale)),
      ),
    );
  }
}
