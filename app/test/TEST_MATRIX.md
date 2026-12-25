# 测试分类矩阵

每个 `*_test.dart` 按其**实际行为**（而非目录）归入六类。
本文件由 `tool/test_matrix.py --report` 生成，勿手改；
改分类请改脚本内的 `TEST_MATRIX` 映射后重新生成。

| 分类 | 文件数 |
|------|--------|
| unit | 143 |
| widget | 101 |
| golden | 8 |
| contract | 21 |
| integration | 2 |
| performance | 0 |
| **合计** | **275** |

## 分类定义

- **unit**：纯 Dart 逻辑，`test()` 驱动，不 pump widget
- **widget**：`testWidgets` + `WidgetTester`，无 golden 断言
- **golden**：alchemist `goldenTest()` 场景，断言像素基线
- **contract**：护栏/契约类——硬编码文案、字体子集、设计令牌、
  fixture 映射表、路由表结构等跨文件结构约束
- **integration**：跨层组合（app 启动接线、全壳冒烟）
- **performance**：帧率/耗时基准（当前无文件）

## unit（143）

- `app/test/data/local_library_repository_test.dart`
- `app/test/player/danmaku_settings_test.dart`
- `app/test/data/repository/channel_videos_repository_test.dart`
- `app/test/data/repository/creator_profile_repository_test.dart`
- `app/test/data/repository/danmaku_repository_test.dart`
- `app/test/data/repository/feed_repository_test.dart`
- `app/test/data/repository/playlist_content_repository_test.dart`
- `app/test/data/repository/video_comment_repository_test.dart`
- `app/test/data/repository/video_detail_repository_test.dart`
- `app/test/database/app_database_test.dart`
- `app/test/database/bookmarks_dao_test.dart`
- `app/test/database/feed_dao_test.dart`
- `app/test/database/local_media_key_test.dart`
- `app/test/database/local_playlist_migration_test.dart`
- `app/test/database/playlists_dao_test.dart`
- `app/test/database/subscriptions_dao_test.dart`
- `app/test/database/watch_later_dao_test.dart`
- `app/test/datastore/media_history_settings_test.dart`
- `app/test/datastore/preferences_data_source_test.dart`
- `app/test/domain/data_source_config_test.dart`
- `app/test/domain/effective_source_capabilities_test.dart`
- `app/test/domain/feed_load_manager_test.dart`
- `app/test/domain/get_recent_search_queries_use_case_test.dart`
- `app/test/domain/get_search_contents_use_case_test.dart`
- `app/test/domain/media_source_selection_test.dart`
- `app/test/domain/paged_request_test.dart`
- `app/test/domain/sleep_timer_notifier_test.dart`
- `app/test/feature/comment_emote_test.dart`
- `app/test/feature/feed/feed_cubit_test.dart`
- `app/test/feature/feed/feed_entry_detail_cubit_test.dart`
- `app/test/feature/feed/feed_entry_type_test.dart`
- `app/test/feature/home/home_config_test.dart`
- `app/test/feature/home/home_state_test.dart`
- `app/test/feature/media_library/media_history_cubit_test.dart`
- `app/test/feature/notification/feed_opened_routing_test.dart`
- `app/test/feature/notification/feed_update_notifier_test.dart`
- `app/test/feature/notification/notification_presenter_support_test.dart`
- `app/test/feature/notification/sleep_timer_notifier_test.dart`
- `app/test/feature/search/search_filter_preferences_test.dart`
- `app/test/feature/search/search_result_bloc_test.dart`
- `app/test/feature/search_state_test.dart`
- `app/test/feature/setting/channel_tab_settings_test.dart`
- `app/test/feature/space/channel_playlists_cubit_test.dart`
- `app/test/feature/space/channel_videos_cubit_test.dart`
- `app/test/player/danmaku_lane_test.dart`
- `app/test/player/danmaku_incremental_timeline_test.dart`
- `app/test/player/danmaku_painter_test.dart`
- `app/test/feature/video/media_stream_bloc_test.dart`
- `app/test/feature/video/video_info_formatters_test.dart`
- `app/test/player/media_edl_test.dart`
- `app/test/player/media_playback_controller_test.dart`
- `app/test/player/playback_error_handler_test.dart`
- `app/test/player/playback_error_test.dart`
- `app/test/player/playback_queue_test.dart`
- `app/test/player/video_aspect_ratio_test.dart`
- `app/test/feature/video/probe_test.dart`
- `app/test/feature/video_bloc_test.dart`
- `app/test/l10n/compact_count_test.dart`
- `app/test/layout_breakpoints_test.dart`
- `app/test/platform/window_setup_test.dart`
- `app/test/providers/cross_source_feed_loader_test.dart`
- `app/test/providers/media_sources_provider_test.dart`
- `app/test/routing/search_focus_controller_test.dart`
- `app/test/utils/command_test.dart`
- `app/test/utils/platform_info_test.dart`
- `app/test/utils/text_test.dart`
- `packages/bilibili/bpi/test/api_interceptor_test.dart`
- `packages/bilibili/bpi/test/api_result_test.dart`
- `packages/bilibili/bpi/test/bangumi_play_url_test.dart`
- `packages/bilibili/bpi/test/bangumi_play_url_v2_test.dart`
- `packages/bilibili/bpi/test/bangumi_season_test.dart`
- `packages/bilibili/bpi/test/bili_device_fingerprint_test.dart`
- `packages/bilibili/bpi/test/bounded_zlib_test.dart`
- `packages/bilibili/bpi/test/danmaku_test.dart`
- `packages/bilibili/bpi/test/danmaku_ws/danmaku_frame_decoder_test.dart`
- `packages/bilibili/bpi/test/danmaku_ws/danmaku_message_test.dart`
- `packages/bilibili/bpi/test/danmaku_ws/live_danmaku_ws_client_test.dart`
- `packages/bilibili/bpi/test/danmaku_ws/packet_test.dart`
- `packages/bilibili/bpi/test/error_interceptor_test.dart`
- `packages/bilibili/bpi/test/from_json_test.dart`
- `packages/bilibili/bpi/test/home_feed_test.dart`
- `packages/bilibili/bpi/test/live_danmaku_test.dart`
- `packages/bilibili/bpi/test/live_recommended_rooms_test.dart`
- `packages/bilibili/bpi/test/live_room_base_info_test.dart`
- `packages/bilibili/bpi/test/live_room_detail_test.dart`
- `packages/bilibili/bpi/test/live_room_play_info_test.dart`
- `packages/bilibili/bpi/test/live_status_by_uids_test.dart`
- `packages/bilibili/bpi/test/play_url_test.dart`
- `packages/bilibili/bpi/test/player_v2_test.dart`
- `packages/bilibili/bpi/test/playlist_content_test.dart`
- `packages/bilibili/bpi/test/playlist_list_test.dart`
- `packages/bilibili/bpi/test/popular_feed_test.dart`
- `packages/bilibili/bpi/test/ranking_feed_test.dart`
- `packages/bilibili/bpi/test/reply_pagination_test.dart`
- `packages/bilibili/bpi/test/risk_control_interceptor_test.dart`
- `packages/bilibili/bpi/test/search_risk_control_test.dart`
- `packages/bilibili/bpi/test/series_archives_test.dart`
- `packages/bilibili/bpi/test/support/fixtures_test.dart`
- `packages/bilibili/bpi/test/token_manager_test.dart`
- `packages/bilibili/bpi/test/user_articles_test.dart`
- `packages/bilibili/bpi/test/user_card_test.dart`
- `packages/bilibili/bpi/test/user_videos_risk_control_test.dart`
- `packages/bilibili/bpi/test/video_data_models_test.dart`
- `packages/bilibili/bpi/test/video_parts_test.dart`
- `packages/bilibili/bpi/test/video_snapshot_test.dart`
- `packages/bilibili/bpi/test/video_tags_test.dart`
- `packages/bilibili/bpi/test/wbi_interceptor_test.dart`
- `packages/bilibili/bpi/test/wbi_utils_test.dart`
- `packages/bilibili/test/bili_channel_playlists_remote_data_source_test.dart`
- `packages/bilibili/test/bili_creator_profile_remote_data_source_test.dart`
- `packages/bilibili/test/bili_live_danmaku_remote_data_source_test.dart`
- `packages/bilibili/test/bili_live_feed_test.dart`
- `packages/bilibili/test/bili_live_room_detail_remote_data_source_test.dart`
- `packages/bilibili/test/bili_live_room_stream_test.dart`
- `packages/bilibili/test/bili_media_stream_test.dart`
- `packages/bilibili/test/bili_playlist_content_remote_data_source_test.dart`
- `packages/bilibili/test/bili_popular_feed_test.dart`
- `packages/bilibili/test/bili_user_articles_remote_data_source_test.dart`
- `packages/bilibili/test/bili_user_videos_remote_data_source_test.dart`
- `packages/bilibili/test/bili_search_remote_data_sources_test.dart`
- `packages/bilibili/test/bili_search_suggest_remote_data_source_test.dart`
- `packages/bilibili/test/bili_url_normalization_test.dart`
- `packages/bilibili/test/bili_video_data_sources_test.dart`
- `packages/bilibili/test/l10n_test.dart`
- `packages/bilibili/test/link/bili_link_resolver_test.dart`
- `packages/bilibili/test/network/model/network_search_result_test.dart`
- `packages/bilibili/test/network/model/network_search_suggest_test.dart`
- `packages/bilibili/test/video_model_test.dart`
- `packages/data/test/danmaku_test.dart`
- `packages/data/test/filter_group_test.dart`
- `packages/data/test/full_playlist_fetcher_test.dart`
- `packages/data/test/link/source_link_test.dart`
- `packages/data/test/search_query_test.dart`
- `packages/data/test/source_capabilities_test.dart`
- `packages/youtube/test/youtube_test.dart`
- `packages/youtube/test/link/youtube_link_resolver_test.dart`
- `packages/youtube/test/youtube_discovery_video_feed_test.dart`
- `packages/youtube/test/youtube_remote_data_sources_test.dart`
- `packages/youtube/test/youtube_search_pagination_test.dart`
- `packages/youtube/ypi/test/from_json_test.dart`
- `packages/youtube/ypi/test/youtube_extra_endpoints_test.dart`
- `packages/youtube/ypi/test/youtube_service_test.dart`
- `packages/youtube/ypi/test/youtube_search_params_test.dart`

## widget（101）

- `app/test/feature/appearance_settings_screen_test.dart`
- `app/test/player/danmaku_settings_sheet_test.dart`
- `app/test/feature/app_search_anchor_test.dart`
- `app/test/feature/filter_bar_test.dart`
- `app/test/feature/history_settings_screen_test.dart`
- `app/test/feature/l10n_locale_resolution_test.dart`
- `app/test/feature/feed/feed_channel_header_test.dart`
- `app/test/feature/feed/feed_entry_detail_screen_test.dart`
- `app/test/feature/feed/feed_entry_tile_test.dart`
- `app/test/feature/feed/feed_refresh_status_test.dart`
- `app/test/feature/feed/feed_screen_test.dart`
- `app/test/feature/notification/feed_notification_listener_test.dart`
- `app/test/feature/home/feed_title_localization_test.dart`
- `app/test/feature/home/home_config_editor_screen_test.dart`
- `app/test/feature/home/home_screen_app_bar_test.dart`
- `app/test/feature/home/live_feed_section_test.dart`
- `app/test/feature/home/video_feed_section_test.dart`
- `app/test/feature/home_bloc_test.dart`
- `app/test/feature/home_filter_tabs_test.dart`
- `app/test/feature/search/search_screen_test.dart`
- `app/test/ui/media_source_selector_test.dart`
- `app/test/feature/live/live_danmaku_overlay_test.dart`
- `app/test/feature/video/avatar_image_test.dart`
- `app/test/feature/video/comment_item_test.dart`
- `app/test/feature/video/danmaku_overlay_test.dart`
- `app/test/feature/live/live_quality_chip_test.dart`
- `app/test/feature/live/live_playback_error_overlay_test.dart`
- `app/test/feature/live/live_screen_test.dart`
- `app/test/feature/library_settings_screen_test.dart`
- `app/test/feature/live_bloc_test.dart`
- `app/test/feature/media_library/library_scope_bar_test.dart`
- `app/test/feature/media_library/local_library_screen_test.dart`
- `app/test/feature/not_found/not_found_screen_test.dart`
- `app/test/feature/media_library/media_library_screen_test.dart`
- `app/test/feature/media_library/playlist_picker_test.dart`
- `app/test/feature/not_found_screen_test.dart`
- `app/test/feature/notification_settings_screen_test.dart`
- `app/test/feature/playlist/playlist_screen_test.dart`
- `app/test/feature/player_settings_screen_test.dart`
- `app/test/feature/search/active_filter_chips_test.dart`
- `app/test/feature/search/app_search_anchor_history_test.dart`
- `app/test/feature/search/search_result_screen_filters_test.dart`
- `app/test/feature/search/search_result_screen_test.dart`
- `app/test/feature/search/sort_bar_test.dart`
- `app/test/feature/search_result_test.dart`
- `app/test/feature/search_screen_test.dart`
- `app/test/feature/setting/channel_settings_screen_test.dart`
- `app/test/feature/setting_screen_test.dart`
- `app/test/feature/space/space_screen_test.dart`
- `app/test/feature/video/playback_queue_sheet_test.dart`
- `app/test/feature/video/playback_speed_chip_test.dart`
- `app/test/feature/video/player_gesture_layer_test.dart`
- `app/test/feature/video/player_keyboard_shortcuts_test.dart`
- `app/test/feature/video/quality_picker_chip_test.dart`
- `app/test/feature/video/sleep_timer_chip_test.dart`
- `app/test/feature/video/action_buttons_section_test.dart`
- `app/test/feature/video/creator_profile_section_test.dart`
- `app/test/feature/video/video_description_text_test.dart`
- `app/test/feature/video/video_info_view_chapters_test.dart`
- `app/test/feature/video/video_info_view_queue_test.dart`
- `app/test/feature/video/video_player_placeholder_test.dart`
- `app/test/feature/video/compact_controls_test.dart`
- `app/test/feature/video/video_player_test.dart`
- `app/test/feature/video/video_failure_panel_test.dart`
- `app/test/feature/video/video_screen_test.dart`
- `app/test/feature/video_comments_view_test.dart`
- `app/test/feature/video_error_masking_test.dart`
- `app/test/feature/video_info_view_test.dart`
- `app/test/providers/bloc_providers_test.dart`
- `app/test/providers/repo_providers_test.dart`
- `app/test/providers/service_source_providers_test.dart`
- `app/test/providers/source_localization_provider_test.dart`
- `app/test/routing/app_nav_destinations_test.dart`
- `app/test/routing/app_navigation_shell_test.dart`
- `app/test/routing/pop_or_go_test.dart`
- `app/test/routing/route_data_build_test.dart`
- `app/test/routing/router_deep_link_test.dart`
- `app/test/routing/router_resolve_source_test.dart`
- `app/test/routing/router_search_focus_test.dart`
- `app/test/routing/router_settings_test.dart`
- `app/test/routing/router_test.dart`
- `app/test/routing/source_link_navigation_test.dart`
- `app/test/routing/video_queue_route_test.dart`
- `app/test/ui/app_scroll_behavior_test.dart`
- `app/test/ui/app_text_scale_test.dart`
- `app/test/ui/creator_profile_item_test.dart`
- `app/test/ui/creator_subscribe_button_test.dart`
- `app/test/ui/horizontal_wheel_scroll_test.dart`
- `app/test/ui/loading_list_scaffold_test.dart`
- `app/test/ui/metadata_line_test.dart`
- `app/test/ui/rate_limit_retry_test.dart`
- `app/test/ui/common/empty_state_test.dart`
- `app/test/ui/common/feed_status_view_test.dart`
- `app/test/ui/common/name_input_dialog_test.dart`
- `app/test/ui/common/setting_tiles_test.dart`
- `app/test/ui/common/quality_chip_test.dart`
- `app/test/ui/common/scroll_safe_center_test.dart`
- `app/test/ui/common/sliver_width_builder_test.dart`
- `app/test/ui/video_actions_sheet_test.dart`
- `app/test/ui/video_card_test.dart`
- `packages/bilibili/test/widget_test.dart`

## golden（8）

- `app/test/golden/creator_profile_item_golden_test.dart`
- `app/test/golden/dark_theme_golden_test.dart`
- `app/test/golden/filter_bar_golden_test.dart`
- `app/test/golden/home_screen_golden_test.dart`
- `app/test/golden/not_found_screen_golden_test.dart`
- `app/test/golden/video_card_golden_test.dart`
- `app/test/golden/video_feed_section_golden_test.dart`
- `app/test/golden/video_info_view_golden_test.dart`

## contract（21）

- `app/test/architecture/feature_dependency_test.dart`
- `app/test/architecture/raw_capability_access_test.dart`
- `app/test/architecture/shared_module_dependency_test.dart`
- `app/test/golden/golden_font_contract_test.dart`
- `app/test/golden/hardcoded_copy_test.dart`
- `app/test/l10n/localization_contract_test.dart`
- `app/test/packages/package_boundaries_test.dart`
- `app/test/design/app_style_test.dart`
- `app/test/design/hardcoded_font_size_test.dart`
- `app/test/design/contrast_test.dart`
- `app/test/design/hardcoded_color_test.dart`
- `app/test/design/hardcoded_icon_test.dart`
- `app/test/design/palette_test.dart`
- `app/test/design/theme_wrapper_test.dart`
- `app/test/design/token_wiring_test.dart`
- `app/test/platform/android_splash_contract_test.dart`
- `app/test/routing/router_security_test.dart`
- `app/test/routing/router_structure_test.dart`
- `app/test/ui/ui_layer_imports_test.dart`
- `packages/bilibili/bpi/test/doc_guardrail_test.dart`
- `packages/youtube/ypi/test/doc_guardrail_test.dart`

## integration（2）

- `app/test/main_test.dart`
- `app/test/widget_test.dart`

## performance（0）

当前无文件。新增性能基准测试后在此登记。
