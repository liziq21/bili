import 'localization_file/app_localizations.dart';

/// Labels a creator's audience count with the term the source platform uses.
///
/// YouTube reports `subscribers`; Bilibili reports followers (关注). Sharing one
/// key made YouTube channel cards say "followers" next to a "Subscribe" button.
String subscribersCountLabel(
  AppLocalizations l10n,
  String count, {
  required String? sourceId,
}) => sourceId?.trim().toLowerCase() == 'youtube'
    ? l10n.youtubeSubscribersCount(count)
    : l10n.subscribersCount(count);
