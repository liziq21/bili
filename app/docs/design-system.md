# bili 设计系统规范

本文只写**规则**：任何时间点读它，条文都应成立。取值依据、实施历史、待办清单不在本文，也不在仓库内 —— 见 git 历史与建立各条规则的提交。

`R*` / `G*` 编号被代码注释引用，**只增不改** —— 条文作废时保留编号并标注作废，替代条文另起新号。本文不出现 commit sha、文件行号、调用点计数与版本修订记录。

## 1. 决策

| # | 决策 |
|---|---|
| D1 | `toThemeData()` **接进生产**，设计系统拥有 ColorScheme。DynamicColor 保留并作为**首选**，当前品牌色作不支持动态色设备的 fallback |
| D2 | 色 token 一律**角色命名**，外观名（black / white / offWhite / greyMedium / accent1 等）禁止出现 |
| D3 | 硬编码色用**自研门禁**治（实现见第 4 节 G1，落在 `app/test/` 下，不经 `analysis_options.yaml` 的 `analyzer: plugins:` 块） |
| D4 | 字体六族**不配置**，文字退回系统字体 |
| D5 | 亮色色板**重新取值**，接受亮色观感变化；放弃「亮色取值逐字节不变」这一性质 |
| D6 | DynamicColor 开启时自研 widget 跟随壁纸色相；**同屏出现两种以上不受壁纸色相约束的强调色相属缺陷** |
| D7 | **服务源无关性** —— 界面与设计系统不得按服务源分支，服务身份色不进设计系统 |
| D8 | 图标由 `AppIcons` **单一来源**提供；可选中图标按状态分空心 / 实心两套字形 |

## 2. 条款

### R1 —— 色值单一来源，允许路径与文件内容均受约束

`app/lib/` 内允许出现颜色字面量的文件**只有一个**：`app/lib/design/brand_palette.dart`。无语义的 `Colors.transparent` 不属于此限制。其余一切颜色从 `ColorScheme` 派生。G1 门禁强制。

路径白名单仅包含上述文件，其内容也受约束，不能因路径获准就任意添加条目。文件内只允许：色值常量、`ColorScheme` 构造、`isDark` 分支取值。

增删色值只能改该文件。产生「这里需要一个新颜色」的需求时，先判定它是否属于**界面角色**（R2）；不属于则不得进该文件。

### R2 —— token 按角色命名

角色与 `app/lib/design/app_colors.dart` 的访问器一一对应：

| 类别 | 角色 |
|---|---|
| 表面 | `surface` / `surfaceContainerHighest` / `navigationSurface` / `navigationIndicator`（选中胶囊，半透明） |
| 前景 | `onSurfaceStrong`（主）/ `onSurface`（正文）/ `onSurfaceVariant`（弱化） |
| 恒定承载面 | `scrim`（恒深）/ `onScrim`（恒浅） |
| 强调 | `accentFill` / `accentText` / `onAccentFill` / `navigationSelectedForeground`（选中导航前景） |
| 语义 | `errorText`（错误文字；`ColorScheme.error` 只用于错误图形与容器） |
| 次 / 三级强调 | `secondary` / `tertiary` |
| 图形 | `outline` |

`navigationSurface` 是导航骨架相对 `surface` 抬升一级的承载面。它不读 `ColorScheme.surfaceContainerLow`：品牌色板只显式构造 `surface` 与 `surfaceContainerHighest`，生成式 `ColorScheme` 会把其余 `surfaceContainer*` 回落到 `surface`；补全会同时改到 Card / Chip / BottomSheet 等所有 M3 容器。因此该角色由 `AppColors` 在 `surface` 上叠加极淡的 `onSurface` 派生，方向随亮度自动反转，并跟随动态色板。抬升量会在 `onSurface` / `onSurfaceVariant` 即将跌破 `aaText` 时自动退让；导航选中胶囊与选中前景的约束见 R12。所有非零档都不达标时退回色板自带的 `surfaceContainer`（M3 底栏默认承载面）以保留边界，只有它连正文都压不住时才退回 `surface`。

**前景必须分三档。** `onSurfaceStrong` / `onSurface` / `onSurfaceVariant` 在亮暗两套下取值互不相同，合并任意两档即改变像素。这三档不是可选的语义细分，是像素事实。

**R2.1** 单一强调色相按**用途**拆档，门槛取 `contrast.dart` 的 `aaText` / `aaNonText`，不在本文复述数值：

| 用途 | 门槛 | 角色 |
|---|---|---|
| 文本（`Text`、`TabBar.labelColor`、按钮文字） | `aaText` | `accentText` |
| 非文本指示器与图形对象（`Slider.activeTrackColor` / `thumbColor`、`CircularProgressIndicator`、Tab 指示条本身） | `aaNonText` | `accentFill` |

`TabBar.labelColor` 是文本，归 `aaText` 一档；`aaNonText` 只留给非文本指示器（WCAG 2.1 Understanding §1.4.3：普通字号文本一律 `aaText`）。

`accentFill` 与 `accentText` 允许同值起步，但 R2.1 是**终态要求**：G2 断言未达标即缺陷，不得以「当前同值」为由长期豁免。

**R2.2** 语义不得混用：`scrim` / `onScrim` 与 `onSurface` 系在暗色下方向相反，禁止共用常量，禁止前景 token 当背景用。

**R2.3** 错误色同样按用途分档：`ColorScheme.error` 只承担错误图形与容器，错误**文字**取 `errorText`，门槛 `aaText`。两者同值时错误文字会停在非文本门槛上，因此 G2 断言必须覆盖 `errorText` 的亮 / 暗两套。

**R2.4** 与 Material 组件自身内边距对齐的间距，取该组件的固定值，不取 `$styles.insets`。`$styles.insets` 随布局尺度缩放，组件内边距不随。

**R2.5** 交互状态层（`InkWell` 的按压高亮与波纹，即主题的 `highlightColor` / `splashColor`）必须**叠加**在表面之上，且两者取同一个值；不得用不透明色替换表面。高亮与波纹在同一表面重叠时，叠加结果仍须满足 G2 的文本门槛。

**R2.6** 应用栏右侧动作的内边距取 `$styles.appBarActionPadding`，不得手写数值。它把图标的右缘对齐到页面内容边距（`insets.sm`）：`AppBar` 默认把动作贴到屏幕边缘，`IconButton` 的图标还要在 48px 触控区里再内缩 12px，逐页微调会让图标与标题落在不同边线上。

`primaryContainer` / `onPrimaryContainer` 受 G2 约束：暗色下强调容器是浅色，其前景必须取深色。头像首字母与来源角标取这一对角色。

### R3 —— 亮度单源

运行中的 `isDark` 只有一个来源：`Theme.of(context).brightness`，由 `AppScaffold` 注入 `AppStyle`。`AppScaffold` 第一次 build 前的静态 `$styles` 只允许使用亮色 bootstrap fallback，用于让构造期读取有安全值；第一次 build 必须用真实 Theme 亮度覆盖它，不能把 fallback 当作运行时主题。除该 bootstrap 初始化外，**禁止任何位置硬编码 `isDark = false`**。

### R4 —— ColorScheme 是唯一真值

Material 组件与 `$styles.colors.*` 读**同一个** `ColorScheme`，禁止两套独立色板并存 —— 两套并存时 Material 组件会算出与自研 widget 不同的对比度。

`AppColors` 构造后不持有任何颜色字面量。`scrim` / `onScrim` / `onSurfaceStrong` / `accentText` / `errorText` 五个角色在 `ColorScheme` 里没有能表达其门槛的字段，由色板携带，且**只在 `brand_palette.dart` 取值**；其余角色一律从 `palette.scheme` 派生。

### R5 —— DynamicColor 优先，品牌色 fallback

```
DynamicColorBuilder 拿到壁纸色  →  ThemeData.copyWith(colorScheme: dynamic)
拿不到（桌面 / 旧设备）         →  brand_palette 构造的 fallback ColorScheme
```

### R6 —— 字体

不配置任何字体族，文字走 Material `textTheme`（由 `Material` 内部的 `AnimatedDefaultTextStyle` 送达；不经 `AppScaffold` 的 `DefaultTextStyle` —— 那层在 `Material` 之上，够不到普通 `Text`）。`$styles.text` 保留，只管字号 / 行高 / 字重。

**字号缩放跟随系统。** `MaterialApp.router` 的 `builder` 通过 `resolveAppTextScaler` 把应用内的字号偏好作为倍率叠加在平台 `MediaQuery.textScaler` 之上；不得用 `TextScaler.linear` 直接替换平台 scaler，否则系统字号设置与 Android 14+ 的非线性曲线都会被丢弃。

**`kern` 不得删除。** `fontFeatures: [FontFeature.enable('kern')]` 改变字形间距，属渲染配置而非死配置（实测依据见 decisions）。有 kern 与无 kern 的两个基底样式并存，**不统一** —— 统一任一方向都会改变真实设备渲染结果。

**字号只能来自 token，不得用 `copyWith(fontSize: N)` 覆盖。** `AppStyle.scale` 在平板（`shortestSide > 800`）是 1.1、`> 1000` 是 1.2；token 的字号乘这个尺度，字面量的 `N` 不乘，同一屏因此会出现「标题放大、标签没放大」。

紧凑行（详情页区块、卡片、列表条目）使用一组角色固定的 dense token，不再逐处覆盖字号：

| token | 字号 / 行高 | 角色 |
|---|---|---|
| `labelDense` | 13 / 21.36（w600） | 区块标题、条目标题 |
| `labelDenseSmall` | 12 / 19.71（w600） | 回复作者、时长角标 |
| `bodyDense` | 13 / 21.36 | 简介、评论内容、条目副标题 |
| `metaDense` | 12 / 19.71 | 播放量、发布时间、计数 |
| `badgeDense` | 10 / 16.43（w600） | 封面角标 |
| `buttonDense` | 12 / 12（w500） | 紧凑按钮、胶囊标签 |
| `buttonDenseSmall` | 10 / 10（w500） | 压在画面上的小号按钮（清晰度胶囊） |

行高沿用 `bodySmall` 的 23/14 比例（按钮沿用 `btn` 的 1:1）。新增角色请补 token，`app/test/design/hardcoded_font_size_test.dart` 会拦下回退到字面量的改动。

**例外：`app.dart` 的启动失败屏。** 它用等宽字体输出异常文本，属日志/错误类文案，不参与排版体系，因此 `fontSize: 12` 留在原处；测试按精确路径 `lib/app.dart` 豁免该文件。

**尺寸字面量不强制升 token。** `120×68` 缩略图、`32×32` 图标槽、`height: 1.25/1.3` 行高比、`EdgeInsets.all(8)` 这类一次性布局约束或组件内部细节留在原处：它们没有跨组件复用价值，提升为全局 token 只会增加设计系统的维护成本。只有具备稳定跨组件语义的尺寸才进 `$styles`。

### R7 —— 死代码不保留

零调用点的 token getter 一律不暴露；零调用点的定义应当删除，不以「以备后用」为由留存。

### R8 —— 服务源无关性

**界面与设计系统不得按服务源分支。**

判定标准：一个构造的名字里如果出现服务方（bilibili / youtube / peertube / piped），它就属于服务源，而不是界面角色。

1. 设计系统内不得有按服务源命名的常量、类或文件。
2. 同一屏内不得出现两种以上不受壁纸色相约束的强调色相（与 D6 同源）。
3. 界面文案、默认输入、交互行为不得由服务源身份决定。

**服务身份的正确承载方式**，若产品确需展示：

- 品牌色属**数据层**（服务描述符）的属性，随内容一起进入，**不进设计系统**；
- 渲染成**标识图形**（logo / 图标），不是彩色文字 —— 一个服务的品牌色不是为压在别人家表面上当正文设计的；
- 设计系统只定义**使用规则**（对比度下限、只许在徽章上、永不作正文色），**永不按服务开条目**；
- 来源身份优先由**文字本身**承载。

**服务清单的正确落点**是数据 / DI 层：应用配置决定支持哪些服务，这是配置，不是设计系统。按服务名 switch 构造实例同属该层，位置正确。

### R9 —— 图标单一来源

`app/lib/` 内允许引用 `Icons.*` 的文件**只有一个**：`app/lib/design/app_icons.dart`。其余一切图标从 `AppIcons` 取。G3 门禁强制。

`AppIcons` 是**静态常量命名空间**（`static const IconData`），不是 `AppStyle` 的实例成员：图标不随亮度、动态色或屏幕尺寸变化，且必须保持 `const` —— 挂到 `$styles` 上会让所有 `const Icon(...)` 失去编译期常量。

白名单文件内容同样受限：只有 `static const IconData` 字段的初始值可以引用 `Icons.*`；getter、方法、局部变量中的引用一律报出（G3）。新增图标只能改该文件。

### R10 —— 可选中图标的状态区分

可选中 / 可切换的图标必须提供**两套字形**：

| 状态 | 字形 | 命名 |
|---|---|---|
| 未选中 / 关闭 | 空心（`_outlined` / `_border_rounded`） | `x` |
| 选中 / 开启 | 实心（`_rounded`） | `xSelected` |

- `AppNavDestination` 的 `icon` / `selectedIcon` 都必须给出；`NavigationBar` 与 `NavigationRail` 必须分别传入 `icon` / `selectedIcon`。没有空心 / 实心两套字形的图标两个字段同值，当前是搜索与活动记录：Material 的 `history` 只有一种图形（`history_outlined` 与 `history_rounded` 渲染相同），所以 `activityLogSelected` 与 `activityLog` 同值，选中态由指示器、颜色与标签表达。不要用 `history_toggle_off` 之类「另一个图形」冒充实心态——选中时看起来像换了图标。
- 只有一种状态、不可切换的图标（返回、关闭、刷新等）只声明一个常量。
- 同一屏内不得用同一字形表示两个不同状态（例如播放模式的「关闭」与「循环」）。

### R11 —— 动效尊重「减少动效」偏好

系统「移除动画」（`MediaQuery.disableAnimations`）为真时，应用内动画时长必须随之压缩，不得只对部分控件生效。

- `AppStyle` 在 `disableAnimations` 为真时把 `$styles.times.*` 与 `$styles.motion.*` 全部压到 1ms。控件取这两组 token 的时长，**不直接使用** `Motion.quick / standard / slow / extraSlow` 的原始值。
- `Motion.easing*` 曲线可继续使用：1ms 时长下曲线不影响可见结果。

### R12 —— 导航选中态

导航骨架（`NavigationBar` 与 `NavigationRail`）的选中态统一为「低明度柔和胶囊 + 选中图标与文字同色」：

- 胶囊取 `AppColors.navigationIndicator`：`ColorScheme.primary` 以低透明度叠加在 `navigationSurface` 上。它不要求相对底栏达到非文本门槛，也不得替换成不透明的高亮实心色块。
- 选中图标与选中文字共用 `AppColors.navigationSelectedForeground`：取 `accentText` 的同一色相，必要时朝远离胶囊底色的方向调整明度，直到压在胶囊混合底色上仍满足 `aaText`。未选中图标与文字取 `onSurfaceVariant`，压在 `navigationSurface` 上满足 `aaText`。
- 底栏与侧边导航必须在 `appThemeData` 同一处配置，避免两条渲染路径分叉。
- G2 断言覆盖三点：胶囊相对底栏为低对比（柔和）、选中前景压在胶囊混合底色上达 `aaText`、未选中前景压在 `navigationSurface` 上达 `aaText`。

## 3. 目录结构

```
app/lib/design/
  brand_palette.dart     # R1 唯一白名单：品牌 fallback 色板 + ColorScheme 构造 + 自有角色取值
  app_colors.dart        # 从 ColorScheme 派生的角色访问器，零硬编码色值
  app_icons.dart         # R9 图标唯一来源：静态常量命名空间
  app_theme.dart         # 构造 ThemeData
  app_style.dart         # scale / corners / insets / times / text
  contrast.dart          # WCAG 相对亮度、对比度与门槛常量（供测试与调色用）
  design.dart            # 唯一入口，re-export 以上全部
```

`app/lib/theme_wrapper.dart` 与 `app/lib/feature/theme/` 并入本目录。`app/lib/styles/` 不保留。

## 4. 门禁

### G1 —— 禁止硬编码色

- 规则报**所有**直接构造颜色的形式：`Color(0x…)`、`Color.fromARGB`、`Color.fromRGBO`、`Color.from`、以及任何 `Colors.xxx` 常量引用。`Colors.transparent` 豁免（无语义，不构成硬编码色）。
- **路径 allow-list 与 R1 的允许路径一致：只有 `app/lib/design/brand_palette.dart`。** 不豁免生成文件 —— 豁免生成文件等于留下一条与 R1 无关的旁路。
- **上线前置**：仓库现存硬编码色必须先迁完，否则门禁一次报出全部历史遗留。迁移与门禁在同一 PR 内完成。
- 规则必须覆盖**完整的构造器集合**；漏掉 `Color.fromRGBO` 之类即形同虚设。
- 自写规则而非采用第三方 rule set：语义需精确到「路径白名单仅含单文件，且该文件内容受限」，通用 rule set 无法表达。
- 实现落在 `app/test/design/hardcoded_color_test.dart`，跟着现有的 `cd app && flutter test` 走，不新增 CI 步骤。**不用 custom_lint 插件**：`custom_lint` 最新 0.8.1 把 `analyzer` 钉在 `^8.0.0`，而本仓在 Dart 3.13 上解析到 13.3.0，pub 求解器直接无解；降到 8 则解析不了本仓大量使用的 primary constructor 语法（`class const Foo(...)`）。改为测试后仍满足上面全部语义要求：白名单单文件、**不豁免生成文件**、覆盖完整构造器集合。
- 白名单文件**不是整文件放行**：R1 同时约束 `brand_palette.dart` 的内容，因此门禁在该文件里只放行「`const` 变量/字段声明的初始值」这一处的 `Color(…)` 字面量，出现在 getter、工具函数、widget 或非 `const` 声明里的 `Color(…)` 一律报出。`ColorScheme(…)` 构造与 `Colors.*` 常量引用在该文件内不额外限制。

### G2 —— 对比度测试

`app/test/design/contrast_test.dart` 枚举**受支持的**前景/背景组合（不做笛卡尔积），在亮 / 暗两种亮度下各断言一次，门槛取 `contrast.dart` 的 `aaText` / `aaNonText`。

覆盖范围包含**交互状态**：按压高亮与波纹叠加后的表面仍要承载 `onSurface` / `onSurfaceVariant`（R2.5），`onPrimaryContainer` 压 `primaryContainer` 按 `aaText` 断言。

**G2 必须先于 G1 满额通过。** G1 拦住的是「新增硬编码色」，G2 拦住的是「改了色板但没算对比度」。反序上线会出现门禁全绿而界面仍不可访问。

### G3 —— 图标单一来源

`app/test/design/hardcoded_icon_test.dart` 扫描 `app/lib` 下全部 `.dart` 文件：

- 只有 `lib/design/app_icons.dart` 允许出现 `Icons.*` 引用；
- 该文件内只放行 `static const IconData` 字段初始值中的引用，getter / 方法 / 局部变量中的引用同样报出；
- 门禁自带探针自检，证明违规能被报出——扫描器若恒返回空，「迁移已完成」与「扫描器坏了」长得一样。

与 G1 同理，不用 custom_lint，跟着现有 `cd app && flutter test` 走，不新增 CI 步骤。

### 验证范围声明

任何「像素未变」「零回归」结论的效力，**仅及于 golden 实际覆盖的 widget 与亮度**。未覆盖区域（含全部暗色渲染、以文本色作背景的徽章类元素）必须以实跑加 G2 断言证明，不得由「golden 没动」推断。现有 golden 的具体张数与覆盖范围属快照，记在 decisions。
