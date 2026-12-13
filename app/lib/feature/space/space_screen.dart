import 'dart:async';

import 'package:data/data.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';
import 'package:model/model.dart';

import '../../data/repository/creator_profile_repository.dart';
import '../../data/repository/local_library_repository.dart';
import '../../datastore/preferences_data_source.dart';
import '../../design/design.dart';
import '../../l10n/localization_file/app_localizations.dart';
import '../../main.dart';
import '../../routing/navigation_callbacks.dart';
import '../../ui/common/rate_limit_retry.dart';
import '../../domain/app_settings.dart';
import 'widgets/channel_states.dart';
import 'widgets/space_content.dart';

class const SpaceScreen({
  super.key,
  final VoidCallback? onBackClick,
  final VideoNavCallback? onVideo,
  final PlaylistNavCallback? onPlaylist,
  required final String mid,
}) extends StatefulWidget {
  @override
  State<SpaceScreen> createState() => _SpaceScreenState();
}

class _SpaceScreenState() extends State<SpaceScreen> {
  final _log = Logger('SpaceScreen');
  CreatorProfileRepository? _repository;
  Future<Result<CreatorProfile, Exception>>? _profileFuture;
  ChannelTabSettings _tabSettings = const ChannelTabSettings();
  bool _tabSettingsReady = false;
  bool _tabSettingsRequested = false;
  LocalLibraryRepository? _localLibrary;
  String? _sourceId;
  bool _isSubscribed = false;
  bool _subscriptionReady = false;
  bool _subscriptionRequested = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final repository = context.read<CreatorProfileRepository?>();
    if (_profileFuture == null || !identical(repository, _repository)) {
      _repository = repository;
      _profileFuture = _loadProfile();
    }

    _localLibrary ??= context.read<LocalLibraryRepository?>();
    _sourceId ??= context.read<MediaSource?>()?.id;

    if (!_tabSettingsRequested) {
      _tabSettingsRequested = true;
      _loadTabSettings();
    }

    if (!_subscriptionRequested) {
      _subscriptionRequested = true;
      unawaited(_loadSubscription());
    }
  }

  Future<void> _loadSubscription() async {
    final repository = _localLibrary;
    final sourceId = _sourceId;
    if (repository == null || sourceId == null) return;

    final requestedMid = widget.mid;
    try {
      final subscribed = await repository.isSubscribed(sourceId, requestedMid);
      if (!mounted || widget.mid != requestedMid) return;
      setState(() {
        _isSubscribed = subscribed;
        _subscriptionReady = true;
      });
    } on Exception {
      if (!mounted || widget.mid != requestedMid) return;
      setState(() => _subscriptionReady = false);
    }
  }

  Future<void> _toggleSubscription(CreatorProfile profile) async {
    final repository = _localLibrary;
    final sourceId = _sourceId;
    if (repository == null || sourceId == null) return;

    final requestedMid = widget.mid;
    final target = !_isSubscribed;
    setState(() => _isSubscribed = target);

    try {
      await repository.setSubscription(
        sourceId: sourceId,
        creator: profile,
        subscribed: target,
      );
    } on Exception catch (error, stackTrace) {
      _log.warning('Failed to toggle subscription', error, stackTrace);
      if (!mounted) return;
      if (widget.mid == requestedMid) {
        setState(() => _isSubscribed = !target);
      }
      final l10n = AppLocalizations.of(context)!;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(l10n.operationFailedRetry)));
    }
  }

  Future<void> _loadTabSettings() async {
    final preferences = context.read<PreferencesDataSource?>();
    if (preferences == null) {
      if (mounted) setState(() => _tabSettingsReady = true);
      return;
    }

    final settings = await ChannelTabSettings.load(preferences);
    if (!mounted) return;
    setState(() {
      _tabSettings = settings;
      _tabSettingsReady = true;
    });
  }

  @override
  void didUpdateWidget(covariant SpaceScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.mid == widget.mid) return;
    _profileFuture = _loadProfile();
    _isSubscribed = false;
    _subscriptionReady = false;
    unawaited(_loadSubscription());
  }

  Future<Result<CreatorProfile, Exception>> _loadProfile() async {
    final repository = _repository;
    if (repository == null) {
      return Result.error(Exception('Creator profile source unavailable'));
    }
    final result = await repository.getProfile(widget.mid);
    if (result is Success) {
      // 成功后清零该 UP 主的冷却：之后的首次拒绝应从头开始，而不是沿用上一轮。
      resetRateLimitCooldown('space.profile.${widget.mid}');
    }
    return result;
  }

  void _retry() {
    setState(() {
      _profileFuture = _loadProfile();
    });
  }

  @override
  Widget build(BuildContext context) {
    // Keep the route subtree subscribed to brightness changes because `$styles`
    // is a mutable singleton refreshed by AppScaffold.
    final colorScheme = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final toggleSubscription = _localLibrary != null && _sourceId != null
        ? _toggleSubscription
        : null;

    return Scaffold(
      appBar: AppBar(
        leading: widget.onBackClick == null
            ? null
            : IconButton(
                onPressed: () {
                  HapticFeedback.lightImpact();
                  widget.onBackClick?.call();
                },
                tooltip: l10n.back,
                icon: const Icon(AppIcons.back),
              ),
        title: Text(l10n.creatorTab),
      ),
      body: !_tabSettingsReady
          ? Center(
              child: CircularProgressIndicator(
                color: $styles.colors.accentFill,
              ),
            )
          : FutureBuilder<Result<CreatorProfile, Exception>>(
              future: _profileFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return Center(
                    child: CircularProgressIndicator(
                      color: $styles.colors.accentFill,
                    ),
                  );
                }

                if (snapshot.hasError || snapshot.data == null) {
                  return ProfileLoadError(
                    onRetry: _retry,
                    error: snapshot.error,
                    scope: 'space.profile.${widget.mid}',
                  );
                }

                return switch (snapshot.data!) {
                  Success(:final success) => SpaceContent(
                    profile: success,
                    mid: widget.mid,
                    sourceId: _sourceId,
                    colorScheme: colorScheme,
                    onVideo: widget.onVideo,
                    onPlaylist: widget.onPlaylist,
                    tabSettings: _tabSettings,
                    isSubscribed: _subscriptionReady ? _isSubscribed : null,
                    onToggleSubscribe: toggleSubscription,
                  ),
                  Error(:final error) => ProfileLoadError(
                    onRetry: _retry,
                    error: error,
                    scope: 'space.profile.${widget.mid}',
                  ),
                };
              },
            ),
    );
  }
}
