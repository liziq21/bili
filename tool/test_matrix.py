#!/usr/bin/env python3
"""Test classification matrix for the bili repo.

Maps every ``*_test.dart`` file to one of six semantic categories. CI uses
this mapping only as a completeness check and generated inventory; package
selection and execution are delegated to Flutter's ``flutter_plugin_tools``.

  --check                  Fail if a discovered Package has no test suite or
                           explicit exception, any test file is unclassified,
                           any mapping entry is stale, or the report is stale.
  --report [PATH]          Write the human-readable matrix document
                           (default: app/test/TEST_MATRIX.md).
  --files CATEGORY --area A --rel BASE
                           Print a local category file list (legacy utility;
                           not used by CI execution).
  --summary MATRIX_DIR     Aggregate legacy per-category lcov + JSON reports
                           into a summary table and summary.md; not used by CI.

Categories describe what the test actually does, not where it lives:

  unit         pure Dart logic driven by test(), no widget pumping
  widget       testWidgets/WidgetTester, no golden assertions
  golden       alchemist goldenTest() scenarios asserting pixels
  contract     guardrails: structural constraints across the codebase
               (hardcoded copy, font subset, design tokens, fixture
               mapping tables, routing table integrity)
  integration  cross-layer composition (app bootstrap, full-shell smoke)
  performance  frame-time/benchmark suites (currently none)

Usage:
    python3 tool/test_matrix.py --check
    python3 tool/test_matrix.py --report
    python3 tool/test_matrix.py --files unit --area app --rel app
    python3 tool/test_matrix.py --summary test-matrix
"""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

CATEGORIES = ['unit', 'widget', 'golden', 'contract', 'integration',
              'performance']

# Generated document that must match the mapping; --check verifies it.
REPORT_REL = 'app/test/TEST_MATRIX.md'

# Repo-relative test file paths, grouped by category. Single source of
# truth for the generated inventory and classification completeness check.
TEST_MATRIX = {
    'contract': [
        'app/test/architecture/feature_dependency_test.dart',
        'app/test/architecture/shared_module_dependency_test.dart',
        'app/test/golden/golden_font_contract_test.dart',
        'app/test/golden/hardcoded_copy_test.dart',
        'app/test/l10n/localization_contract_test.dart',
        'app/test/packages/package_boundaries_test.dart',
        'app/test/design/app_style_test.dart',
        'app/test/design/hardcoded_font_size_test.dart',
        'app/test/design/contrast_test.dart',
        'app/test/design/hardcoded_color_test.dart',
        'app/test/design/hardcoded_icon_test.dart',
        'app/test/design/palette_test.dart',
        'app/test/design/theme_wrapper_test.dart',
        'app/test/design/token_wiring_test.dart',
        'app/test/platform/android_splash_contract_test.dart',
        'app/test/routing/router_security_test.dart',
        'app/test/routing/router_structure_test.dart',
        'app/test/ui/ui_layer_imports_test.dart',
        'packages/bilibili/bpi/test/doc_guardrail_test.dart',
        'packages/youtube/ypi/test/doc_guardrail_test.dart',
    ],
    'golden': [
        'app/test/golden/creator_profile_item_golden_test.dart',
        'app/test/golden/dark_theme_golden_test.dart',
        'app/test/golden/filter_bar_golden_test.dart',
        'app/test/golden/home_screen_golden_test.dart',
        'app/test/golden/not_found_screen_golden_test.dart',
        'app/test/golden/video_card_golden_test.dart',
        'app/test/golden/video_feed_section_golden_test.dart',
        'app/test/golden/video_info_view_golden_test.dart',
    ],
    'integration': [
        'app/test/main_test.dart',
        'app/test/widget_test.dart',
    ],
    'widget': [
        'app/test/feature/appearance_settings_screen_test.dart',
        'app/test/player/danmaku_settings_sheet_test.dart',
        'app/test/feature/app_search_anchor_test.dart',
        'app/test/feature/filter_bar_test.dart',
        'app/test/feature/history_settings_screen_test.dart',
        'app/test/feature/l10n_locale_resolution_test.dart',
        'app/test/feature/feed/feed_channel_header_test.dart',
        'app/test/feature/feed/feed_entry_detail_screen_test.dart',
        'app/test/feature/feed/feed_entry_tile_test.dart',
        'app/test/feature/feed/feed_refresh_status_test.dart',
        'app/test/feature/feed/feed_screen_test.dart',
        'app/test/feature/notification/feed_notification_listener_test.dart',
        'app/test/feature/home/feed_title_localization_test.dart',
        'app/test/feature/home/home_config_editor_screen_test.dart',
        'app/test/feature/home/home_screen_app_bar_test.dart',
        'app/test/feature/home/live_feed_section_test.dart',
        'app/test/feature/home/video_feed_section_test.dart',
        'app/test/feature/home_bloc_test.dart',
        'app/test/feature/home_filter_tabs_test.dart',
        'app/test/feature/search/search_screen_test.dart',
        'app/test/ui/media_source_selector_test.dart',
        'app/test/feature/live/live_danmaku_overlay_test.dart',
        'app/test/feature/video/avatar_image_test.dart',
        'app/test/feature/video/comment_item_test.dart',
        'app/test/feature/video/danmaku_overlay_test.dart',
        'app/test/feature/live/live_quality_chip_test.dart',
        'app/test/feature/live/live_playback_error_overlay_test.dart',
        'app/test/feature/live/live_screen_test.dart',
        'app/test/feature/library_settings_screen_test.dart',
        'app/test/feature/live_bloc_test.dart',
        'app/test/feature/media_library/library_scope_bar_test.dart',
        'app/test/feature/media_library/local_library_screen_test.dart',
        'app/test/feature/not_found/not_found_screen_test.dart',
        'app/test/feature/media_library/media_library_screen_test.dart',
        'app/test/feature/media_library/playlist_picker_test.dart',
        'app/test/feature/not_found_screen_test.dart',
        'app/test/feature/notification_settings_screen_test.dart',
        'app/test/feature/playlist/playlist_screen_test.dart',
        'app/test/feature/player_settings_screen_test.dart',
        'app/test/feature/search/active_filter_chips_test.dart',
        'app/test/feature/search/app_search_anchor_history_test.dart',
        'app/test/feature/search/search_result_screen_filters_test.dart',
        'app/test/feature/search/search_result_screen_test.dart',
        'app/test/feature/search/sort_bar_test.dart',
        'app/test/feature/search_result_test.dart',
        'app/test/feature/search_screen_test.dart',
        'app/test/feature/setting/channel_settings_screen_test.dart',
        'app/test/feature/setting_screen_test.dart',
        'app/test/feature/space/space_screen_test.dart',
        'app/test/feature/video/playback_queue_sheet_test.dart',
        'app/test/feature/video/playback_speed_chip_test.dart',
        'app/test/feature/video/player_gesture_layer_test.dart',
        'app/test/feature/video/player_keyboard_shortcuts_test.dart',
        'app/test/feature/video/quality_picker_chip_test.dart',
        'app/test/feature/video/sleep_timer_chip_test.dart',
        'app/test/feature/video/action_buttons_section_test.dart',
        'app/test/feature/video/creator_profile_section_test.dart',
        'app/test/feature/video/video_description_text_test.dart',
        'app/test/feature/video/video_info_view_chapters_test.dart',
        'app/test/feature/video/video_info_view_queue_test.dart',
        'app/test/feature/video/video_player_placeholder_test.dart',
        'app/test/feature/video/compact_controls_test.dart',
        'app/test/feature/video/video_player_test.dart',
        'app/test/feature/video/video_failure_panel_test.dart',
        'app/test/feature/video/video_screen_test.dart',
        'app/test/feature/video_comments_view_test.dart',
        'app/test/feature/video_error_masking_test.dart',
        'app/test/feature/video_info_view_test.dart',
        'app/test/providers/bloc_providers_test.dart',
        'app/test/providers/repo_providers_test.dart',
        'app/test/providers/service_source_providers_test.dart',
        'app/test/providers/source_localization_provider_test.dart',
        'app/test/routing/app_nav_destinations_test.dart',
        'app/test/routing/app_navigation_shell_test.dart',
        'app/test/routing/pop_or_go_test.dart',
        'app/test/routing/route_data_build_test.dart',
        'app/test/routing/router_deep_link_test.dart',
        'app/test/routing/router_resolve_source_test.dart',
        'app/test/routing/router_search_focus_test.dart',
        'app/test/routing/router_settings_test.dart',
        'app/test/routing/router_test.dart',
        'app/test/routing/source_link_navigation_test.dart',
        'app/test/routing/video_queue_route_test.dart',
        'app/test/ui/app_scroll_behavior_test.dart',
        'app/test/ui/app_text_scale_test.dart',
        'app/test/ui/creator_profile_item_test.dart',
        'app/test/ui/creator_subscribe_button_test.dart',
        'app/test/ui/horizontal_wheel_scroll_test.dart',
        'app/test/ui/loading_list_scaffold_test.dart',
        'app/test/ui/metadata_line_test.dart',
        'app/test/ui/rate_limit_retry_test.dart',
        'app/test/ui/common/empty_state_test.dart',
        'app/test/ui/common/feed_status_view_test.dart',
        'app/test/ui/common/name_input_dialog_test.dart',
        'app/test/ui/common/setting_tiles_test.dart',
        'app/test/ui/common/quality_chip_test.dart',
        'app/test/ui/common/scroll_safe_center_test.dart',
        'app/test/ui/common/sliver_width_builder_test.dart',
        'app/test/ui/video_actions_sheet_test.dart',
        'app/test/ui/video_card_test.dart',
        'packages/bilibili/test/widget_test.dart',
    ],
    'unit': [
        'app/test/data/local_library_repository_test.dart',
        'app/test/player/danmaku_settings_test.dart',
        'app/test/data/repository/channel_videos_repository_test.dart',
        'app/test/data/repository/creator_profile_repository_test.dart',
        'app/test/data/repository/feed_repository_test.dart',
        'app/test/data/repository/playlist_content_repository_test.dart',
        'app/test/data/repository/video_comment_repository_test.dart',
        'app/test/data/repository/video_detail_repository_test.dart',
        'app/test/database/app_database_test.dart',
        'app/test/database/bookmarks_dao_test.dart',
        'app/test/database/feed_dao_test.dart',
        'app/test/database/local_media_key_test.dart',
        'app/test/database/local_playlist_migration_test.dart',
        'app/test/database/playlists_dao_test.dart',
        'app/test/database/subscriptions_dao_test.dart',
        'app/test/database/watch_later_dao_test.dart',
        'app/test/datastore/media_history_settings_test.dart',
        'app/test/datastore/preferences_data_source_test.dart',
        'app/test/domain/feed_load_manager_test.dart',
        'app/test/domain/get_recent_search_queries_use_case_test.dart',
        'app/test/domain/get_search_contents_use_case_test.dart',
        'app/test/domain/media_source_selection_test.dart',
        'app/test/domain/paged_request_test.dart',
        'app/test/domain/sleep_timer_notifier_test.dart',
        'app/test/feature/comment_emote_test.dart',
        'app/test/feature/feed/feed_cubit_test.dart',
        'app/test/feature/feed/feed_entry_detail_cubit_test.dart',
        'app/test/feature/feed/feed_entry_type_test.dart',
        'app/test/feature/home/home_config_test.dart',
        'app/test/feature/home/home_state_test.dart',
        'app/test/feature/media_library/media_history_cubit_test.dart',
        'app/test/feature/notification/feed_opened_routing_test.dart',
        'app/test/feature/notification/feed_update_notifier_test.dart',
        'app/test/feature/notification/notification_presenter_support_test.dart',
        'app/test/feature/notification/sleep_timer_notifier_test.dart',
        'app/test/feature/search/search_filter_preferences_test.dart',
        'app/test/feature/search/search_result_bloc_test.dart',
        'app/test/feature/search_state_test.dart',
        'app/test/feature/setting/channel_tab_settings_test.dart',
        'app/test/feature/space/channel_playlists_cubit_test.dart',
        'app/test/feature/space/channel_videos_cubit_test.dart',
        'app/test/player/danmaku_lane_test.dart',
        'app/test/player/danmaku_incremental_timeline_test.dart',
        'app/test/player/danmaku_painter_test.dart',
        'app/test/feature/video/media_stream_bloc_test.dart',
        'app/test/feature/video/video_info_formatters_test.dart',
        'app/test/player/media_edl_test.dart',
        'app/test/player/media_playback_controller_test.dart',
        'app/test/player/playback_error_handler_test.dart',
        'app/test/player/playback_error_test.dart',
        'app/test/player/playback_queue_test.dart',
        'app/test/player/video_aspect_ratio_test.dart',
        'app/test/feature/video/probe_test.dart',
        'app/test/feature/video_bloc_test.dart',
        'app/test/l10n/compact_count_test.dart',
        'app/test/layout_breakpoints_test.dart',
        'app/test/platform/window_setup_test.dart',
        'app/test/providers/cross_source_feed_loader_test.dart',
        'app/test/providers/media_sources_provider_test.dart',
        'app/test/routing/search_focus_controller_test.dart',
        'app/test/utils/command_test.dart',
        'app/test/utils/platform_info_test.dart',
        'app/test/utils/text_test.dart',
        'packages/bilibili/bpi/test/api_interceptor_test.dart',
        'packages/bilibili/bpi/test/api_result_test.dart',
        'packages/bilibili/bpi/test/bangumi_play_url_test.dart',
        'packages/bilibili/bpi/test/bangumi_play_url_v2_test.dart',
        'packages/bilibili/bpi/test/bangumi_season_test.dart',
        'packages/bilibili/bpi/test/bili_device_fingerprint_test.dart',
        'packages/bilibili/bpi/test/bounded_zlib_test.dart',
        'packages/bilibili/bpi/test/danmaku_test.dart',
        'packages/bilibili/bpi/test/danmaku_ws/danmaku_frame_decoder_test.dart',
        'packages/bilibili/bpi/test/danmaku_ws/danmaku_message_test.dart',
        'packages/bilibili/bpi/test/danmaku_ws/live_danmaku_ws_client_test.dart',
        'packages/bilibili/bpi/test/danmaku_ws/packet_test.dart',
        'packages/bilibili/bpi/test/error_interceptor_test.dart',
        'packages/bilibili/bpi/test/from_json_test.dart',
        'packages/bilibili/bpi/test/home_feed_test.dart',
        'packages/bilibili/bpi/test/live_danmaku_test.dart',
        'packages/bilibili/bpi/test/live_recommended_rooms_test.dart',
        'packages/bilibili/bpi/test/live_room_base_info_test.dart',
        'packages/bilibili/bpi/test/live_room_detail_test.dart',
        'packages/bilibili/bpi/test/live_room_play_info_test.dart',
        'packages/bilibili/bpi/test/live_status_by_uids_test.dart',
        'packages/bilibili/bpi/test/play_url_test.dart',
        'packages/bilibili/bpi/test/player_v2_test.dart',
        'packages/bilibili/bpi/test/playlist_content_test.dart',
        'packages/bilibili/bpi/test/playlist_list_test.dart',
        'packages/bilibili/bpi/test/popular_feed_test.dart',
        'packages/bilibili/bpi/test/ranking_feed_test.dart',
        'packages/bilibili/bpi/test/reply_pagination_test.dart',
        'packages/bilibili/bpi/test/risk_control_interceptor_test.dart',
        'packages/bilibili/bpi/test/search_risk_control_test.dart',
        'packages/bilibili/bpi/test/series_archives_test.dart',
        'packages/bilibili/bpi/test/support/fixtures_test.dart',
        'packages/bilibili/bpi/test/token_manager_test.dart',
        'packages/bilibili/bpi/test/user_articles_test.dart',
        'packages/bilibili/bpi/test/user_card_test.dart',
        'packages/bilibili/bpi/test/user_videos_risk_control_test.dart',
        'packages/bilibili/bpi/test/video_data_models_test.dart',
        'packages/bilibili/bpi/test/video_parts_test.dart',
        'packages/bilibili/bpi/test/video_snapshot_test.dart',
        'packages/bilibili/bpi/test/video_tags_test.dart',
        'packages/bilibili/bpi/test/wbi_interceptor_test.dart',
        'packages/bilibili/bpi/test/wbi_utils_test.dart',
        'packages/bilibili/test/bili_channel_playlists_remote_data_source_test.dart',
        'packages/bilibili/test/bili_creator_profile_remote_data_source_test.dart',
        'packages/bilibili/test/bili_live_danmaku_remote_data_source_test.dart',
        'packages/bilibili/test/bili_live_feed_test.dart',
        'packages/bilibili/test/bili_live_room_detail_remote_data_source_test.dart',
        'packages/bilibili/test/bili_live_room_stream_test.dart',
        'packages/bilibili/test/bili_media_stream_test.dart',
        'packages/bilibili/test/bili_playlist_content_remote_data_source_test.dart',
        'packages/bilibili/test/bili_popular_feed_test.dart',
        'packages/bilibili/test/bili_user_articles_remote_data_source_test.dart',
        'packages/bilibili/test/bili_user_videos_remote_data_source_test.dart',
        'packages/bilibili/test/bili_search_remote_data_sources_test.dart',
        'packages/bilibili/test/bili_search_suggest_remote_data_source_test.dart',
        'packages/bilibili/test/bili_url_normalization_test.dart',
        'packages/bilibili/test/bili_video_data_sources_test.dart',
        'packages/bilibili/test/l10n_test.dart',
        'packages/bilibili/test/link/bili_link_resolver_test.dart',
        'packages/bilibili/test/network/model/network_search_result_test.dart',
        'packages/bilibili/test/network/model/network_search_suggest_test.dart',
        'packages/bilibili/test/video_model_test.dart',
        'packages/data/test/danmaku_test.dart',
        'packages/data/test/filter_group_test.dart',
        'packages/data/test/full_playlist_fetcher_test.dart',
        'packages/data/test/link/source_link_test.dart',
        'packages/data/test/search_query_test.dart',
        'packages/data/test/source_capabilities_test.dart',
        'packages/youtube/test/youtube_test.dart',
        'packages/youtube/test/link/youtube_link_resolver_test.dart',
        'packages/youtube/test/youtube_discovery_video_feed_test.dart',
        'packages/youtube/test/youtube_remote_data_sources_test.dart',
        'packages/youtube/test/youtube_search_pagination_test.dart',
        'packages/youtube/ypi/test/from_json_test.dart',
        'packages/youtube/ypi/test/youtube_extra_endpoints_test.dart',
        'packages/youtube/ypi/test/youtube_service_test.dart',
        'packages/youtube/ypi/test/youtube_search_params_test.dart',
    ],
    'performance': [],
}

# Package-specific exceptions must explain why a package has no package-local
# tests. This is a test-policy exception list, not a Package inventory.
PACKAGE_TEST_EXCEPTIONS = {
    'packages/model': (
        'The package currently has no package-local test suite; root workspace '
        'analysis still covers it. This is a transitional exception, not proof '
        'of adequate behavioral test coverage; revisit when adding tests.'
    ),
}


def discover_package_roots(root: Path) -> list[str]:
    """Discover nested workspace package candidates from tracked-layout manifests."""
    packages_root = root / 'packages'
    if not packages_root.exists():
        return []
    manifests = packages_root.rglob('pubspec.yaml')
    return sorted(
        manifest.parent.relative_to(root).as_posix()
        for manifest in manifests
        if not any(part in ('build', '.dart_tool') for part in manifest.parts)
    )


def check_package_test_coverage(root: Path) -> list[str]:
    """Require each discovered Package to have tests or an explicit exception."""
    problems = []
    packages = set(discover_package_roots(root))
    for package in sorted(packages):
        if package in PACKAGE_TEST_EXCEPTIONS:
            if not PACKAGE_TEST_EXCEPTIONS[package].strip():
                problems.append(f'  Package test exception has no reason: {package}')
            continue
        test_dir = root / package / 'test'
        has_tests = test_dir.is_dir() and any(test_dir.rglob('*_test.dart'))
        if not has_tests:
            problems.append(
                f'  Package has no test suite: {package}; add test/**/*.dart '
                'or a reasoned PACKAGE_TEST_EXCEPTIONS entry'
            )

    for stale in sorted(set(PACKAGE_TEST_EXCEPTIONS) - packages):
        problems.append(
            f'  Stale Package test exception: {stale}; remove the obsolete entry'
        )
    return problems


def discover_test_files(root: Path):
    """Find every *_test.dart under app/test and packages/*/test."""
    files = []
    for base in (root / 'app' / 'test', root / 'packages'):
        if not base.exists():
            continue
        for path in base.rglob('*_test.dart'):
            if any(part in ('build', '.dart_tool') for part in path.parts):
                continue
            files.append(path.relative_to(root).as_posix())
    return sorted(files)


def area_of(path: str) -> str:
    """Return the owning App or dynamically discovered Package area."""
    if path.startswith('app/test/'):
        return 'app'

    root = Path(__file__).resolve().parent.parent
    roots = discover_package_roots(root)
    matches = [package for package in roots if path.startswith(package + '/')]
    if not matches:
        return 'unknown'

    # Longest match wins for nested Packages (e.g. bpi before bilibili).
    package = max(matches, key=len)
    area = Path(package).name
    if sum(Path(candidate).name == area for candidate in roots) > 1:
        return package.replace('/', '-')
    return area


def check_mapping(root: Path) -> int:
    """Verify the mapping covers exactly the discovered test files."""
    discovered = set(discover_test_files(root))
    mapped = {path for paths in TEST_MATRIX.values() for path in paths}

    problems = check_package_test_coverage(root)
    for path in sorted(discovered - mapped):
        problems.append(f'  unclassified: {path}')
    for path in sorted(mapped - discovered):
        problems.append(f'  stale entry (file missing): {path}')

    report = root / REPORT_REL
    current = report.read_text() if report.exists() else ''
    if current != render_report():
        problems.append(f'  stale report: {REPORT_REL} (run --report)')

    counts = {c: len(TEST_MATRIX[c]) for c in CATEGORIES}
    print('Test matrix check')
    print('=================')
    print(f'  Discovered: {len(discovered)}')
    print(f'  Mapped:     {len(mapped)}')
    for category in CATEGORIES:
        print(f'  {category:<13} {counts[category]}')
    print()

    if problems:
        print('FAIL: test inventory or Package test policy is incomplete:')
        problems.append('')
        for problem in problems:
            print(problem)
        return 1
    print('PASS: every test file is classified exactly once.')
    return 0


def render_report() -> str:
    """Render the human-readable matrix document."""
    lines = [
        '# 测试分类矩阵',
        '',
        '每个 `*_test.dart` 按其**实际行为**（而非目录）归入六类。',
        '本文件由 `tool/test_matrix.py --report` 生成，勿手改；',
        '改分类请改脚本内的 `TEST_MATRIX` 映射后重新生成。',
        '',
        '| 分类 | 文件数 |',
        '|------|--------|',
    ]
    total = 0
    for category in CATEGORIES:
        files = TEST_MATRIX[category]
        total += len(files)
        lines.append(f'| {category} | {len(files)} |')
    lines.append(f'| **合计** | **{total}** |')
    lines.append('')
    lines.append('## 分类定义')
    lines.append('')
    lines.append('- **unit**：纯 Dart 逻辑，`test()` 驱动，不 pump widget')
    lines.append('- **widget**：`testWidgets` + `WidgetTester`，无 golden 断言')
    lines.append('- **golden**：alchemist `goldenTest()` 场景，断言像素基线')
    lines.append('- **contract**：护栏/契约类——硬编码文案、字体子集、设计令牌、')
    lines.append('  fixture 映射表、路由表结构等跨文件结构约束')
    lines.append('- **integration**：跨层组合（app 启动接线、全壳冒烟）')
    lines.append('- **performance**：帧率/耗时基准（当前无文件）')
    lines.append('')
    for category in CATEGORIES:
        files = TEST_MATRIX[category]
        lines.append(f'## {category}（{len(files)}）')
        lines.append('')
        if not files:
            lines.append('当前无文件。新增性能基准测试后在此登记。')
            lines.append('')
            continue
        for path in files:
            lines.append(f'- `{path}`')
        lines.append('')
    return '\n'.join(lines)


def write_report(root: Path, path: Path) -> int:
    content = render_report()
    existing = path.read_text() if path.exists() else ''
    if existing != content:
        path.write_text(content)
    print(f'Wrote {path}')
    return 0


def print_files(category: str, area: str, rel: Path | None) -> int:
    if category not in TEST_MATRIX:
        print(f'ERROR: unknown category: {category}', file=sys.stderr)
        return 2
    paths = [p for p in TEST_MATRIX[category] if area_of(p) == area]
    for path in paths:
        if rel is not None:
            path = Path(path)
            print(path.relative_to(rel).as_posix())
        else:
            print(path)
    return 0


def parse_lcov_totals(path: Path):
    """Parse one lcov file; return accumulated (lf, lh, brf, brh)."""
    total_lf = total_lh = total_brf = total_brh = 0
    lf = lh = brf = brh = 0
    with path.open() as f:
        for raw in f:
            line = raw.strip()
            if line.startswith('SF:'):
                lf = lh = brf = brh = 0
            elif line.startswith('LF:'):
                lf = int(line[3:])
            elif line.startswith('LH:'):
                lh = int(line[3:])
            elif line.startswith('BRF:'):
                brf = int(line[4:])
            elif line.startswith('BRH:'):
                brh = int(line[4:])
            elif line == 'end_of_record':
                total_lf += lf
                total_lh += lh
                total_brf += brf
                total_brh += brh
    return total_lf, total_lh, total_brf, total_brh


def parse_reporter_json(path: Path):
    """Parse a dart test JSON reporter output.

    Returns (files, passed): the number of file-level suites (test files)
    and how many had no failing test. A suite fails if any of its tests
    reports failure/error via testDone, or an ErrorEvent marks it failed.

    Handles both protocol generations for the suite event shape:
    the current one (``suite: {id, platform, path}``) and the legacy one
    (``suite: {id, root, name, platform}``). The testStart -> suiteID map
    and the testDone/error events are identical across both.
    """
    suite_paths: dict[int, str] = {}
    test_suite: dict[int, int] = {}
    failed_suites: set[int] = set()
    files = 0
    with path.open() as f:
        for raw in f:
            raw = raw.strip()
            if not raw:
                continue
            try:
                event = json.loads(raw)
            except json.JSONDecodeError:
                continue
            kind = event.get('type')
            if kind == 'suite':
                suite = event.get('suite') or {}
                sid = suite.get('id')
                if sid is None:
                    continue
                if suite.get('root') is False:
                    # Legacy protocol: non-root suites are loading virtuals.
                    continue
                name = suite.get('path') or suite.get('name')
                if name:
                    suite_paths[sid] = name
                    files += 1
            elif kind == 'testStart':
                test = event.get('test') or {}
                if test.get('id') is not None and test.get('suiteID') is not None:
                    test_suite[test['id']] = test['suiteID']
            elif kind == 'testDone':
                sid = test_suite.get(event.get('testID'))
                if sid is not None and event.get('result') in (
                        'failure', 'error'):
                    failed_suites.add(sid)
            elif kind == 'error':
                sid = test_suite.get(event.get('testID'))
                if sid is not None and event.get('isFailure'):
                    failed_suites.add(sid)
    if files == 0:
        print(f'WARN: no file-level suites parsed from {path}', file=sys.stderr)
    passed = sum(1 for sid in suite_paths if sid not in failed_suites)
    return files, passed


def summary(matrix_dir: Path) -> int:
    """Aggregate per-category lcov + reporter outputs into a summary."""
    lcov_files = sorted(matrix_dir.glob('*.lcov'))
    if not lcov_files:
        print(f'ERROR: no .lcov files in {matrix_dir}', file=sys.stderr)
        return 2
    missing = [
        c for c in CATEGORIES
        if TEST_MATRIX[c] and not any(matrix_dir.glob(f'*-{c}.lcov'))
    ]
    if missing:
        print(f'ERROR: categories with files but no lcov output: '
              f'{", ".join(missing)}', file=sys.stderr)
        return 2
    # category -> [(area, files, passed, lf, lh, brf, brh), ...]
    per_category: dict[str, list] = {c: [] for c in CATEGORIES}
    for lcov_path in lcov_files:
        stem = lcov_path.stem  # e.g. app-widget
        area, _, category = stem.partition('-')
        if category not in per_category:
            print(f'WARN: unknown category in {lcov_path.name}', file=sys.stderr)
            continue
        json_path = matrix_dir / f'{stem}.json'
        files = passed = 0
        if json_path.exists():
            files, passed = parse_reporter_json(json_path)
        lf, lh, brf, brh = parse_lcov_totals(lcov_path)
        per_category[category].append(
            (area, files, passed, lf, lh, brf, brh))

    lines = [
        '# 测试分类报告',
        '',
        '由本地或归档的分类测试输出生成（`tool/test_matrix.py --summary`）；当前 CI 不再调用此汇总器。',
        '',
        '| 分类 | 文件数 | 通过 | 覆盖率（行） | 覆盖率（分支） |',
        '|------|--------|------|--------------|----------------|',
    ]
    total_files = total_passed = total_lf = total_lh = 0
    total_brf = total_brh = 0
    for category in CATEGORIES:
        rows = per_category[category]
        files = sum(r[1] for r in rows)
        passed = sum(r[2] for r in rows)
        lf = sum(r[3] for r in rows)
        lh = sum(r[4] for r in rows)
        brf = sum(r[5] for r in rows)
        brh = sum(r[6] for r in rows)
        if files or lf or brf:
            line_pct = f'{lh / lf * 100:.1f}%' if lf else 'N/A'
            branch_pct = f'{brh / brf * 100:.1f}%' if brf else 'N/A'
            pass_rate = f'{passed}/{files}' if files else '-'
            lines.append(
                f'| {category} | {files} | {pass_rate} '
                f'| {line_pct} | {branch_pct} |')
        else:
            lines.append(f'| {category} | 0 | - | - | - |')
        total_files += files
        total_passed += passed
        total_lf += lf
        total_lh += lh
        total_brf += brf
        total_brh += brh

    line_pct = f'{total_lh / total_lf * 100:.1f}%' if total_lf else 'N/A'
    branch_pct = (f'{total_brh / total_brf * 100:.1f}%'
                  if total_brf else 'N/A')
    lines.append(
        f'| **合计** | **{total_files}** | **{total_passed}/{total_files}** '
        f'| **{line_pct}** | **{branch_pct}** |')
    lines.append('')

    text = '\n'.join(lines)
    print(text)
    (matrix_dir / 'summary.md').write_text(text)
    print(f'\nWrote {matrix_dir / "summary.md"}')
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--check', action='store_true',
                        help='verify the mapping covers all test files')
    parser.add_argument('--report', nargs='?', const='__default__',
                        help='write the matrix document '
                             '(default: app/test/TEST_MATRIX.md)')
    parser.add_argument('--files', metavar='CATEGORY',
                        help='print files of one category')
    parser.add_argument('--area', default='app',
                        help='area filter for --files (default: app)')
    parser.add_argument('--rel', metavar='BASE',
                        help='print paths relative to BASE for --files')
    parser.add_argument('--summary', metavar='DIR',
                        help='aggregate legacy per-category test outputs in DIR')
    args = parser.parse_args()

    root = Path(__file__).resolve().parent.parent

    if args.check:
        return check_mapping(root)
    if args.report is not None:
        path = (root / REPORT_REL
                if args.report == '__default__' else Path(args.report))
        return write_report(root, path)
    if args.files:
        rel = Path(args.rel) if args.rel else None
        return print_files(args.files, args.area, rel)
    if args.summary:
        return summary(Path(args.summary))
    parser.print_help()
    return 2


if __name__ == '__main__':
    sys.exit(main())
