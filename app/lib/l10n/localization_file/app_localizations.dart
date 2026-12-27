import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_zh.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'localization_file/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        ...GlobalMaterialLocalizations.delegates,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('zh'),
  ];

  /// Search result category - all results
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get searchResultTypeAll;

  /// Search result category - videos
  ///
  /// In en, this message translates to:
  /// **'Video'**
  String get searchResultTypeVideo;

  /// Search result category - channels
  ///
  /// In en, this message translates to:
  /// **'Channels'**
  String get searchResultTypeChannel;

  /// Search result category - live rooms
  ///
  /// In en, this message translates to:
  /// **'Live'**
  String get searchResultTypeLive;

  /// Search result category - playlists
  ///
  /// In en, this message translates to:
  /// **'Playlists'**
  String get searchResultTypePlaylist;

  /// Home app bar - settings entry tooltip
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get navSettings;

  /// 404 screen app bar title
  ///
  /// In en, this message translates to:
  /// **'Page Not Found'**
  String get notFoundTitle;

  /// 404 screen body for an unroutable link. User-facing next step only: raw URI diagnostics live in notFoundDiagnostics and are shown in debug builds.
  ///
  /// In en, this message translates to:
  /// **'This link does not open in the app. Check the address, or go back home and keep browsing.'**
  String get notFoundBody;

  /// 404 screen diagnostic block, debug builds only; both values are sanitized before display
  ///
  /// In en, this message translates to:
  /// **'Requested: {uri}\nPath: {path}'**
  String notFoundDiagnostics(String uri, String path);

  /// Primary action on the not-found and source-unavailable fallback screens; navigates to the home tab
  ///
  /// In en, this message translates to:
  /// **'Go home'**
  String get backToHome;

  /// Settings screen title
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settingsTitle;

  /// Settings index group - playback and appearance sections
  ///
  /// In en, this message translates to:
  /// **'Playback & appearance'**
  String get settingsGroupPlayback;

  /// Settings index group - library and notification sections
  ///
  /// In en, this message translates to:
  /// **'Library & notifications'**
  String get settingsGroupLibrary;

  /// Settings index group - discovery and channel sections
  ///
  /// In en, this message translates to:
  /// **'Discovery & channel'**
  String get settingsGroupDiscovery;

  /// Settings index group - miscellaneous sections
  ///
  /// In en, this message translates to:
  /// **'More'**
  String get settingsGroupOther;

  /// Settings group and subpage title - player
  ///
  /// In en, this message translates to:
  /// **'Player'**
  String get settingsPlayer;

  /// Player setting - default video quality
  ///
  /// In en, this message translates to:
  /// **'Default video quality'**
  String get playerDefaultQuality;

  /// Subtitle for the default video quality setting
  ///
  /// In en, this message translates to:
  /// **'Preferred quality when opening the player'**
  String get playerDefaultQualitySubtitle;

  /// Player setting - default playback speed
  ///
  /// In en, this message translates to:
  /// **'Default playback speed'**
  String get playerDefaultSpeed;

  /// Subtitle for the default playback speed setting
  ///
  /// In en, this message translates to:
  /// **'Preferred playback speed when opening the player'**
  String get playerDefaultSpeedSubtitle;

  /// Heading for player gesture settings
  ///
  /// In en, this message translates to:
  /// **'Playback gestures'**
  String get playerGestures;

  /// Toggle for seeking with player gestures
  ///
  /// In en, this message translates to:
  /// **'Swipe and double-tap to seek'**
  String get playerGestureSeek;

  /// Subtitle for the player seek gesture toggle
  ///
  /// In en, this message translates to:
  /// **'Swipe or double-tap the video to change position'**
  String get playerGestureSeekSubtitle;

  /// Toggle for changing volume with vertical gestures
  ///
  /// In en, this message translates to:
  /// **'Swipe to adjust volume'**
  String get playerGestureVolume;

  /// Subtitle for the player volume gesture toggle
  ///
  /// In en, this message translates to:
  /// **'Swipe up and down on the right side of the video to adjust volume'**
  String get playerGestureVolumeSubtitle;

  /// Toggle for changing brightness with vertical gestures
  ///
  /// In en, this message translates to:
  /// **'Swipe to adjust brightness'**
  String get playerGestureBrightness;

  /// Subtitle for the player brightness gesture toggle
  ///
  /// In en, this message translates to:
  /// **'Swipe up and down on the left side of the video to adjust brightness'**
  String get playerGestureBrightnessSubtitle;

  /// Toggle for temporary long-press playback boost
  ///
  /// In en, this message translates to:
  /// **'Hold to temporarily speed up'**
  String get playerGestureBoost;

  /// Subtitle for the player boost gesture toggle
  ///
  /// In en, this message translates to:
  /// **'Hold the video to temporarily switch to 2x speed'**
  String get playerGestureBoostSubtitle;

  /// Player setting - default sleep timer duration
  ///
  /// In en, this message translates to:
  /// **'Default sleep timer'**
  String get playerSleepTimerDefault;

  /// Subtitle for the default sleep timer setting
  ///
  /// In en, this message translates to:
  /// **'Start a countdown automatically when opening the player; disabled means no automatic timer'**
  String get playerSleepTimerDefaultSubtitle;

  /// Value meaning that the default sleep timer is disabled
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get playerSleepTimerOff;

  /// Player setting - default sleep timer end action
  ///
  /// In en, this message translates to:
  /// **'When the sleep timer ends'**
  String get playerSleepTimerAction;

  /// Subtitle for the default sleep timer end action setting
  ///
  /// In en, this message translates to:
  /// **'Pause immediately, finish the current video, or close the player when the timer ends'**
  String get playerSleepTimerActionSubtitle;

  /// Automatic player quality selection
  ///
  /// In en, this message translates to:
  /// **'Auto'**
  String get playerQualityAuto;

  /// Video quality height shown in player settings
  ///
  /// In en, this message translates to:
  /// **'{p1}P'**
  String playerQualityHeight(String p1);

  /// Settings group and subpage title - watch history
  ///
  /// In en, this message translates to:
  /// **'History'**
  String get settingsHistory;

  /// Toggle for recording watched videos in local history
  ///
  /// In en, this message translates to:
  /// **'Save watch history'**
  String get historyRecording;

  /// Subtitle for the watch history recording toggle
  ///
  /// In en, this message translates to:
  /// **'Keep watched videos in the local history'**
  String get historyRecordingSubtitle;

  /// Toggle for restoring the last saved video position
  ///
  /// In en, this message translates to:
  /// **'Resume playback'**
  String get historyResumePlayback;

  /// Subtitle for the resume playback toggle
  ///
  /// In en, this message translates to:
  /// **'Continue videos from the last saved position'**
  String get historyResumePlaybackSubtitle;

  /// Settings group and subpage title - local library
  ///
  /// In en, this message translates to:
  /// **'Library'**
  String get settingsLibrary;

  /// Setting for how long to keep search history
  ///
  /// In en, this message translates to:
  /// **'Search history retention'**
  String get librarySearchHistoryRetention;

  /// Subtitle for search history retention setting
  ///
  /// In en, this message translates to:
  /// **'Delete searches older than the selected period'**
  String get librarySearchHistoryRetentionSubtitle;

  /// Retention option - 7 days
  ///
  /// In en, this message translates to:
  /// **'7 days'**
  String get librarySearchHistoryRetention7Days;

  /// Retention option - 30 days
  ///
  /// In en, this message translates to:
  /// **'30 days'**
  String get librarySearchHistoryRetention30Days;

  /// Retention option - 90 days
  ///
  /// In en, this message translates to:
  /// **'90 days'**
  String get librarySearchHistoryRetention90Days;

  /// Retention option - keep forever
  ///
  /// In en, this message translates to:
  /// **'Forever'**
  String get librarySearchHistoryRetentionForever;

  /// Settings - action that drops decoded images from memory
  ///
  /// In en, this message translates to:
  /// **'Clear image cache'**
  String get clearImageCache;

  /// Settings - subtitle explaining what clearing the image cache does
  ///
  /// In en, this message translates to:
  /// **'Frees decoded images held in memory; covers reload when shown again'**
  String get clearImageCacheSubtitle;

  /// SnackBar - confirmation that the image cache was cleared
  ///
  /// In en, this message translates to:
  /// **'Image cache cleared'**
  String get imageCacheCleared;

  /// Settings group and subpage title - advanced options
  ///
  /// In en, this message translates to:
  /// **'Advanced'**
  String get settingsAdvanced;

  /// Settings section - visual customization
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get settingsAppearance;

  /// Follow system theme
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get appearanceThemeSystem;

  /// Light theme
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get appearanceThemeLight;

  /// Dark theme
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get appearanceThemeDark;

  /// Appearance settings placeholder entry for theme
  ///
  /// In en, this message translates to:
  /// **'Theme'**
  String get appearanceTheme;

  /// Subtitle for theme setting
  ///
  /// In en, this message translates to:
  /// **'Theme mode for the app'**
  String get appearanceThemeSubtitle;

  /// Font size setting label
  ///
  /// In en, this message translates to:
  /// **'Font Size'**
  String get appearanceFontSize;

  /// Subtitle for font size setting
  ///
  /// In en, this message translates to:
  /// **'Adjust text size relative to the system setting'**
  String get appearanceFontSizeSubtitle;

  /// Font size option: Small
  ///
  /// In en, this message translates to:
  /// **'Small'**
  String get appearanceFontSizeSmall;

  /// Font size option: Standard
  ///
  /// In en, this message translates to:
  /// **'Standard'**
  String get appearanceFontSizeStandard;

  /// Font size option: Large
  ///
  /// In en, this message translates to:
  /// **'Large'**
  String get appearanceFontSizeLarge;

  /// Font size option: X-Large
  ///
  /// In en, this message translates to:
  /// **'X-Large'**
  String get appearanceFontSizeXLarge;

  /// Dialog button - cancel action
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get dialogCancel;

  /// Action button - select all items
  ///
  /// In en, this message translates to:
  /// **'Select All'**
  String get actionSelectAll;

  /// Action button - deselect all
  ///
  /// In en, this message translates to:
  /// **'Deselect'**
  String get actionDeselect;

  /// Selection count indicator
  ///
  /// In en, this message translates to:
  /// **'{count} selected'**
  String selectionSelected(int count);

  /// Sleep timer picker title
  ///
  /// In en, this message translates to:
  /// **'Sleep timer'**
  String get sleepTimerTitle;

  /// Sleep timer entry in the player overflow menu: title plus the current timer state
  ///
  /// In en, this message translates to:
  /// **'{title} · {label}'**
  String sleepTimerMenuLabel(String label, String title);

  /// Sleep timer group heading for pausing as soon as the countdown ends
  ///
  /// In en, this message translates to:
  /// **'Pause now'**
  String get sleepTimerActionNowLabel;

  /// Sleep timer group heading for stopping after the current item finishes
  ///
  /// In en, this message translates to:
  /// **'After current video'**
  String get sleepTimerAfterCurrentTitle;

  /// Video info - action that copies the creator page link
  ///
  /// In en, this message translates to:
  /// **'Copy creator page link'**
  String get copyCreatorLink;

  /// Snackbar - content copied
  ///
  /// In en, this message translates to:
  /// **'Copied to clipboard'**
  String get trackCopiedToClipboard;

  /// Snackbar when copying a video or creator link to the clipboard fails
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t copy the link. Try again.'**
  String get copyLinkFailed;

  /// Snackbar when the system browser could not open a link
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t open the link. Try again.'**
  String get linkOpenFailed;

  /// Snackbar when a link is malformed, non-HTTP(S) or claimed by several sources
  ///
  /// In en, this message translates to:
  /// **'This link can\'t be opened.'**
  String get linkInvalid;

  /// Video info - action that opens the creator page link
  ///
  /// In en, this message translates to:
  /// **'Open creator page'**
  String get openCreatorProfile;

  /// Settings entry label and settings page title
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settings;

  /// Home recommendations section - empty state; {p1} is the source name
  ///
  /// In en, this message translates to:
  /// **'No recommendations available from {p1}'**
  String sourceNoRecommendations(String p1);

  /// Home - empty state when the selected source provides no home feed
  ///
  /// In en, this message translates to:
  /// **'This source doesn\'t provide a home feed'**
  String get sourceNoHomeFeed;

  /// Home - empty state when every configured tab of the source is hidden
  ///
  /// In en, this message translates to:
  /// **'All tabs are hidden'**
  String get homeAllTabsHidden;

  /// Home - hint under the all-tabs-hidden empty state, pointing at Settings → Discovery
  ///
  /// In en, this message translates to:
  /// **'Turn tabs back on in Settings, under Discovery'**
  String get homeAllTabsHiddenHint;

  /// Home - button in the all-tabs-hidden empty state that opens Settings → Discovery
  ///
  /// In en, this message translates to:
  /// **'Open Discovery settings'**
  String get homeAllTabsHiddenAction;

  /// Home feed section - error state; {p1} is the section title
  ///
  /// In en, this message translates to:
  /// **'Failed to load {p1}'**
  String sectionLoadFailed(String p1);

  /// Home feed - hint shown under a failed section
  ///
  /// In en, this message translates to:
  /// **'Check your network connection and try again'**
  String get checkNetworkRetry;

  /// Home feed section - empty state; {p1} is the section title
  ///
  /// In en, this message translates to:
  /// **'No content in {p1}'**
  String sectionEmpty(String p1);

  /// Generic retry action used by error states and player overlays
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get retry;

  /// Home app bar - tooltip of the source picker button
  ///
  /// In en, this message translates to:
  /// **'Switch source'**
  String get switchDataSource;

  /// Home app bar - tooltip of the source picker when a video source can be switched
  ///
  /// In en, this message translates to:
  /// **'Switch video and media source'**
  String get switchVideoMediaSource;

  /// Live card and search result - fallback name when the streamer is unknown
  ///
  /// In en, this message translates to:
  /// **'Unknown streamer'**
  String get unknownStreamer;

  /// Library rows - fallback name when the catalog no longer contains the source ID
  ///
  /// In en, this message translates to:
  /// **'Unknown source'**
  String get unknownSource;

  /// Live card - line naming the streamer; {p1} is the streamer name
  ///
  /// In en, this message translates to:
  /// **'Streamer: {p1}'**
  String streamerLabel(String p1);

  /// Metadata separator between two short values; punctuation only
  ///
  /// In en, this message translates to:
  /// **', '**
  String get commaSeparator;

  /// Video feed - button that loads the next page
  ///
  /// In en, this message translates to:
  /// **'Load more'**
  String get continueLoading;

  /// Feed and media library - end-of-list marker
  ///
  /// In en, this message translates to:
  /// **'No more items'**
  String get noMoreItems;

  /// Home app bar - search field placeholder
  ///
  /// In en, this message translates to:
  /// **'Search...'**
  String get searchHint;

  /// Search suggestion - action that fills the query into the search box; {p1} is the suggestion
  ///
  /// In en, this message translates to:
  /// **'Put {p1} in the search box'**
  String putIntoSearchBox(String p1);

  /// List or detail page - error state of a failed first load
  ///
  /// In en, this message translates to:
  /// **'Failed to load. Try again later'**
  String get loadFailedRetryLater;

  /// Error state when Bilibili rate-limits or risk-controls the request
  ///
  /// In en, this message translates to:
  /// **'Too many requests. Please wait a moment and try again'**
  String get rateLimitedRetryLater;

  /// Retry button label while a rate-limit cooldown is counting down
  ///
  /// In en, this message translates to:
  /// **'Retry in {seconds}s'**
  String retryInSeconds(int seconds);

  /// Paginated list - footer shown when loading the next page failed
  ///
  /// In en, this message translates to:
  /// **'Failed to load more. Retry'**
  String get moreLoadFailedRetry;

  /// Search results - footer shown when re-searching after a sort or filter change failed
  ///
  /// In en, this message translates to:
  /// **'Failed to reload. Retry'**
  String get refreshFailedRetry;

  /// Search results - banner shown while a sort/filter change is reloading, with older pages still on screen
  ///
  /// In en, this message translates to:
  /// **'Refreshing - showing the previous results'**
  String get searchStaleResultsRefreshing;

  /// Search results - banner shown when a sort/filter change failed, with older pages still on screen
  ///
  /// In en, this message translates to:
  /// **'Reload failed - showing the previous results'**
  String get searchStaleResultsFailed;

  /// Search - empty state when the query returns no results
  ///
  /// In en, this message translates to:
  /// **'Nothing found'**
  String get nothingFound;

  /// Creator space - app bar title
  ///
  /// In en, this message translates to:
  /// **'Creators'**
  String get creatorTab;

  /// Fallback text when a creator has no profile description
  ///
  /// In en, this message translates to:
  /// **'No description available'**
  String get spaceDescriptionUnavailable;

  /// Creator space and channel settings - tab label for videos
  ///
  /// In en, this message translates to:
  /// **'Video'**
  String get videoTab;

  /// Search - action that clears the recent query list
  ///
  /// In en, this message translates to:
  /// **'Clear recent search history'**
  String get clearRecentSearchHistory;

  /// Search - button that clears the recent search history
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get clear;

  /// Search - accessibility label of a recent query chip; {p1} is the query
  ///
  /// In en, this message translates to:
  /// **'Search \"{p1}\"'**
  String searchQueryLabel(String p1);

  /// Search - button that opens the filter sheet
  ///
  /// In en, this message translates to:
  /// **'Filters'**
  String get filters;

  /// Search results header - tooltip and screen-reader label for removing an applied filter; {label} is the filter value
  ///
  /// In en, this message translates to:
  /// **'Remove filter: {label}'**
  String removeFilterNamed(String label);

  /// Search filter sheet - button that clears the selected filters
  ///
  /// In en, this message translates to:
  /// **'Reset'**
  String get reset;

  /// Dialog - affirmative button label
  ///
  /// In en, this message translates to:
  /// **'OK'**
  String get confirm;

  /// Search filter sheet - label of the upload date range filter
  ///
  /// In en, this message translates to:
  /// **'Select date range'**
  String get selectDateRange;

  /// Local library - history section title
  ///
  /// In en, this message translates to:
  /// **'History'**
  String get history;

  /// Library tab and video action - favorites
  ///
  /// In en, this message translates to:
  /// **'Favorites'**
  String get favorite;

  /// Local library - playlists tab label
  ///
  /// In en, this message translates to:
  /// **'Playlist'**
  String get playlists;

  /// Local library filter - option that disables the source filter
  ///
  /// In en, this message translates to:
  /// **'All sources'**
  String get allSources;

  /// Local library item - metadata naming the source; {p1} is the source name
  ///
  /// In en, this message translates to:
  /// **'Source: {p1}'**
  String sourceLabel(String p1);

  /// Local library - filter button label
  ///
  /// In en, this message translates to:
  /// **'Filter'**
  String get filter;

  /// Local library filter sheet - title for choosing a source
  ///
  /// In en, this message translates to:
  /// **'Select source'**
  String get selectSource;

  /// Dialog title that asks to confirm deleting a playlist
  ///
  /// In en, this message translates to:
  /// **'Delete playlist?'**
  String get deletePlaylistConfirm;

  /// Dialog body warning that local entries in the playlist are deleted too
  ///
  /// In en, this message translates to:
  /// **'Local entries in this list will also be deleted.'**
  String get deletePlaylistNote;

  /// Dialog and sheet - dismiss button label
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// Destructive action label
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get delete;

  /// Playlist picker - empty state when the source has no favorites to add
  ///
  /// In en, this message translates to:
  /// **'No favorites to add from this source'**
  String get noFavoritesFromSource;

  /// SnackBar - local write failed; shown instead of the raw exception text so SQL, table names and database paths never reach the screen
  ///
  /// In en, this message translates to:
  /// **'Operation failed. Please try again.'**
  String get operationFailedRetry;

  /// Local library - loading state of the favorites list
  ///
  /// In en, this message translates to:
  /// **'Loading favorites'**
  String get loadingFavorites;

  /// Local library - error state of the favorites list
  ///
  /// In en, this message translates to:
  /// **'Failed to load favorites'**
  String get favoritesLoadFailed;

  /// Tooltip for exporting the bookmark list to the clipboard
  ///
  /// In en, this message translates to:
  /// **'Export'**
  String get exportFavorites;

  /// Snackbar shown when the bookmark list could not be copied
  ///
  /// In en, this message translates to:
  /// **'Export failed'**
  String get favoritesExportFailed;

  /// Local library - empty state of the favorites list
  ///
  /// In en, this message translates to:
  /// **'No favorites yet'**
  String get noFavoritesYet;

  /// Metadata separator between creator and date; punctuation only
  ///
  /// In en, this message translates to:
  /// **' · '**
  String get spacedDot;

  /// Local library favorite row - more-actions tooltip
  ///
  /// In en, this message translates to:
  /// **'Favorite actions'**
  String get favoriteActions;

  /// Local library - action that opens the creator page
  ///
  /// In en, this message translates to:
  /// **'Open creator'**
  String get openCreator;

  /// Video action and library - removes the item from favorites
  ///
  /// In en, this message translates to:
  /// **'Remove from favorites'**
  String get unfavorite;

  /// Local library - loading state of the playlists list
  ///
  /// In en, this message translates to:
  /// **'Loading playlists'**
  String get loadingPlaylists;

  /// Playlist picker and library - error state of the playlists list
  ///
  /// In en, this message translates to:
  /// **'Failed to load playlists'**
  String get playlistLoadFailed;

  /// Playlist picker and library - empty state of the playlists list
  ///
  /// In en, this message translates to:
  /// **'No playlists yet'**
  String get noPlaylistsYet;

  /// Playlist picker - action that opens the create-playlist dialog
  ///
  /// In en, this message translates to:
  /// **'New playlist'**
  String get newPlaylist;

  /// Local library playlist row - more-actions tooltip
  ///
  /// In en, this message translates to:
  /// **'Playlist actions'**
  String get playlistActions;

  /// Local library - action that deletes a playlist
  ///
  /// In en, this message translates to:
  /// **'Delete playlist'**
  String get deletePlaylist;

  /// Local library playlist - error state of its entries
  ///
  /// In en, this message translates to:
  /// **'Failed to load items'**
  String get itemsLoadFailed;

  /// Local library playlist - empty state
  ///
  /// In en, this message translates to:
  /// **'The list is empty'**
  String get listEmpty;

  /// Local library playlist entry - more-actions tooltip
  ///
  /// In en, this message translates to:
  /// **'Item actions'**
  String get itemActions;

  /// Local library playlist - moves the entry up
  ///
  /// In en, this message translates to:
  /// **'Move up'**
  String get moveUp;

  /// Local library playlist - moves the entry down
  ///
  /// In en, this message translates to:
  /// **'Move down'**
  String get moveDown;

  /// Local library playlist - removes the video from the playlist
  ///
  /// In en, this message translates to:
  /// **'Remove this entry'**
  String get removeThisEntry;

  /// Menu item to rename a local playlist
  ///
  /// In en, this message translates to:
  /// **'Rename playlist'**
  String get renamePlaylist;

  /// Dialog title for renaming a playlist
  ///
  /// In en, this message translates to:
  /// **'Rename playlist'**
  String get renamePlaylistConfirm;

  /// Dialog title for batch-deleting selected items
  ///
  /// In en, this message translates to:
  /// **'Delete items in bulk'**
  String get batchDeleteConfirm;

  /// Dialog content for batch delete confirmation
  ///
  /// In en, this message translates to:
  /// **'Delete the {count, plural, =1{selected item} other{{count} selected items}}? This can\'t be undone.'**
  String batchDeleteNote(int count);

  /// Button label to delete selected items in edit mode
  ///
  /// In en, this message translates to:
  /// **'Delete selected'**
  String get deleteSelected;

  /// Button to enter edit mode for playlist items
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get editMode;

  /// Button to exit edit mode
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get done;

  /// Search box placeholder for playlist items
  ///
  /// In en, this message translates to:
  /// **'Search items...'**
  String get itemsSearchHint;

  /// Local library - loading state of the followed-creator list
  ///
  /// In en, this message translates to:
  /// **'Loading followed creators'**
  String get loadingSubscriptions;

  /// Local library - error state of the followed-creator list
  ///
  /// In en, this message translates to:
  /// **'Failed to load followed creators'**
  String get subscriptionsLoadFailed;

  /// Local library - empty state of the followed-creator list
  ///
  /// In en, this message translates to:
  /// **'No creators followed yet'**
  String get noSubscriptionsYet;

  /// Local library subscriptions - group name for entries without a group
  ///
  /// In en, this message translates to:
  /// **'Ungrouped'**
  String get ungrouped;

  /// Local library followed-creator row - more-actions tooltip
  ///
  /// In en, this message translates to:
  /// **'Follow actions'**
  String get subscriptionActions;

  /// Local library subscription - opens the group editor
  ///
  /// In en, this message translates to:
  /// **'Set group'**
  String get setGroup;

  /// Local library subscription row - removes the creator from followed creators
  ///
  /// In en, this message translates to:
  /// **'Unfollow'**
  String get unfollow;

  /// Generic add action
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get add;

  /// Local library item - metadata label for the data source
  ///
  /// In en, this message translates to:
  /// **'Source'**
  String get source;

  /// Create playlist dialog - name field label
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get name;

  /// Create playlist dialog - submit button
  ///
  /// In en, this message translates to:
  /// **'Create'**
  String get create;

  /// Group editor dialog - field label
  ///
  /// In en, this message translates to:
  /// **'Group name'**
  String get groupName;

  /// Group editor dialog - hint that an empty name means ungrouped
  ///
  /// In en, this message translates to:
  /// **'Leave empty for ungrouped'**
  String get groupNameHint;

  /// Dialog and sheet - save button
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get save;

  /// Bottom navigation and local library page title - activity log (watch history, favorites, playlists)
  ///
  /// In en, this message translates to:
  /// **'Activity'**
  String get activityLog;

  /// Media library - watch history page title
  ///
  /// In en, this message translates to:
  /// **'Watch history'**
  String get watchHistory;

  /// Watch history header - how many entries are loaded; {p1} is the count
  ///
  /// In en, this message translates to:
  /// **'{p1, plural, =1{Watch history · 1 item loaded} other{Watch history · {p1} items loaded}}'**
  String watchHistoryLoadedCount(int p1);

  /// Media library tab - error state; {p1} is the tab name
  ///
  /// In en, this message translates to:
  /// **'{p1} · Failed to load'**
  String tabLoadFailed(String p1);

  /// Media library - loads the next page of history
  ///
  /// In en, this message translates to:
  /// **'Load more'**
  String get loadMore;

  /// Media library - header tooltip while the watch history is loading
  ///
  /// In en, this message translates to:
  /// **'Loading history...'**
  String get loadingHistory;

  /// Media library - header tooltip that loads the next page of watch history
  ///
  /// In en, this message translates to:
  /// **'Load more history'**
  String get loadMoreHistory;

  /// Media library - error state of the watch history list
  ///
  /// In en, this message translates to:
  /// **'Failed to load history'**
  String get historyLoadFailed;

  /// Media library - empty state of the watch history list
  ///
  /// In en, this message translates to:
  /// **'No watch history yet'**
  String get noWatchHistory;

  /// Watch history entry - total duration; {p1} is a formatted duration
  ///
  /// In en, this message translates to:
  /// **'Duration {p1}'**
  String durationLabel(String p1);

  /// Watch history entry - when the video was watched; {p1} is a relative time
  ///
  /// In en, this message translates to:
  /// **'Watched {p1}'**
  String watchedAt(String p1);

  /// Watch history entry - badge for a video watched to the end
  ///
  /// In en, this message translates to:
  /// **'Finished'**
  String get finishedWatching;

  /// Watch history entry - watched progress; {p1} is a formatted duration
  ///
  /// In en, this message translates to:
  /// **'Watched {p1}'**
  String watchedDuration(String p1);

  /// Relative time - within the last minute
  ///
  /// In en, this message translates to:
  /// **'Just Now'**
  String get justNow;

  /// Relative time - minutes ago; {p1} is the number of minutes
  ///
  /// In en, this message translates to:
  /// **'{p1, plural, =1{1 minute ago} other{{p1} minutes ago}}'**
  String minutesAgo(int p1);

  /// Relative time - hours ago; {p1} is the number of hours
  ///
  /// In en, this message translates to:
  /// **'{p1, plural, =1{1 hour ago} other{{p1} hours ago}}'**
  String hoursAgo(int p1);

  /// Relative time - days ago; {p1} is the number of days
  ///
  /// In en, this message translates to:
  /// **'{p1, plural, =1{1 day ago} other{{p1} days ago}}'**
  String daysAgo(int p1);

  /// Playlist picker sheet - title
  ///
  /// In en, this message translates to:
  /// **'Add to Playlist'**
  String get addToPlaylistTitle;

  /// Playlist picker - adds the video to the named playlist; {p1} is the playlist name
  ///
  /// In en, this message translates to:
  /// **'Add to {p1}'**
  String addToNamedPlaylist(String p1);

  /// Playlist picker - accessibility label of the same action; {p1} is the playlist name
  ///
  /// In en, this message translates to:
  /// **'Add to playlist {p1}'**
  String addToNamedPlaylistLong(String p1);

  /// Create playlist dialog - validation error for an empty name
  ///
  /// In en, this message translates to:
  /// **'Enter a playlist name'**
  String get playlistNameRequired;

  /// Video screen - tab label for the info and related section
  ///
  /// In en, this message translates to:
  /// **'Info & related'**
  String get infoAndRelated;

  /// Video screen - comments tab label
  ///
  /// In en, this message translates to:
  /// **'Comments'**
  String get commentsTab;

  /// Video screen - comments section header with the formatted comment count; {p1} is the count
  ///
  /// In en, this message translates to:
  /// **'Comments {p1}'**
  String commentsWithCount(String p1);

  /// Danmaku settings screen and section title
  ///
  /// In en, this message translates to:
  /// **'Danmaku settings'**
  String get danmakuSettingsTitle;

  /// Tooltip of the button that opens the player overflow menu.
  ///
  /// In en, this message translates to:
  /// **'More actions'**
  String get moreActions;

  /// Danmaku settings - switch that renders danmaku
  ///
  /// In en, this message translates to:
  /// **'Show danmaku'**
  String get showDanmaku;

  /// Danmaku settings - how long a scrolling comment stays on screen
  ///
  /// In en, this message translates to:
  /// **'Regular danmaku duration'**
  String get regularDanmakuDuration;

  /// Duration picker - value in seconds; {p1} is the number of seconds
  ///
  /// In en, this message translates to:
  /// **'{p1} s'**
  String secondsValue(String p1);

  /// Danmaku settings - opacity slider label
  ///
  /// In en, this message translates to:
  /// **'Opacity'**
  String get opacity;

  /// Danmaku settings - font size slider label
  ///
  /// In en, this message translates to:
  /// **'Font size'**
  String get fontSize;

  /// Danmaku settings - text stroke slider label
  ///
  /// In en, this message translates to:
  /// **'Stroke radius'**
  String get strokeRadius;

  /// Danmaku settings - density preset label
  ///
  /// In en, this message translates to:
  /// **'Density'**
  String get danmakuDensity;

  /// Danmaku settings - density preset with fewer lanes
  ///
  /// In en, this message translates to:
  /// **'Sparse'**
  String get danmakuDensitySparse;

  /// Danmaku settings - default density preset
  ///
  /// In en, this message translates to:
  /// **'Standard'**
  String get danmakuDensityStandard;

  /// Danmaku settings - density preset with more lanes
  ///
  /// In en, this message translates to:
  /// **'Dense'**
  String get danmakuDensityDense;

  /// Danmaku settings - what the sparse density preset does
  ///
  /// In en, this message translates to:
  /// **'Fewer lanes on screen, wider gaps'**
  String get danmakuDensitySparseHint;

  /// Danmaku settings - what the standard density preset does
  ///
  /// In en, this message translates to:
  /// **'Balanced lane count and spacing'**
  String get danmakuDensityStandardHint;

  /// Danmaku settings - what the dense density preset does
  ///
  /// In en, this message translates to:
  /// **'More lanes on screen, tighter gaps'**
  String get danmakuDensityDenseHint;

  /// Danmaku settings - resets every danmaku preference to its default
  ///
  /// In en, this message translates to:
  /// **'Restore defaults'**
  String get danmakuRestoreDefaults;

  /// Danmaku settings - shown when writing the preference fails
  ///
  /// In en, this message translates to:
  /// **'Could not save danmaku settings'**
  String get danmakuSettingsSaveFailed;

  /// Player - playback speed chip label
  ///
  /// In en, this message translates to:
  /// **'Speed'**
  String get playbackSpeed;

  /// Quality picker - lets the player choose the bitrate
  ///
  /// In en, this message translates to:
  /// **'Auto'**
  String get auto;

  /// Player and live - quality picker title
  ///
  /// In en, this message translates to:
  /// **'Select quality'**
  String get qualitySelect;

  /// Quality picker - message when the source exposes a single quality
  ///
  /// In en, this message translates to:
  /// **'This source offers only one quality'**
  String get singleQualityOnly;

  /// Sleep timer - stops playback when the current video ends
  ///
  /// In en, this message translates to:
  /// **'After current'**
  String get afterCurrentItem;

  /// Player - sleep timer chip label
  ///
  /// In en, this message translates to:
  /// **'Timer'**
  String get timer;

  /// Sleep timer and player settings - value in minutes; {p1} is the number of minutes
  ///
  /// In en, this message translates to:
  /// **'{p1} min'**
  String minutesValue(String p1);

  /// Sleep timer - cancels the running timer
  ///
  /// In en, this message translates to:
  /// **'Cancel timer'**
  String get cancelTimer;

  /// Sleep timer option for entering a custom duration
  ///
  /// In en, this message translates to:
  /// **'Custom'**
  String get sleepTimerCustom;

  /// Dialog title for entering a custom sleep timer duration
  ///
  /// In en, this message translates to:
  /// **'Custom sleep timer'**
  String get sleepTimerCustomTitle;

  /// Selected custom sleep timer duration
  ///
  /// In en, this message translates to:
  /// **'{p1} min'**
  String sleepTimerCustomValue(String p1);

  /// Input hint for a custom sleep timer duration
  ///
  /// In en, this message translates to:
  /// **'Minutes'**
  String get sleepTimerMinutesHint;

  /// Validation error for a custom sleep timer duration
  ///
  /// In en, this message translates to:
  /// **'Enter a duration from 1 to 1440 minutes.'**
  String get sleepTimerInvalidDuration;

  /// Compact count unit for values >= 1,000 in English (K) and >= 10,000 in Chinese (Wan). The call site chooses the divisor from the locale.
  ///
  /// In en, this message translates to:
  /// **'{p1}K'**
  String countCompactKilo(String p1);

  /// Comments section - empty state when the source cannot return comments
  ///
  /// In en, this message translates to:
  /// **'This source doesn\'t support comments'**
  String get commentsUnsupportedSource;

  /// Comments section - error state
  ///
  /// In en, this message translates to:
  /// **'Failed to load comments. Try again later'**
  String get commentsLoadFailed;

  /// Comments section - empty state when the creator disabled comments
  ///
  /// In en, this message translates to:
  /// **'Comments are turned off for this video'**
  String get commentsClosed;

  /// Comments section - empty state
  ///
  /// In en, this message translates to:
  /// **'No comments yet'**
  String get noComments;

  /// Comment thread - hides the replies
  ///
  /// In en, this message translates to:
  /// **'Collapse replies'**
  String get collapseReplies;

  /// Comment thread - expands the replies; {p1} is the reply count
  ///
  /// In en, this message translates to:
  /// **'View {p1} replies'**
  String viewReplyCount(String p1);

  /// Comment thread - message when replies cannot be loaded
  ///
  /// In en, this message translates to:
  /// **'Replies aren\'t available yet'**
  String get repliesUnavailable;

  /// Player - error text when the stream fails to load
  ///
  /// In en, this message translates to:
  /// **'Failed to load video. Try again'**
  String get videoLoadFailed;

  /// Video info - empty state for related videos
  ///
  /// In en, this message translates to:
  /// **'No recommendations yet'**
  String get noRecommendations;

  /// Video info - view count metadata; {p1} is a formatted count
  ///
  /// In en, this message translates to:
  /// **'{p1} views'**
  String viewCountLabel(String p1);

  /// Metadata separator between view count and date; punctuation only
  ///
  /// In en, this message translates to:
  /// **'·'**
  String get dotSeparator;

  /// Video info - danmaku (bullet comment) count; {p1} is a formatted count
  ///
  /// In en, this message translates to:
  /// **'{p1} danmaku'**
  String danmakuCountLabel(String p1);

  /// Video info - copyright tag for a self-made (original) upload
  ///
  /// In en, this message translates to:
  /// **'Original'**
  String get copyrightOriginal;

  /// Video info - copyright tag for a reposted upload
  ///
  /// In en, this message translates to:
  /// **'Reposted'**
  String get copyrightRepost;

  /// Video info - accessibility label that unfollows the creator
  ///
  /// In en, this message translates to:
  /// **'Unfollow creator'**
  String get unfollowCreator;

  /// Video info - accessibility label that follows the creator
  ///
  /// In en, this message translates to:
  /// **'Follow creator'**
  String get followCreator;

  /// Video info - follow button accessibility label with the creator name; {p1} is the name
  ///
  /// In en, this message translates to:
  /// **'Following creator {p1}'**
  String followingCreatorNamed(String p1);

  /// Video info - follow button accessibility label with the creator name; {p1} is the name
  ///
  /// In en, this message translates to:
  /// **'Follow creator {p1}'**
  String followCreatorNamed(String p1);

  /// Video info - follow button state when already following
  ///
  /// In en, this message translates to:
  /// **'Following'**
  String get following;

  /// Video info - follow button state when not following
  ///
  /// In en, this message translates to:
  /// **'Follow'**
  String get follow;

  /// Video info - like action
  ///
  /// In en, this message translates to:
  /// **'Like'**
  String get like;

  /// Video info - like is not writable in the read-only client
  ///
  /// In en, this message translates to:
  /// **'Likes are read-only'**
  String get likeReadOnly;

  /// Video action - local library missing
  ///
  /// In en, this message translates to:
  /// **'Local storage is unavailable, so nothing was saved'**
  String get localLibraryUnavailable;

  /// Video action - favorite write failed
  ///
  /// In en, this message translates to:
  /// **'Favorite failed'**
  String get favoriteFailed;

  /// Video action - follow write failed
  ///
  /// In en, this message translates to:
  /// **'Follow failed'**
  String get followFailed;

  /// Video info - short label of the add-to-playlist button
  ///
  /// In en, this message translates to:
  /// **'List'**
  String get list;

  /// Video info - action name of the add-to-playlist button, used in its accessibility label
  ///
  /// In en, this message translates to:
  /// **'Add to playlist'**
  String get addToPlaylist;

  /// Video info - tooltip of the add-to-playlist button
  ///
  /// In en, this message translates to:
  /// **'Add to local playlist'**
  String get addToLocalPlaylist;

  /// Video info - action name of the share button
  ///
  /// In en, this message translates to:
  /// **'Share'**
  String get share;

  /// Video info - tooltip of the share button
  ///
  /// In en, this message translates to:
  /// **'Share video'**
  String get shareVideo;

  /// Video info - danmaku switch label when danmaku are on
  ///
  /// In en, this message translates to:
  /// **'Danmaku on'**
  String get danmakuStateOn;

  /// Video info - danmaku switch label when danmaku are off
  ///
  /// In en, this message translates to:
  /// **'Danmaku off'**
  String get danmakuStateOff;

  /// Video info - danmaku switch label
  ///
  /// In en, this message translates to:
  /// **'Danmaku'**
  String get danmaku;

  /// Video info - accessibility label that turns danmaku off
  ///
  /// In en, this message translates to:
  /// **'Turn danmaku off'**
  String get danmakuActionOff;

  /// Video info - accessibility label that turns danmaku on
  ///
  /// In en, this message translates to:
  /// **'Turn danmaku on'**
  String get danmakuActionOn;

  /// Video info - summary section title
  ///
  /// In en, this message translates to:
  /// **'Summary & key takeaways'**
  String get synopsisSectionTitle;

  /// Video info - hides the summary
  ///
  /// In en, this message translates to:
  /// **'Collapse summary'**
  String get collapseSynopsis;

  /// Video info - shows the full summary
  ///
  /// In en, this message translates to:
  /// **'Expand full outline'**
  String get expandSynopsis;

  /// Generic collapse action
  ///
  /// In en, this message translates to:
  /// **'Collapse'**
  String get collapse;

  /// Video info - chapters section title
  ///
  /// In en, this message translates to:
  /// **'Chapters'**
  String get chapters;

  /// Video info - related videos section title
  ///
  /// In en, this message translates to:
  /// **'Related videos'**
  String get relatedVideos;

  /// Video info - transient label while the video is added to the queue
  ///
  /// In en, this message translates to:
  /// **'Adding to queue'**
  String get addingToQueue;

  /// Video info - adds the video to the play queue
  ///
  /// In en, this message translates to:
  /// **'Add to play queue'**
  String get addToPlayQueue;

  /// Video info - confirmation after adding to the queue
  ///
  /// In en, this message translates to:
  /// **'Added to play queue'**
  String get addedToPlayQueue;

  /// Video info - adding to the queue failed
  ///
  /// In en, this message translates to:
  /// **'Failed to add to queue'**
  String get addToQueueFailed;

  /// Video info - tooltip of an active action button that cancels it; {p1} is the action name
  ///
  /// In en, this message translates to:
  /// **'Cancel {p1}'**
  String cancelAction(String p1);

  /// Player - plays the previous queue item
  ///
  /// In en, this message translates to:
  /// **'Previous'**
  String get previousItem;

  /// Player - plays the next queue item
  ///
  /// In en, this message translates to:
  /// **'Next'**
  String get nextItem;

  /// Player and queue sheet - loop mode off
  ///
  /// In en, this message translates to:
  /// **'Loop: off'**
  String get loopOff;

  /// Player and queue sheet - repeat the current item
  ///
  /// In en, this message translates to:
  /// **'Repeat one'**
  String get loopOne;

  /// Player and queue sheet - repeat the whole queue
  ///
  /// In en, this message translates to:
  /// **'Repeat queue'**
  String get loopQueue;

  /// Player - shrinks the player
  ///
  /// In en, this message translates to:
  /// **'Minimize'**
  String get minimize;

  /// Playback error category - network failure
  ///
  /// In en, this message translates to:
  /// **'Network error'**
  String get playbackErrorNetwork;

  /// Playback error category - the stream could not be opened
  ///
  /// In en, this message translates to:
  /// **'Stream failed to open'**
  String get playbackErrorOpen;

  /// Playback error category - media decoding failure
  ///
  /// In en, this message translates to:
  /// **'Decoder error'**
  String get playbackErrorDecoder;

  /// Playback error category - DRM failure
  ///
  /// In en, this message translates to:
  /// **'DRM error'**
  String get playbackErrorDrm;

  /// Playback error category - authorization failure
  ///
  /// In en, this message translates to:
  /// **'Authorization error'**
  String get playbackErrorAuthorization;

  /// Playback error category - unknown failure
  ///
  /// In en, this message translates to:
  /// **'Unknown playback error'**
  String get playbackErrorUnknown;

  /// Playback status shown while retrying a network failure
  ///
  /// In en, this message translates to:
  /// **'Retrying...'**
  String get playbackRetrying;

  /// Playback status shown while automatically retrying a network failure, with the current attempt number
  ///
  /// In en, this message translates to:
  /// **'Retrying... ({attempt}/{max})'**
  String playbackRetryingAttempt(int attempt, int max);

  /// Playback error guidance for categories that retrying cannot fix, such as decoder or DRM failures
  ///
  /// In en, this message translates to:
  /// **'This video can\'t be played here. Try another one.'**
  String get playbackErrorUnrecoverable;

  /// Player error action - skip the current queue item
  ///
  /// In en, this message translates to:
  /// **'Skip'**
  String get skip;

  /// App bar and player - navigate back
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get back;

  /// Player - enters fullscreen
  ///
  /// In en, this message translates to:
  /// **'Fullscreen'**
  String get fullscreen;

  /// Player - leaves fullscreen without leaving the page
  ///
  /// In en, this message translates to:
  /// **'Exit fullscreen'**
  String get exitFullscreen;

  /// Player - restarts playback after the media ended
  ///
  /// In en, this message translates to:
  /// **'Replay'**
  String get replay;

  /// Player placeholder - 1080P high bitrate quality badge
  ///
  /// In en, this message translates to:
  /// **'1080P high bitrate'**
  String get highBitrate1080;

  /// Player - pause playback
  ///
  /// In en, this message translates to:
  /// **'Pause'**
  String get pause;

  /// Player - start playback
  ///
  /// In en, this message translates to:
  /// **'Play'**
  String get play;

  /// Live player - toggles fullscreen
  ///
  /// In en, this message translates to:
  /// **'Toggle fullscreen'**
  String get fullscreenToggle;

  /// Not-found screen - no usable data source
  ///
  /// In en, this message translates to:
  /// **'Source unavailable'**
  String get sourceUnavailable;

  /// Not-found screen body shown when no data source can satisfy the route; the AppBar title uses sourceUnavailable. Callers may override it with a source-specific message.
  ///
  /// In en, this message translates to:
  /// **'No media source available'**
  String get sourceUnavailableBody;

  /// Compact count unit for values >= 1,000,000 in English (M) and >= 100,000,000 in Chinese (Yi). The call site chooses the divisor from the locale.
  ///
  /// In en, this message translates to:
  /// **'{p1}M'**
  String countCompactMega(String p1);

  /// Compact count unit for values >= 1,000,000,000 in English (B) and >= 1,000,000,000,000 in Chinese (Wan Yi). The call site chooses the divisor from the locale.
  ///
  /// In en, this message translates to:
  /// **'{p1}B'**
  String countCompactGiga(String p1);

  /// Relative time - years ago; {p1} is the number of years
  ///
  /// In en, this message translates to:
  /// **'{p1, plural, =1{1 year ago} other{{p1} years ago}}'**
  String yearsAgoCompact(int p1);

  /// Relative time - months ago; {p1} is the number of months
  ///
  /// In en, this message translates to:
  /// **'{p1, plural, =1{1 month ago} other{{p1} months ago}}'**
  String monthsAgoCompact(int p1);

  /// Video card - view count and relative date; {p1} is the count, {p2} is the date
  ///
  /// In en, this message translates to:
  /// **'{p1} views • {p2}'**
  String viewsWithDate(String p1, String p2);

  /// Video card - view count; {p1} is a formatted count
  ///
  /// In en, this message translates to:
  /// **'{p1} views'**
  String viewsCount(String p1);

  /// Metadata separator between two short values; punctuation only
  ///
  /// In en, this message translates to:
  /// **' • '**
  String get spacedBullet;

  /// Video card and list row - creator line; {p1} is the creator name
  ///
  /// In en, this message translates to:
  /// **'Creator: {p1}'**
  String creatorLabel(String p1);

  /// Video card - duration metadata; {p1} is a formatted duration
  ///
  /// In en, this message translates to:
  /// **'Duration {p1}'**
  String durationPrefix(String p1);

  /// Video card - rank position on a ranked feed; {p1} is the 1-based position (1 = top)
  ///
  /// In en, this message translates to:
  /// **'Rank {p1}'**
  String rankLabel(int p1);

  /// Video card - fallback name when the creator is unknown
  ///
  /// In en, this message translates to:
  /// **'Unknown creator'**
  String get unknownCreator;

  /// Media library - watch-later list is loading
  ///
  /// In en, this message translates to:
  /// **'Loading Watch later'**
  String get loadingWatchLater;

  /// Media library - the watch-later list failed to load
  ///
  /// In en, this message translates to:
  /// **'Watch later failed to load'**
  String get watchLaterLoadFailed;

  /// Media library - the local watch-later list is empty
  ///
  /// In en, this message translates to:
  /// **'Nothing saved for later yet'**
  String get watchLaterEmpty;

  /// Media library - local watch-later tab title
  ///
  /// In en, this message translates to:
  /// **'Watch later'**
  String get watchLater;

  /// Video actions sheet - adds the video to the local watch-later list
  ///
  /// In en, this message translates to:
  /// **'Save to Watch later'**
  String get saveToWatchLater;

  /// Video actions sheet - removes the video from the local watch-later list
  ///
  /// In en, this message translates to:
  /// **'Remove from Watch later'**
  String get removeFromWatchLater;

  /// Snackbar - the video was added to the local watch-later list
  ///
  /// In en, this message translates to:
  /// **'Saved to Watch later'**
  String get savedToWatchLater;

  /// Snackbar - the video was removed from the local watch-later list
  ///
  /// In en, this message translates to:
  /// **'Removed from Watch later'**
  String get removedFromWatchLater;

  /// Card and row - more-actions tooltip
  ///
  /// In en, this message translates to:
  /// **'More options'**
  String get moreOptions;

  /// Creator row - video count; {p1} is a formatted count
  ///
  /// In en, this message translates to:
  /// **'{p1} videos'**
  String videosCount(String p1);

  /// Live card - badge for a running stream
  ///
  /// In en, this message translates to:
  /// **'Live now'**
  String get liveNow;

  /// Bottom navigation - discover entry
  ///
  /// In en, this message translates to:
  /// **'Discover'**
  String get navDiscoverLabel;

  /// Bottom navigation - subscription feed entry
  ///
  /// In en, this message translates to:
  /// **'Subscriptions'**
  String get navSubscriptionLabel;

  /// Bottom navigation and search entry label
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get search;

  /// Live route - the live room's source is unavailable
  ///
  /// In en, this message translates to:
  /// **'The live stream\'s source is unavailable'**
  String get liveSourceUnavailable;

  /// Live route - the source does not provide or the user disabled live viewing
  ///
  /// In en, this message translates to:
  /// **'Live viewing is unavailable for this source'**
  String get liveViewUnavailable;

  /// Creator route - the creator's source is unavailable
  ///
  /// In en, this message translates to:
  /// **'The creator\'s source is unavailable'**
  String get creatorSourceUnavailable;

  /// Video route - the video's source is unavailable
  ///
  /// In en, this message translates to:
  /// **'The video\'s source is unavailable'**
  String get videoSourceUnavailable;

  /// Video detail - empty state when the source cannot return details
  ///
  /// In en, this message translates to:
  /// **'This source doesn\'t support video details yet'**
  String get videoDetailSourceUnsupported;

  /// Video player placeholder slider progress label
  ///
  /// In en, this message translates to:
  /// **'Progress'**
  String get progress;

  /// Live player - label for the surface tap target that shows or hides controls
  ///
  /// In en, this message translates to:
  /// **'Show or hide player controls'**
  String get togglePlayerControls;

  /// Player placeholder - switch action label
  ///
  /// In en, this message translates to:
  /// **'Switch'**
  String get switchAction;

  /// Title and tooltip for the playback queue
  ///
  /// In en, this message translates to:
  /// **'Playback queue'**
  String get playbackQueue;

  /// Number of items shown in the playback queue
  ///
  /// In en, this message translates to:
  /// **'{count} items'**
  String playbackQueueCount(int count);

  /// Fallback title for a queue item without video metadata
  ///
  /// In en, this message translates to:
  /// **'Video {count}'**
  String queueItemFallback(int count);

  /// Empty state for the playback queue
  ///
  /// In en, this message translates to:
  /// **'Your playback queue is empty'**
  String get queueEmpty;

  /// Playback queue notice for requested items that had no playable stream
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 item could not be loaded} other{{count} items could not be loaded}}'**
  String queueUnavailableItems(int count);

  /// Tooltip for removing an item from the playback queue
  ///
  /// In en, this message translates to:
  /// **'Remove from queue'**
  String get removeFromQueue;

  /// Accessibility label for the current playback queue item
  ///
  /// In en, this message translates to:
  /// **'Currently playing'**
  String get currentlyPlaying;

  /// Button that starts a local playlist from its first item
  ///
  /// In en, this message translates to:
  /// **'Play all'**
  String get playPlaylist;

  /// Error shown when no playlist entry could be resolved to a playable stream
  ///
  /// In en, this message translates to:
  /// **'Could not start this playlist'**
  String get playlistPlaybackFailed;

  /// Settings group and subpage title - home configuration
  ///
  /// In en, this message translates to:
  /// **'Discovery'**
  String get settingsDiscovery;

  /// Settings group and subpage title - channel page tabs
  ///
  /// In en, this message translates to:
  /// **'Channel'**
  String get settingsChannel;

  /// Snack bar shown when a settings toggle cannot be persisted
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save the setting'**
  String get settingsSaveFailed;

  /// Home configuration editor page title; matches the settings entry that opens it
  ///
  /// In en, this message translates to:
  /// **'Discovery'**
  String get homeConfigTitle;

  /// Home configuration section label - feed tabs
  ///
  /// In en, this message translates to:
  /// **'Tabs'**
  String get homeConfigTabs;

  /// Home configuration empty state shown for a source that exposes no configurable feed tabs
  ///
  /// In en, this message translates to:
  /// **'No tabs to configure'**
  String get homeConfigNoTabs;

  /// Home configuration action - move a tab up
  ///
  /// In en, this message translates to:
  /// **'Move up'**
  String get homeConfigMoveUp;

  /// Home configuration action - move a tab down
  ///
  /// In en, this message translates to:
  /// **'Move down'**
  String get homeConfigMoveDown;

  /// Home configuration action - set a tab as the main tab
  ///
  /// In en, this message translates to:
  /// **'Set as main'**
  String get homeConfigSetMain;

  /// Marks the tab currently shown as the home main tab
  ///
  /// In en, this message translates to:
  /// **'Current main tab'**
  String get homeConfigMainTab;

  /// Home configuration setting - upper bound of grid columns per orientation; narrow screens use fewer
  ///
  /// In en, this message translates to:
  /// **'Max grid columns'**
  String get homeConfigGridColumns;

  /// Home configuration orientation label - portrait
  ///
  /// In en, this message translates to:
  /// **'Portrait'**
  String get homeConfigPortrait;

  /// Home configuration orientation label - landscape
  ///
  /// In en, this message translates to:
  /// **'Landscape'**
  String get homeConfigLandscape;

  /// Home configuration tab visibility state - visible
  ///
  /// In en, this message translates to:
  /// **'Visible'**
  String get homeConfigVisible;

  /// Home configuration tab visibility state - hidden
  ///
  /// In en, this message translates to:
  /// **'Hidden'**
  String get homeConfigHidden;

  /// live room detail and stream
  ///
  /// In en, this message translates to:
  /// **'Loading live room'**
  String get liveRoomLoading;

  /// Live room screen app bar title
  ///
  /// In en, this message translates to:
  /// **'Live'**
  String get liveScreenTitle;

  /// live room detail and stream
  ///
  /// In en, this message translates to:
  /// **'Failed to load live room'**
  String get liveRoomError;

  /// live room detail and stream
  ///
  /// In en, this message translates to:
  /// **'Failed to load live stream'**
  String get liveStreamError;

  /// player placeholder when the source has no live stream capability
  ///
  /// In en, this message translates to:
  /// **'This source doesn\'t support live playback'**
  String get liveStreamUnsupported;

  /// live room detail and stream
  ///
  /// In en, this message translates to:
  /// **'watching'**
  String get liveViewers;

  /// live room badge when the anchor is no longer live
  ///
  /// In en, this message translates to:
  /// **'Stream ended'**
  String get liveRoomEnded;

  /// Header for recent search history list
  ///
  /// In en, this message translates to:
  /// **'Recent searches'**
  String get recentSearches;

  /// Button to clear all search history
  ///
  /// In en, this message translates to:
  /// **'Clear all search history'**
  String get clearAllSearchHistory;

  /// Tooltip and button label for clearing the whole local watch history
  ///
  /// In en, this message translates to:
  /// **'Clear all watch history'**
  String get clearAllWatchHistory;

  /// Dialog title for confirming clearing the whole watch history
  ///
  /// In en, this message translates to:
  /// **'Clear all watch history?'**
  String get clearWatchHistoryConfirm;

  /// Dialog message for confirming clearing the whole watch history
  ///
  /// In en, this message translates to:
  /// **'This removes every entry from your watch history. The action cannot be undone.'**
  String get clearWatchHistoryMessage;

  /// Snack bar shown after a single history entry is deleted
  ///
  /// In en, this message translates to:
  /// **'Removed from history'**
  String get historyItemRemoved;

  /// Snack bar shown after the whole watch history is cleared
  ///
  /// In en, this message translates to:
  /// **'Watch history cleared'**
  String get watchHistoryCleared;

  /// Empty state when there is no search history
  ///
  /// In en, this message translates to:
  /// **'No search history yet'**
  String get noSearchHistory;

  /// Dialog title for confirming deletion of a single history item
  ///
  /// In en, this message translates to:
  /// **'Delete \"{p1}\" from history?'**
  String deleteHistoryItemConfirm(String p1);

  /// remote playlist detail page title
  ///
  /// In en, this message translates to:
  /// **'Playlist'**
  String get playlistTitle;

  /// shown when no media source can resolve the playlist route
  ///
  /// In en, this message translates to:
  /// **'The source of this playlist is unavailable'**
  String get playlistSourceUnavailable;

  /// empty state for a playlist without videos
  ///
  /// In en, this message translates to:
  /// **'This playlist has no videos yet'**
  String get playlistEmpty;

  /// placeholder when the playlist has no description
  ///
  /// In en, this message translates to:
  /// **'No description'**
  String get playlistDescriptionUnavailable;

  /// number of videos advertised by the playlist
  ///
  /// In en, this message translates to:
  /// **'{count} videos'**
  String playlistItemCount(String count);

  /// button that fetches every page of the playlist
  ///
  /// In en, this message translates to:
  /// **'Fetch all'**
  String get playlistFetchAll;

  /// progress shown while fetching all playlist pages
  ///
  /// In en, this message translates to:
  /// **'Fetched {count}'**
  String playlistFetchAllProgress(String count);

  /// progress shown after every playlist page was fetched
  ///
  /// In en, this message translates to:
  /// **'Fetched all {count} videos'**
  String playlistFetchAllDone(String count);

  /// progress shown when fetching all pages was interrupted
  ///
  /// In en, this message translates to:
  /// **'Fetched {count} videos before the fetch stopped'**
  String playlistFetchAllPartial(String count);

  /// Settings group and subpage title - notifications
  ///
  /// In en, this message translates to:
  /// **'Notifications'**
  String get settingsNotifications;

  /// Toggle for feed update notifications
  ///
  /// In en, this message translates to:
  /// **'Feed update notifications'**
  String get feedUpdateNotifications;

  /// Subtitle for feed update notifications toggle
  ///
  /// In en, this message translates to:
  /// **'Notify when new feed items are detected'**
  String get feedUpdateNotificationsSubtitle;

  /// Setting for minimum new items to trigger notification
  ///
  /// In en, this message translates to:
  /// **'Notification threshold'**
  String get feedUpdateThreshold;

  /// Subtitle for notification threshold setting
  ///
  /// In en, this message translates to:
  /// **'Only notify when new items reach this count'**
  String get feedUpdateThresholdSubtitle;

  /// Threshold option with count
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 item} other{{count} items}}'**
  String feedUpdateThresholdOption(int count);

  /// Threshold option to disable notifications
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get feedUpdateThresholdOff;

  /// App bar title of the subscription feed
  ///
  /// In en, this message translates to:
  /// **'Subscription feed'**
  String get feedTitle;

  /// Tooltip of the source filter button on the unified subscription feed
  ///
  /// In en, this message translates to:
  /// **'Filter by source'**
  String get feedFilterBySource;

  /// Source filter entry that shows entries from every source
  ///
  /// In en, this message translates to:
  /// **'All sources'**
  String get feedFilterAll;

  /// Feed entry type label - video content
  ///
  /// In en, this message translates to:
  /// **'Video'**
  String get feedEntryTypeVideo;

  /// Feed entry type label - article content
  ///
  /// In en, this message translates to:
  /// **'Article'**
  String get feedEntryTypeArticle;

  /// Feed entry type label - image and text post content
  ///
  /// In en, this message translates to:
  /// **'Post'**
  String get feedEntryTypePost;

  /// Feed entry type label - unsupported type degraded to a copyable link
  ///
  /// In en, this message translates to:
  /// **'Link'**
  String get feedEntryTypeLink;

  /// Unread entry count badge of a channel group or the feed app bar total
  ///
  /// In en, this message translates to:
  /// **'{count} unread'**
  String feedUnreadCount(int count);

  /// Action that marks every entry of a channel as read
  ///
  /// In en, this message translates to:
  /// **'Mark all as read'**
  String get feedMarkAllRead;

  /// Tooltip of the app bar toggle that hides read entries
  ///
  /// In en, this message translates to:
  /// **'Only unread'**
  String get feedFilterUnreadOnly;

  /// Tooltip of the unread-only toggle while the filter is on
  ///
  /// In en, this message translates to:
  /// **'Show all items'**
  String get feedShowAllEntries;

  /// Entry menu action for an unread entry
  ///
  /// In en, this message translates to:
  /// **'Mark as read'**
  String get feedMarkEntryRead;

  /// Entry menu action for a read entry
  ///
  /// In en, this message translates to:
  /// **'Mark as unread'**
  String get feedMarkEntryUnread;

  /// Tooltip of the per-entry overflow menu
  ///
  /// In en, this message translates to:
  /// **'Entry actions'**
  String get feedEntryActions;

  /// Feed entry detail app bar title while the local entry loads
  ///
  /// In en, this message translates to:
  /// **'Item details'**
  String get feedEntryDetailTitle;

  /// Feed entry detail state when the local entry was cleaned up
  ///
  /// In en, this message translates to:
  /// **'This item is no longer available'**
  String get feedEntryMissing;

  /// Feed entry detail placeholder when the platform provided no excerpt
  ///
  /// In en, this message translates to:
  /// **'No summary is available for this item'**
  String get feedEntryNoSummary;

  /// Feed entry detail notice for articles and posts: the app has no in-app reader
  ///
  /// In en, this message translates to:
  /// **'Full text isn\'t available in the app. Copy the original link to read it in a browser.'**
  String get feedEntryNoInlineContent;

  /// Feed entry detail notice for content types the app cannot render
  ///
  /// In en, this message translates to:
  /// **'This content type isn\'t supported in the app. Copy the original link to view it.'**
  String get feedEntryUnknownType;

  /// Feed entry detail action that opens the platform link
  ///
  /// In en, this message translates to:
  /// **'Open original link'**
  String get feedEntryOpenOriginal;

  /// Feed entry detail action that copies the platform link
  ///
  /// In en, this message translates to:
  /// **'Copy original link'**
  String get feedEntryCopyOriginal;

  /// Feed entry detail action that opens a video entry in the player
  ///
  /// In en, this message translates to:
  /// **'Play in app'**
  String get feedEntryPlayInApp;

  /// Feed entry detail snackbar when bookmark or watch later write fails
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save your change. Try again.'**
  String get feedEntrySaveFailed;

  /// Feed entry detail snackbar when copying the original link fails
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t copy the link. Try again.'**
  String get feedEntryCopyFailed;

  /// Empty state title when the unread-only filter has no matches
  ///
  /// In en, this message translates to:
  /// **'Nothing unread'**
  String get feedNoUnreadTitle;

  /// Empty state description when the unread-only filter has no matches
  ///
  /// In en, this message translates to:
  /// **'Everything in this timeline is read'**
  String get feedNoUnreadDescription;

  /// List footer button that loads the next page of the subscription feed
  ///
  /// In en, this message translates to:
  /// **'Load more'**
  String get feedLoadMore;

  /// App bar action that marks every entry of every source as read
  ///
  /// In en, this message translates to:
  /// **'Mark everything as read'**
  String get feedMarkAllSourcesRead;

  /// Tooltip that expands a collapsed channel group
  ///
  /// In en, this message translates to:
  /// **'Expand {channel}'**
  String feedExpandChannel(String channel);

  /// Tooltip that collapses an expanded channel group
  ///
  /// In en, this message translates to:
  /// **'Collapse {channel}'**
  String feedCollapseChannel(String channel);

  /// Empty state title of the subscription feed
  ///
  /// In en, this message translates to:
  /// **'No subscription updates yet'**
  String get feedEmptyTitle;

  /// Empty state description of the subscription feed
  ///
  /// In en, this message translates to:
  /// **'New posts from channels you follow will appear here'**
  String get feedEmptyDescription;

  /// Title of the system notification shown when the subscription feed grows past the threshold
  ///
  /// In en, this message translates to:
  /// **'New feed items'**
  String get feedUpdateNotificationTitle;

  /// Body of the feed update notification; {count} is the number of new unread entries
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 new item in your feed} other{{count} new items in your feed}}'**
  String feedUpdateNotificationBody(int count);

  /// Shown on a creator page when the source cannot list channel videos
  ///
  /// In en, this message translates to:
  /// **'This source has no channel videos'**
  String get channelVideosUnsupported;

  /// Shown on a creator page when the channel has no uploaded videos
  ///
  /// In en, this message translates to:
  /// **'No videos yet'**
  String get channelVideosEmpty;

  /// Creator-page tab that lists the channel's playlists (seasons)
  ///
  /// In en, this message translates to:
  /// **'Playlists'**
  String get channelTabPlaylists;

  /// Settings section header - tabs shown on the channel page
  ///
  /// In en, this message translates to:
  /// **'Channel page tabs'**
  String get settingsChannelTabs;

  /// Channel settings switch - show the video tab on the channel page
  ///
  /// In en, this message translates to:
  /// **'Show video tab'**
  String get channelTabVideosVisibility;

  /// Channel settings switch - show the playlists tab on the channel page
  ///
  /// In en, this message translates to:
  /// **'Show playlists tab'**
  String get channelTabPlaylistsVisibility;

  /// Subtitle for the channel page tab visibility switches
  ///
  /// In en, this message translates to:
  /// **'Hidden tabs are removed from the channel page'**
  String get settingsChannelTabVisibilitySubtitle;

  /// Shown on a creator page when the channel has no playlists
  ///
  /// In en, this message translates to:
  /// **'No playlists yet'**
  String get channelPlaylistsEmpty;

  /// Sleep timer action that pauses playback and closes the player when the countdown ends
  ///
  /// In en, this message translates to:
  /// **'Close player'**
  String get sleepTimerActionExitPlayerLabel;

  /// Sleep timer picker section heading for the duration list
  ///
  /// In en, this message translates to:
  /// **'Duration'**
  String get sleepTimerDuration;

  /// Title of the system notification shown one minute before the sleep timer stops playback
  ///
  /// In en, this message translates to:
  /// **'Sleep timer'**
  String get sleepTimerEndingSoonTitle;

  /// Body of the system notification shown one minute before the sleep timer stops playback
  ///
  /// In en, this message translates to:
  /// **'Playback stops in 1 minute'**
  String get sleepTimerEndingSoonBody;

  /// Android notification channel name for the sleep timer, shown in system settings
  ///
  /// In en, this message translates to:
  /// **'Sleep timer'**
  String get sleepTimerChannelName;

  /// Android notification channel description for the sleep timer, shown in system settings
  ///
  /// In en, this message translates to:
  /// **'Warns one minute before playback stops'**
  String get sleepTimerChannelDescription;

  /// Local library - action that opens the favorites picker to add them to this playlist
  ///
  /// In en, this message translates to:
  /// **'Add from favorites'**
  String get addFromFavorites;

  /// Search page - tooltip and accessibility label of the options menu next to the search field
  ///
  /// In en, this message translates to:
  /// **'Search options'**
  String get searchOptions;

  /// Search options menu - toggle that focuses the search field and opens the keyboard when the search page is entered
  ///
  /// In en, this message translates to:
  /// **'Auto-expand keyboard'**
  String get autoExpandSearchKeyboard;

  /// Feed app bar button - refreshes every subscribed source; the app bar is the only refresh entry point on desktop
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get feedRefresh;

  /// Home feed - first page of the selected feed is loading; announced to screen readers through the skeleton's live region
  ///
  /// In en, this message translates to:
  /// **'Loading feed'**
  String get feedLoadingFirstPage;

  /// Feed refresh status strip - a foreground refresh is running
  ///
  /// In en, this message translates to:
  /// **'Refreshing'**
  String get feedRefreshInProgress;

  /// Feed refresh status strip - the refresh finished with nothing new
  ///
  /// In en, this message translates to:
  /// **'Already up to date'**
  String get feedRefreshUpToDate;

  /// Feed refresh status strip - the refresh added new entries
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 new item} other{{count} new items}}'**
  String feedRefreshUpdated(int count);

  /// Feed refresh status strip - how many sources failed during the last refresh
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 source failed to refresh} other{{count} sources failed to refresh}}'**
  String feedRefreshPartialFailure(int count);

  /// Feed refresh status strip - when the feed last gained new content
  ///
  /// In en, this message translates to:
  /// **'Last updated {time}'**
  String feedRefreshLastUpdated(String time);

  /// Feed refresh status strip - retry button for one failed source
  ///
  /// In en, this message translates to:
  /// **'Retry {source}'**
  String feedRefreshRetrySource(String source);

  /// Snack bar shown when retrying a failed source fails again
  ///
  /// In en, this message translates to:
  /// **'Still couldn\'t refresh. Try again later.'**
  String get feedRefreshRetryFailed;

  /// Home discovery feed - empty state when every loaded item is hidden by local content filter rules
  ///
  /// In en, this message translates to:
  /// **'All items in this feed are hidden by your content filter rules.'**
  String get feedFilteredEmpty;

  /// Search results - empty state when every loaded result is hidden by local content filter rules
  ///
  /// In en, this message translates to:
  /// **'All results are hidden by your content filter rules.'**
  String get searchResultsFiltered;

  /// Video detail related recommendations - state when every loaded recommendation is hidden by local content filter rules
  ///
  /// In en, this message translates to:
  /// **'All recommendations are hidden by your content filter rules.'**
  String get recommendationsFiltered;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'zh'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'zh':
      return AppLocalizationsZh();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
