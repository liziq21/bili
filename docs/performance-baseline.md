# 性能基线采集

本页规定如何在 **profile 模式**下采集可复现的帧时间基线，用于验证性能改动。通用开发规则入口见根 [`AGENTS.md` 索引](../AGENTS.md)，SDK、Dart 与格式规则见 [`development-guide.md`](development-guide.md)；事故恢复见 [`runbook.md`](runbook.md)。本文不授予推送、合并或 bypass 权限。

> 只适用于有真实渲染目标的环境（带显示或可用的桌面 / 移动设备）。**定时巡检的 agent 容器不具备该能力**，见文末[环境限制](#环境限制)。

## 目的与范围

- 目标：在改动前后用**同一场景、同一目标**对比 UI/raster 帧时长与丢帧数，用测量结论而非成本估算支撑 `⚡ Bolt:` 性能 PR。
- 本流程与 `tool/compare_perf_baselines.py` **只比较帧时长与丢帧**。内存（分配/常驻）需另行用 DevTools Memory 在指定生命周期点采集并在 PR 记录，本工具不比较内存，不得用本流程支撑内存主张。
- debug 构建与 widget 测试的耗时**不能**作为性能证据。`flutter test`（含 golden）跑在 debug/JIT，`flutter_tester` 的耗时与真机 profile 无关。

## 命名目标

固定使用一个**命名目标**，前后两次必须一致：

| 项 | 约定 |
| -- | -- |
| 目标 | Linux 桌面，`flutter run -d linux --profile`（从 `app/` 运行） |
| 设备标识 | `device` 必须唯一标识**物理机器**（如 hostname），`target.hardware` 记录 CPU/GPU，前后必须一致 |
| 窗口 | 1280×900，文本缩放 1.0，采集前确认实际尺寸 |
| 刷新率 | 60 Hz（帧预算 16.67 ms；其他刷新率按 `1000 / hz` 换算） |
| 构建 | `--profile`，记录 Flutter / Dart 版本与源码 revision |
| 数据源 | 固定数据集（固定条目数/排序）；采集期间不变，前后一致（见[固定数据集](#固定数据集前置条件)） |

移动端请另立目标（记录设备型号、OS、刷新率），但同一对比的两侧不能混用目标。

## 采集步骤

1. 确认 SDK 与仓库 pin 一致（见 [`CONTRIBUTING.md`](../CONTRIBUTING.md#开发环境)），在仓库根执行 `flutter pub get`。
2. 从 `app/` 启动 profile 构建：

   ```bash
   (cd app && flutter run -d linux --profile)
   ```

3. 把窗口固定为 1280×900 并确认实际尺寸（例如 `wmctrl -r :ACTIVE: -e 0,0,0,1280,900`，或用 DevTools 读取 `MediaQuery.sizeOf`）；尺寸不符时测量结果不可比。
4. 每个场景先**预热**（例如 5 秒滚动 / 播放）再开始采样，固定交互序列与缓存状态（冷 / 热）。
5. 每个场景**至少重复 3 次**（同一时长或交互次数）。每次记录：

   - `ui_frame_ms_median`、`ui_frame_ms_p90`：UI 线程帧时长（ms）；
   - `raster_frame_ms_median`、`raster_frame_ms_p90`：raster 线程帧时长（ms）；
   - `missed_frames`：超过帧预算（60 Hz 为 16.67 ms）的帧数（整数）。

   用 DevTools 的 Performance / Timeline 视图或 `flutter run --profile` 的 VM service timeline 采集，取中位数与 p90，不用平均值掩盖尾部。

6. 场景（按改动热点选择一个或多个）：

   | 键 | 交互 |
   | -- | -- |
   | `home_feed_scroll` | 首页「热门视频」两列列表连续滚动 |
   | `video_danmaku` | 视频详情页播放，弹幕浮层开启 |
   | `live_danmaku` | 直播间播放，弹幕浮层开启 |
   | `local_library_subscriptions_open` | 「我的」首次进入：从 `runApp` 到停止出帧 |
   | `local_library_subscriptions_tab` | 在「我的」里从「历史」切到「关注」 |
   | `local_library_subscriptions_scroll` | 「关注」列表从顶部滚到底部 |
   | `local_library_subscriptions_unsubscribe` | 在「关注」里退订一行（打开行菜单 → 取消关注） |

   这四个动作分别采集，不要把四段合并成一个数字：本地库页用 `IndexedStack` 同时挂载五个 tab，`open` 测的是全部 tab 的首次构建与布局，`tab` 测的是切换 tab 引起的整页重建，`scroll` 测的是列表滚动帧，`unsubscribe` 测的是写操作前后 `busy` 翻转和订阅流更新引起的重建。

   基线文件里每个场景键按数据集加前缀（`grouped_` / `flat_`，见下一节），例如 `grouped_local_library_subscriptions_scroll`，这样 `tool/compare_perf_baselines.py` 能逐场景比较。

## 固定数据集（前置条件）

profile 运行默认使用真实数据源与 HTTP 客户端（[`app/lib/main.dart`](../app/lib/main.dart)），仓库目前**没有**内建的离线 fixture 开关。要得到可复现的基线，先固定数据集，二选一：

- 使用本地 fixture 服务，把条目数、来源写入基线备注；
- 在**仅用于采集的临时分支**上注入固定 `MediaSource` / fake HTTP client（不入库），固定条目数与排序。

列表数据固定即可；`video_danmaku` / `live_danmaku` 还需要一个**可访问的固定播放流 URL**（允许网络），把该 URL 一并记入基线，前后必须一致。无法固定时，只能接受网络数据变化带来的噪声，并在 PR 中记录数据集来源；改动前后必须使用同一数据集。

### `local_library_subscriptions` 的固定数据集

订阅是纯本地数据，不需要网络，也不受来源同步影响：把 fixture 直接写进 profile 运行使用的 `local_subscription` 表（`source_id` 固定 `bilibili`，`name` 为 `Creator <n>`，`n` 从 0 到 499，共 500 条）。两种数据集都要采，因为它们暴露的成本位置不同：

| 数据集前缀 | 分组 `group_name` | 条数 | `n` |
| -- | -- | -- | -- |
| `grouped_` | `Group A` | 50 | 400–449 |
| `grouped_` | `Group B` | 50 | 450–499 |
| `grouped_` | `''`（默认组，UI 显示「未分组」） | 400 | 0–399 |
| `flat_` | `''`（全部落在默认组） | 500 | 0–499 |

`grouped_` 是本项目要求的固定数据集；空分组名排在最后，所以 400 条的默认组只有在滚动进入时才会被构建，`scroll` 动作因此暴露「整组一次布局」的成本。`flat_` 对应没有自定义分组的真实账号，默认组在最前面，`open` 与 `tab` 动作因此暴露「整页重建时整组重排」的成本。

写入方式（fixture 服务、临时分支上的注入代码或直接写 SQLite 文件）记入基线备注，改动前后必须用同一份数据，并且顺序由查询决定，不需要额外固定。

内存验证不用帧基线工具：用 DevTools Memory 在「打开我的并停留在历史 tab」与「切到关注并滚到底」两个检查点比较 retained size、分配量，并把树里已构建的行数记进 PR；帧基线 JSON 只承载帧时长与 `missed_frames`。

### 相对对照记录（非命名目标）：`local_library_subscriptions`（2026-12-26）

下面这份记录采自**无 GPU 的容器**：Xvfb 1280x900 提供显示，Mesa llvmpipe 做软件光栅，Impeller 走 OpenGLES。它**不是**命名目标基线，所以不进 `docs/perf-baselines/`：`tool/compare_perf_baselines.py` 按 `device` 全等配对，容器记录与任何命名目标记录都配不上，入库只会变成没人能复用的孤立文件。命名目标上的合规基线仍待采集（跟踪 issue 见文末）。

它能支撑的结论只有一个方向：UI 线程的构建与布局成本可以在**同一个容器**内前后对比；raster 时长与 `missed_frames` 由软件光栅主导，不能据此下真机或桌面 GPU 的帧预算结论，也不能与命名目标的数据混用。

- fixture 注入：临时 profile 入口（只用于采集，未提交）在内存 SQLite 里用 `LocalLibraryRepository.setSubscription` / `setSubscriptionGroup` 写入上面两个数据集的 500 条订阅，然后用真实的 `LocalLibraryScreen` 跑四个动作。
- 帧数据：`WidgetsBinding.instance.onReportTimings` 收集每帧 `buildDuration` / `rasterDuration`，每个动作三份运行取中位数与 p90；`missed_frames` 按 60Hz 预算（16.67ms）统计超预算帧。
- 前后对照：改动前、改动后各构建一份 profile bundle，按「前→后→前→后」交替运行 3 轮，避免把两次会话之间的软件光栅漂移算成改动收益。改动前是 `main` 的 `aa88d44`；改动后是本次改动的 working tree（之后只调整了卡片描边的颜色角色与组首/组尾的圆角裁剪）。
- 内存：容器里没有可用的 DevTools 内存检查点，改用 `ProcessInfo.currentRss` 与「树里已构建的 `ListTile` 数」作为替代证据；retained size 的前后对比未执行。

四个动作的前后数字（UI 线程中位数 / p90，毫秒）：

| 场景键 | 改动前 | 改动后 |
| -- | -- | -- |
| `flat_local_library_subscriptions_tab` | 13.22 / 113.37 | 0.56 / 1.18 |
| `flat_local_library_subscriptions_unsubscribe` | 13.32 / 19.96 | 0.45 / 0.65 |
| `flat_local_library_subscriptions_scroll` | 16.44 / 23.25 | 9.55 / 33.74 |
| `grouped_local_library_subscriptions_tab` | 0.99 / 12.24 | 0.56 / 1.25 |
| `grouped_local_library_subscriptions_unsubscribe` | 8.52 / 23.44 | 0.45 / 0.64 |
| `grouped_local_library_subscriptions_scroll` | 13.13 / 19.84 | 9.39 / 36.15 |

`local_library_subscriptions_open` 两个数据集都在 0.2ms 量级、前后无变化。`scroll` 的 UI 中位数下降（`flat_` 16.44 → 9.55，`grouped_` 13.13 → 9.39），p90 上升，是懒构建把原来一次性付清的成本摊到每一帧。`missed_frames` 只在 `flat_` 下降（49/49/49 → 35/35/39 帧），`grouped_` 反而从 36/37/34 升到 38/40/40 帧；两组前后每一次滚动采样的超预算帧占比都是 100%，这个指标在该软件光栅目标上不区分改动优劣。

命名目标上的合规基线还没采：帧时长与丢帧的跟踪 issue 见 #1351，DevTools 内存检查点的跟踪 issue 见 #1349。

## 基线 JSON 结构

一次采集结果存成一个 JSON，**入库到版本控制**（建议 `docs/perf-baselines/<date>-<slug>.json`）。`tool/compare_perf_baselines.py` 依赖以下结构：

```json
{
  "schema_version": 1,
  "target": {
    "device": "workstation-01",
    "hardware": "AMD Ryzen 7 5800X / AMD RX 6700 XT",
    "os": "Debian GNU/Linux 13",
    "display_refresh_hz": 60,
    "viewport": "1280x900",
    "text_scale": 1.0
  },
  "build": {
    "mode": "profile",
    "flutter": "3.50.0",
    "dart": "3.14.0",
    "revision": "0123456"
  },
  "scenarios": {
    "home_feed_scroll": {
      "duration_seconds": 20,
      "warmup_seconds": 5,
      "runs": [
        {
          "ui_frame_ms_median": 8.1,
          "ui_frame_ms_p90": 12.4,
          "raster_frame_ms_median": 4.2,
          "raster_frame_ms_p90": 7.9,
          "missed_frames": 3
        }
      ]
    }
  }
}
```

- `build.mode` 必须是 `profile`，否则工具拒绝比较。
- `runs` 至少 3 条；少于 3 条时工具给出警告（协议要求 ≥3 次以体现波动）。
- `missed_frames` 必须是整数；场景键只允许字母、数字、`_`、`.`、`-`（会打印到终端）。
- `target` 的 `device` / `os` / `display_refresh_hz` / `viewport` / `text_scale` 在前后两次中必须一致；`device` 须唯一标识物理机器，`hardware`（CPU/GPU）可选但两侧都记录时必须一致。
- 同一场景的 `duration_seconds` 在前后两次中必须一致，否则工具拒绝比较；缺失时只给警告（无法确认采样长度一致）。
- `build.revision` 前后不同是正常的（就是要比较改动前后）；`flutter` / `dart` 默认必须一致，否则工具拒绝比较。

## 前后对比

采集改动前后的两份基线后，用工具对比：

```bash
python3 tool/compare_perf_baselines.py before.json after.json
```

- 输出每个场景、每个指标的中位数、百分比变化与波动范围；
- 任一「越低越好」的指标相对基线上升超过 `--threshold`（默认 `5.0`%）即判为回归，退出码 `1`；否则退出码 `0`；输入不合规、目标不兼容或前后没有可配对场景时退出码 `2`。
- 只比较指定场景：`--scenario home_feed_scroll --scenario live_danmaku`。
- 机器可读输出：`--json`。
- 只有在工具链确实不可避免变化时才用 `--allow-toolchain-drift`，并在 PR 中说明。

工具只做数值对比，**不采集数据**。采集必须按上文在命名目标上完成，不得用估算或 debug 耗时替代。

## 环境限制

定时巡检（`.agents/audits/performance-prompt.md`）在无显示、无 GPU、无 Flutter SDK 的 agent 容器内运行，**结构上无法**建立 profile 基线：

- 容器内 `flutter` / `dart` 可能不存在，也没有桌面 / 移动设备；
- 即使临时装 SDK，也没有可渲染的命名目标，也没有可注入固定数据集的运行环境；视频/直播场景还依赖真实流。

因此这类运行**只产出工单，不产出实测性能 PR**；边界与产出模板见 `.agents/audits/performance-prompt.md`。需要实测时，由具备桌面或设备的环境按下文采集，再用 `tool/compare_perf_baselines.py` 对比。
