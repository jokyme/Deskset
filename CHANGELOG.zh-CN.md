# 更新日志

[English](CHANGELOG.md)

## 1.3.0

这一版将 Deskset 的 Rainmeter 渲染管线提取为可复用的 `DesksetRender` SwiftPM 库，隔离了预览版与稳定版发布通道，补齐了嵌套 `@Include` 与 `.rmskin` 兼容性测试套件，并在 CI 中新增独立发行物边界校验。

### 新增

- **可复用的 `DesksetRender` 库。** 将 AppKit 侧的 Rainmeter 皮肤会话、绘制、可挂载视图与确定性位图渲染提取为 `DesksetRender` SwiftPM 库产品，由 `Deskset` 应用自身直接消费，并通过独立 SwiftPM 消费方测试脚本（`scripts/test-render-consumer.sh`）验证。
- **独立的预览发布通道。** 新增发布通道判定（`scripts/release-channel.sh`）与工作流保护，确保 `-beta`、`-rc` 预发布标签仅作为 GitHub Pre-release 发布，不会改写稳定版 `README` 下载链接、官网稳定版元数据或 Homebrew Cask 版本。
- **独立发行物边界校验。** 新增 `scripts/verify-standalone-boundaries.sh`，在 `arm64` 与 `x86_64` CI 构建中校验 SwiftPM 导出产品、零外部依赖、`Info.plist` 文档／UTI 声明以及 `Deskset.app` 包内资源结构。

### 变更与改进

- **扩展 Rainmeter 兼容性样例集。** 新增 12 组固定兼容性样例（`TestSkins/CompatCorpus/`），覆盖时钟、文本格式化、本地图片、进度条、重叠坐标、嵌套 `@Include`、变量覆盖、`#@#` 资源路径、更新节拍、刷新状态、交互动作与多变体 `.rmskin` 包。
- **验证跨 include 源码定位。** 扩展 `SkinFileLoader` 与检查器自测，确认从嵌套 `@Include` 文件加载的节与选项均能准确报告源文件路径及 1 起算行号。

### 已知限制

- 仅限 Windows 的插件 DLL 与 Windows 可执行程序仍无法在 macOS 上运行；`Manage → Game mode`、命令行 `[!Launch][!Bang]...` 参数及 `#SETTINGSPATH#Crashes\` 自动崩溃转储暂未实现。
- 硬件传感器读数因 Mac 机型而异且为近似值，Windows 字体会替换为相近的 Mac 字体。
- Skin Studio 与兼容性提示目前仍为英文；全部 38 种语言中的界面文案尚待母语者在 Weblate 上审校。
- 打包器生成的 `.rmskin` 包及细节边缘情况尚待在 Windows 桌面上与 Rainmeter 进行实际对照。

### 升级说明

- 从 1.2.0 及更早版本升级会完整保留原有皮肤、布局与设置。在更新提示中点击 **Update**，或在 Deskset 菜单中选择 **Check for Updates…**；若通过 Homebrew 安装可执行 `brew upgrade --cask deskset`，也可以直接下载对应你 Mac 架构的 `.dmg` 安装包。依然支持 macOS 13 及以上的 Apple 芯片和 Intel Mac。

[查看此版本的全部改动](https://github.com/jokyme/Deskset/compare/v1.2.0...v1.3.0)

## 1.2.0

这一版带来支持实时皮肤预览的全新「组件库」、焕新的应用图标与菜单栏快捷面板、重构后的设置／新建皮肤／皮肤打包器界面，以及用于精简皮肤右键菜单的「开发者模式」开关。

### 新增

- **可视化组件库。** 将管理窗口重构为全高侧栏布局（含「已安装」、「已加载的皮肤」、「收藏」、「布局」、文件夹筛选及底部醒目的「安装皮肤…」按钮），支持 `⌘K` 搜索、双列实时预览卡片、卡片内变体切换、常驻收藏／编辑／设置按钮与零延迟悬停提示；单皮肤设置面板完整提供位置层级、透明度、悬停与淡入淡出时长、坐标与显示器选择、精确缩放输入（`1%` 或 `Control` + `10%` 步进）、加载顺序、元数据及兼容性提示。
- **菜单栏面板与全新品牌图标。** 更新应用图标、菜单栏模板图标、维护面板标识及磁盘映像背景；左键点击菜单栏图标直接打开「组件库」，右键打开快捷面板（含组件库、安装皮肤…、设置…、带新版橙色徽标的检查更新…、关于 Deskset 与退出），并保留按住 `Control` 点击打开 Debug 及 `!TrayMenu` 兼容行为。
- **开发者模式开关。** 在「设置 ▸ 调试与日志」及应用菜单中新增「开发者模式」（默认开启）。关闭后皮肤右键菜单会将自定义皮肤动作直接平铺在顶层，并仅保留变体、设置、兼容性提示、编辑皮肤…、管理皮肤…与卸载皮肤；按住 `Option`（`⌥`）右键可临时展开完整开发菜单。
- **`MinimumDeskset` 最低版本字段与安装提示。** 皮肤打包器支持写入 `MinimumDeskset`（默认填入当前运行的 Deskset 版本，同时保留 `MinimumRainmeter=5.0`）；当皮肤包声明的最低 Deskset 版本高于本机版本时，安装确认页会显示版本警告。

### 变更与改进

- **重构设置、新建皮肤与皮肤打包器界面。** 「设置」整合为「通用」（含三卡片外观选择器）、「桌面与皮肤」、「编辑器」、「调试与日志」及「关于 Deskset」（统一承接所有「关于」入口与 `!About`，关闭窗口后自动回到「通用」）；「新建皮肤」与「皮肤打包器」同步采用统一侧栏与分组卡片视觉，并提亮浅色模式侧栏与背景层次。
- **仅读取本地资源的缩略图预览与后台减负。** 组件库离屏缩略图仅读取本地皮肤资源（含双阶段 `FileView` 图标提取），不再触发远程 HTTP/HTTPS `WebParser` 请求或 `PingPlugin` 探测；同时缓存未加载皮肤的 `[Metadata]` 解析结果，并在组件库关闭期间跳过后台状态变更引起的整库模型重建。

### 修复

- **组件库分类筛选与运行变体同步。** 切换侧栏分类时自动重置跨分类文件夹筛选，「已加载的皮肤」在外部激活皮肤或切换回该分类时始终优先显示并操作实际运行的 `.ini` 变体，就地切换变体不再引起卡片列表跳动。
- **待加载皮肤的 bang 交接顺序。** 修复 `SkinRuntime` 中加载计数的读取顺序竞态，确保紧跟在 `!ActivateConfig` 或 `!Skin:Load` 之后的跨皮肤与窗口 bang 稳定等待新皮肤完成调度。

### 已知限制

- 仅限 Windows 的插件 DLL 与 Windows 可执行程序仍无法在 macOS 上运行；`Manage → Game mode`、命令行 `[!Launch][!Bang]...` 参数及 `#SETTINGSPATH#Crashes\` 自动崩溃转储暂未实现。
- 硬件传感器读数因 Mac 机型而异且为近似值，Windows 字体会替换为相近的 Mac 字体。
- Skin Studio 与兼容性提示目前仍为英文；新增界面文案在全部 38 种语言中的译文尚待母语者在 Weblate 上审校。
- 打包器生成的 `.rmskin` 包及细节边缘情况尚待在 Windows 桌面上与 Rainmeter 进行实际对照。

### 升级说明

- 从 1.1.1 及更早版本升级会完整保留原有皮肤、布局与设置。在更新提示中点击 **Update**，或在 Deskset 菜单中选择 **Check for Updates…**；若通过 Homebrew 安装可执行 `brew upgrade --cask deskset`，也可以直接下载对应你 Mac 架构的 `.dmg` 安装包。依然支持 macOS 13 及以上的 Apple 芯片和 Intel Mac。

[查看此版本的全部改动](https://github.com/jokyme/Deskset/compare/v1.1.1...v1.2.0)

## 1.1.1

这一版修复了「文房 · 启动器」的磁贴菜单与默认快捷指令，使菜单与系统类 bang 在皮肤线程上保持书写顺序执行，并改进了关闭「保存位置」时的多显示器重定位行为。

### 新增

- **随附启动器快捷指令。** 「文房 › 启动器」现已内置经 Apple 签名的「锁定屏幕」与「勿扰模式」快捷指令，首次点击即可在 macOS「快捷指令」中一键导入，升级后也会自动为既有「文房」安装补齐。
- **通过 Homebrew 安装。** 支持通过官方 Homebrew tap 安装与更新 Deskset（`brew install --cask jokyme/tap/deskset`）。

### 变更与改进

- **皮肤右键菜单布局。** 将 **Zoom** 移入 **Settings** 子菜单（紧接在 **Position** 下方），与 Rainmeter 5.0 一致。
- **`!SetWallpaper` 响应速度。** `!SetWallpaper` 更新壁纸后立即标记桌面图片变更，`Chameleon` measure 在下一次更新即可重新取样，无需等待两秒轮询。

### 修复

- **菜单与系统类 bang 的执行顺序。** 在皮肤线程模式下，`!SkinMenu`、`!SkinCustomMenu`、`!TrayMenu`、`!SetClip` 与 `!SetWallpaper` 现会在原处采集菜单项并挂起当前动作链的后续 bang，待菜单关闭或剪贴板、壁纸更新完成后再按序继续执行，且不阻塞其他皮肤。右键点击「文房 › 启动器」磁贴现在会正常打开该磁贴的专属菜单（打开、在访达中显示、重命名、更换项目、移除项目），而不再误弹卡片菜单。
- **`SavePosition=0` 时的显示器变更重定位。** 当关闭「保存位置」且本次运行尚未手动拖动皮肤时，连接、断开显示器或更改分辨率现会重新按已保存的 `WindowX` 与 `WindowY`（含 `@N` 显示器编号、百分比、边缘修饰与锚点）计算位置；已发生的临时拖动仍限制在活动显示器内且不写入磁盘。

### 已知限制

- 仅限 Windows 的插件 DLL 与 Windows 可执行程序仍无法在 macOS 上运行；`Manage → Game mode`、命令行 `[!Launch][!Bang]...` 参数及 `#SETTINGSPATH#Crashes\` 自动崩溃转储暂未实现。
- 硬件传感器读数因 Mac 机型而异且为近似值，Windows 字体会替换为相近的 Mac 字体。
- Skin Studio 与兼容性提示目前仍为英文；Debug 与打包器中的 38 种语言译文尚待母语者在 Weblate 上审校。
- 打包器生成的 `.rmskin` 包及细节边缘情况尚待在 Windows 桌面上与 Rainmeter 进行实际对照。

### 升级说明

- 从 1.1.0 及更早版本升级会完整保留原有皮肤、布局与设置，并自动补齐「文房 · 启动器」随附的快捷指令。在更新提示中点击 **Update**，或在 Deskset 菜单中选择 **Check for Updates…**；若通过 Homebrew 安装可执行 `brew upgrade --cask deskset`，也可以直接下载对应你 Mac 架构的 `.dmg` 安装包。依然支持 macOS 13 及以上的 Apple 芯片和 Intel Mac。

[查看此版本的全部改动](https://github.com/jokyme/Deskset/compare/v1.1.0...v1.1.1)

## 1.1.0

这一版在引擎、measure、绘制、宿主界面、Debug 窗口、Skin Studio 以及兼容性文档上全面对齐 Rainmeter 5.0，同时保留了 macOS 特性与既有皮肤兼容性。

### 新增

- **应用外观主题（`UITheme`）。** 在设置中切换「跟随系统 / 浅色 / 深色」（`UITheme=0|1|2`），实时作用于管理窗口、设置、关于、Debug、打包器、新建皮肤、代码编辑器、Skin Studio、菜单、弹窗及皮肤工具提示；普通布局加载时会保留 `UITheme` 与 `DisableAutoUpdate`。
- **`Plugin=Mouse` 屏幕捕获遮罩。** 新增 `!Mouse:StartCapture` / `!Mouse:StopCapture`，支持 `CaptureOverlayColor` 与 `CaptureOverlayCursorName`（默认 `ARROW`）。
- **音频活动动作。** 为 `AudioLevel` 父 measure 新增 `OnAudioStartAction` 与 `OnAudioEndAction`，在非静音音频开始或回落到静音时触发。
- **可见性与环境变量扩展。** 基于窗口遮挡检测驱动 `Update=... | Invisible ...` 与 `OnVisibilityChangeAction`；支持正式名称 `OnDisplayMetricsChangeAction`（保留 `OnDisplayMetricsChange` 兼容别名）、支持嵌套变量的 `[%Variable]` 环境变量查找，以及 `!WriteKeyValue` 中的 `#CRLF#` 展开。
- **Debug Meters 检查与多语言化。** `Debug → Skins` 在 Measures 和 Variables 之外新增 Meters 检查，提供 `Edit meter` / `Edit variable` 跳转与 `⌘R` 刷新；Log 页增加级别图标；Debug、监视编辑器与皮肤打包器现已接入全部 38 种语言。

### 变更与改进

- **调整设置分页与菜单栏菜单。** 设置重新划分为「用户界面」、「通用」与「皮肤」（将 Reset statistics 移至 **Debug → Network**），主菜单移除独立的 `Open Log` 项。
- **Debug 标签页顺序与 Plugins 列表。** 标签页顺序调整为 `Log`、`Skins`、`Plugins`、`Display`、`Network`；`Plugins` 页过滤掉已提升为 5.0 内置 measure 的项目。
- **内置 measure 提升与 Skin Studio 补齐。** 更新 EditorSchema、LiveOptions、IniHighlighter、IniDiagnostics 与 BangCatalog，补全 `SVG`、`TextEdit`、`StringAlign=Justify*`、`LineJoin`、`ARROW` 捕获光标、19 个已内置化 5.0 measure（保留旧 `*Plugin` 别名）、measure 与 meter 上的 `@Inherit`、`[%EnvVar]` 语法高亮及 `SVGImage` / `@Inherit` 诊断检查。
- **皮肤打包器与自动更新检查。** 调整打包器窗口尺寸（默认 `680×400`，最小 `600×370`）、显示 32/64 位插件完整路径及悬停提示，并在当前所选路径打开文件选择面板；后台自动更新检查改为启动 5 分钟后触发，双向同步 `DisableAutoUpdate` 与 `DisableVersionCheck`，并在新版本发布前不再重复提示用户点 Cancel 取消的版本。
- **NowPlaying 封面与 Spotify 控制。** 新增 `.webp`、`.avif` 与 `.ogg` 内嵌封面解码，并在 macOS 上故意保留了 Spotify 的 `OpenPlayer` / `ClosePlayer` / `TogglePlayer` 控制。
- **DragDrop、UsageMonitor 与旧版 WebParser bang 兼容。** 为 DragDrop 补齐 20 ms `OnOverAction` 悬停计时与 `[$File]` 替换；`UsageMonitor` 首次采样不再被 `UpdateDivider` 跳过；保留 `!WebParser:UpdateData` / `!WebParser:ResetData` 作为 `!WebParser:Refetch` / `!WebParser:ClearResults` 的兼容别名。

### 修复

- 修复 `[$SkinPhysical*]` 与 `[$DisplayPhysical*]` 缩放计算，使其仅乘以显示器 backing scale，不受皮肤缩放影响。
- 选中皮肤期间禁用其上下文菜单与状态接口中的 `Draggable`、`Click Through` 与 `Keep on Screen` 开关。
- 修复连续窗口淡入淡出叠加时的透明度跳变、Lua `Meter:SetW` / `SetH` 立即生效与 `string.uc*` UTF-8 区域语义、`TextEdit` `InitialText` 热更新一致性，以及 `StringAlign=Justify*` 与 `LineJoin` 渲染。

### 已知限制

- 仅限 Windows 的插件 DLL 与 Windows 可执行程序仍无法在 macOS 上运行；`Manage → Game mode`、命令行 `[!Launch][!Bang]...` 参数及 `#SETTINGSPATH#Crashes\` 自动崩溃转储暂未实现。
- 硬件传感器读数因 Mac 机型而异且为近似值，Windows 字体会替换为相近的 Mac 字体。
- Skin Studio 与兼容性提示目前仍为英文；Debug 与打包器中新增的 38 种语言译文尚待母语者在 Weblate 上审校。
- 打包器生成的 `.rmskin` 包及细节边缘情况尚待在 Windows 桌面上与 Rainmeter 进行实际对照。

### 升级说明

- 从 1.0.0 升级会完整保留原有皮肤、布局与设置。在更新提示中点击 **Update**，或在 Deskset 菜单中选择 **Check for Updates…**，也可以直接下载对应你 Mac 架构的 `.dmg` 安装包。依然支持 macOS 13 及以上的 Apple 芯片和 Intel Mac。

[查看此版本的全部改动](https://github.com/jokyme/Deskset/compare/v1.0.0...v1.1.0)

## 1.0.0

Deskset 1.0 是第一个稳定版：把 Rainmeter 在 Windows 上的完整体验原生搬到了 Mac 上。和 0.6.1 相比表面上变化不大；这个版本号的意思是，0.x 各版积累下来的东西——皮肤引擎、文房小组件、Skin Studio、布局、应用内更新和 38 种语言——已经完整到可以放心使用了。

### 这一版适合谁，接下来做什么

- **1.0.0 面向从 Windows 迁移过来的 Rainmeter 用户。** 它提供的是你在 Windows 上熟悉的那套完整 Rainmeter 体验，皮肤在 Mac 上原生运行。
- **之后的版本将转向 Mac 本身。** 界面、易用性（UI/UX）以及与 macOS 的契合度都会逐步针对 Mac 优化。如果你是 Mac 用户、以前没用过 Rainmeter，建议使用之后发布的最新版本，而不是 1.0.0。

### Deskset 1.0 一览

- **Mac 上的桌面小组件。** 随附的「文房」系列：时钟、日历、天气、系统监视、音乐控制、黑胶唱机、音频频谱、照片、便签、待办、计时器和文件夹启动器，有浅色和深色两种外观、多种尺寸，以及中英文标签。
- **运行 Rainmeter 皮肤，包括 Rainmeter 5.0 的皮肤。** 双击 `.rmskin` 安装包，或用 Deskset 打开 `.zip` 和皮肤文件夹。Meter（包括 SVG 图形和 TextEdit 输入框）、measure、公式、变量、bang、鼠标动作、拖放、Lua 脚本，以及 Rainmeter 自带插件中除两个以外的全部，都在 macOS 上原生运行，另有十个常用第三方插件。[兼容性指南](docs/COMPATIBILITY.zh-CN.md)列出了与 Windows 的每一处已知差异。
- **原生、轻量。** 不用网页视图。每个小组件都是一个轻量的桌面面板，可以贴在桌面层、和普通窗口并列或始终置顶，支持点击穿透、贴边、淡入淡出、缩放和位置记忆。
- **Mac 风格、传感器和天气。** macOS 26 上的 Liquid Glass（更早的系统上是磨砂模糊）、SF Symbols、Apple 系统字体，以及跟随浅色和深色模式的颜色；读取 Mac 的温度、风扇转速、功耗和处理器频率；天气预报来自 MET Norway，日出日落和月相离线计算。
- **Skin Studio 和皮肤打包器。** 一边看实时预览一边改皮肤代码，并在 Mac 上制作 `.rmskin` 安装包。
- **管理、布局、更新和调试。** 保存桌面布局、收藏夹、Debug 窗口、安全启动，以及在 Deskset 内下载、校验并安装的更新。
- **38 种语言**，欢迎在 [Weblate](https://hosted.weblate.org/projects/deskset/) 上指正。

### 变更与改进

- **处理器占用略有下降。** 发布版现在重新以整个模块为单位编译；0.5 和 0.6 各版是逐文件编译的。按我们的测量，皮肤每次更新少用 8–18% 的处理器时间。
- 构建时会检查应用仍能在 macOS 13 上运行；删掉了约 72,000 行已经没有任何地方使用的代码；十二组此前悄悄停跑的应用自测恢复运行。

### 已知限制

- 只有 Windows 版的插件（DLL）和皮肤启动的 Windows 程序无法在 Mac 上运行。皮肤仍会加载，其「兼容性提示」会列出缺少的部分。
- 硬件传感器读数因 Mac 机型而异，且只是近似值，因为 Apple 没有公开这些数据。
- Windows 字体会替换成相近的 Mac 字体，文字可能略宽或略窄。
- 译文还没有经过母语者校对；皮肤编辑器（Skin Studio）、兼容性提示和 Debug 窗口暂时还是英文。选择阿拉伯语或希伯来语时，只有 Mac 的系统语言本身是右到左时，窗口才会按右到左排列。
- 皮肤打包器做出的安装包还没有在 Windows 上的 Rainmeter 里实际安装测试过。

### 升级说明

- 你的皮肤、已保存的布局和设置都会保留，从 0.6.1 升级后行为没有任何变化。在更新提示里点 **Update**，或在 Deskset 菜单里选 **Check for Updates…**，也可以下载适合你 Mac 的磁盘映像。仍然支持 macOS 13 及以上的 Apple 芯片和 Intel Mac。

[查看此版本的全部改动](https://github.com/jokyme/Deskset/compare/v0.6.1...v1.0.0)

## 0.6.1

这一版让各语言的译文读起来更自然，新增了制作 `.rmskin` 安装包的皮肤打包器，点击小组件的空白处也重新能点到下面的东西了。

### 新增

- **皮肤打包器。** 在 Mac 上制作 `.rmskin` 安装包，步骤与 Rainmeter 的 Skin Packager 一致：填写安装包的名称、作者、版本和横幅图像，选择要包含的皮肤、布局和插件，以及安装后要加载什么。在管理窗口皮肤列表上方「新建皮肤」旁边的盒子图标打开。生成的安装包采用 Windows 上 Rainmeter 安装器读取的格式。
- **在 Weblate 上翻译。** 现在任何人都可以在浏览器里通过 [Weblate](https://hosted.weblate.org/projects/deskset/) 改进 Deskset 在自己语言里的译文，不需要会用 Git。

### 变更与改进

- **重新翻译。** 38 种语言全部重新翻译，采用各语言 macOS 的惯用术语和自然的说法，不再逐字照搬英文。部分英文原文也一并改写，比如皮肤自行隐藏时的提示。
- 在需要区分的语言里，「编辑」菜单和「编辑」按钮现在用不同的词，例如法语分别是 “Édition” 和 “Modifier”。
- 管理窗口的皮肤列表会自动加宽，较长的语言里「正在运行的皮肤」菜单不再被截断。

### 修复

- 点击皮肤的透明区域时，点击会重新传到下面的桌面图标和窗口。从 0.2.0 起，皮肤所在的整个矩形区域都会拦住点击。

### 已知限制

- 译文还没有经过母语者校对，欢迎在 [Weblate](https://hosted.weblate.org/projects/deskset/) 上指正。
- 皮肤编辑器（Skin Studio）、兼容性提示和 Debug 窗口暂时还是英文。
- 皮肤自己绘制的内容不会被翻译：皮肤保留它自己的文字，Time measure 仍按 Rainmeter 的规则默认输出英文。
- 选择阿拉伯语或希伯来语时文字会翻译，但只有 Mac 的系统语言本身是右到左时，窗口才会按右到左排列。
- 皮肤打包器做出的安装包还没有在 Windows 上的 Rainmeter 里实际安装测试过。

### 升级说明

- 你的皮肤、已保存的布局和设置都会保留。从 0.5.2 升级的话：如果 Deskset 支持你 Mac 的系统语言，界面会自动显示该语言（见 0.6.0）；想继续用英文界面，在「设置 › 通用 › 语言」里选 English 即可。仍然支持 macOS 13 及以上的 Apple 芯片和 Intel Mac。

[查看此版本的全部改动](https://github.com/jokyme/Deskset/compare/v0.6.0...v0.6.1)

## 0.6.0

这一版开始说你的语言：Deskset 的菜单、窗口和提示框现在支持 38 种语言。

### 新增

- **38 种语言。** 菜单栏菜单、皮肤菜单、管理窗口、设置、关于、皮肤安装器，以及更新、安装和重启的对话框，都翻译成了与 Rainmeter 相同的语言：阿拉伯语、保加利亚语、中文（简体和繁体）、克罗地亚语、捷克语、丹麦语、荷兰语、爱沙尼亚语、芬兰语、法语、德语、希腊语、希伯来语、匈牙利语、印度尼西亚语、意大利语、日语、韩语、拉脱维亚语、立陶宛语、马来语、挪威语（书面挪威语）、波兰语、葡萄牙语（巴西和葡萄牙）、罗马尼亚语、俄语、塞尔维亚语（西里尔和拉丁字母）、斯洛伐克语、斯洛文尼亚语、西班牙语、瑞典语、泰语、土耳其语、乌克兰语和越南语。系统权限提示也一并翻译。
- **语言设置。** 在「设置 › 通用 › 语言」里选择 Deskset 的语言，或者跟随 Mac 的系统语言；切换后 Deskset 会询问是否立即重新启动。「系统设置 › 通用 › 语言与地区 › 应用程序」里设置的是同一个选项。

### 已知限制

- 这些译文是初稿。如果你熟悉其中某种语言，欢迎帮忙改进，做法见[翻译说明](CONTRIBUTING.md#translations)。
- 皮肤编辑器（Skin Studio）、兼容性提示和 Debug 窗口暂时还是英文。
- 皮肤自己绘制的内容不会被翻译：皮肤保留它自己的文字，Time measure 仍按 Rainmeter 的规则默认输出英文。
- 选择阿拉伯语或希伯来语时文字会翻译，但只有 Mac 的系统语言本身是右到左时，窗口才会按右到左排列。

### 升级说明

- 你的皮肤、已保存的布局和设置都会保留。如果 Deskset 支持你 Mac 的系统语言，界面会自动显示该语言；想继续用英文界面，在「设置 › 通用 › 语言」里选 English 即可。仍然支持 macOS 13 及以上的 Apple 芯片和 Intel Mac。

[查看此版本的全部改动](https://github.com/jokyme/Deskset/compare/v0.5.2...v0.6.0)

## 0.5.2

这一版在 Mac 上实现了更多 Rainmeter 5.0 的鼠标和工具提示选项，点击穿透的皮肤也重新可以直接操作了。

### 新增

- **工具提示样式。** `ToolTipIcon` 在工具提示标题前显示图标（Info、Warning、Error、Question、Shield 或图标文件），`ToolTipType=1` 显示气泡样式，`ToolTipWidth` 设置文字换行的宽度。
- **全部内置光标。** `MouseActionCursorName` 的所有名称现在都有对应光标，包括 HELP、BUSY、WAIT、PEN、UPARROW 以及移动和对角调整光标。皮肤 `@Resources\Cursors` 文件夹中的自定义 `.cur`、`.ani` 文件也能使用；动画光标显示第一帧。
- **操作点击穿透的皮肤。** 在点击穿透的皮肤上按住 ⌘ 或 Control，就能拖动它、用 Control 点按打开菜单，或用 Control-Option 点按选中它。

### 调整与改进

- `Blur`、`BlurRegion` 和模糊类 bang 现在不产生效果，也不再显示兼容性提示，与 Windows 10 及以上的 Rainmeter 5.0 一致。
- 安装要求比 Rainmeter 5.0 更新版本的皮肤包时会显示警告，但仍然可以安装。

### 修复

- 修复 Manage 窗口恢复最小尺寸时的布局循环，它可能导致 Deskset 意外退出。

### 升级说明

- 你的皮肤、已保存的布局和设置都会保留。仍然支持 macOS 13 及以上的 Apple 芯片和 Intel Mac。

[查看此版本的全部改动](https://github.com/jokyme/Deskset/compare/v0.5.1...v0.5.2)

## 0.5.1

这一版修复了安装皮肤包后闪退的问题，以及若干皮肤引擎的兼容性问题。

### 修复

- 修复安装皮肤包后，或在 Manage 窗口中先选中带元数据的皮肤、再选中皮肤文件夹时，Deskset 意外退出的问题。
- TextEdit 的 `InitialText` 现在会在首次获得焦点前跟随动态变量更新；`!TextEdit:Reset` 会恢复这一行为，直到下次获得焦点。失去焦点或提交后仍会保留已编辑文本。
- measure 动作现在可安全更新自身：有限的动作链不再崩溃或重复触发变化通知，更新过程中移除带编号的条件也能正常处理。
- Time 数据源现在会在读取选项时计算括号包围的 `TimeStamp` 公式，支持变量和数据源引用。空时间戳的既有行为保持不变。
- RunCommand 的 `Close` 现在会持续收集输出直到程序退出，不再提前执行 FinishAction 或截断 OutputFile。`Timeout` 仍保留独立的提前完成行为。

### 升级说明

- 你的皮肤、已保存的布局和设置都会保留。仍支持 macOS 13 及以上版本的 Apple 芯片和 Intel Mac。

[查看此版本的全部改动](https://github.com/jokyme/Deskset/compare/v0.5.0...v0.5.1)

## 0.5.0

这一版让皮肤的管理与调试更顺手，完善了文本输入与图形渲染，并补齐了更多 Rainmeter 5.0 控制项。

### 新增

- **收藏夹与自动发现新皮肤。** 可将常用皮肤加入收藏夹快捷访问；新复制进来的皮肤文件夹和变体会自动识别，无需手动刷新桌面。
- **独立的 Debug 调试窗口。** 查看实时日志、数据源数值与变量、表达式监视、显示器、网络接口以及内置插件实现；皮肤文件改动后可直接刷新所选皮肤。
- **更完整的位置控制。** 支持选择显示器、以屏幕右侧或底部为基准定位、使用百分比坐标，以及从 Manage 直接定位并高亮已加载的皮肤。
- **全局拖拽锁定。** 可在 General 设置中一键禁止鼠标拖动所有皮肤，同时不改动各个皮肤原本保存的 Draggable 设置。
- **Safe Start 安全启动与重启控制。** 当启动异常时，可恢复默认桌面并保留原有皮肤文件与上一份布局备份；支持从菜单或皮肤命令直接重启 Deskset。
- **网络累计流量持久化。** 网络累计收发统计在应用重启后继续保留；可在 General 设置中清空，或通过 `!ResetStats` 重置。
- **新建皮肤、模板管理与添加元数据。** 在 Manage 中创建文件夹、根目录 `@Resources` 与 UTF-16 皮肤文件，保存、编辑和删除可复用模板；当皮肤缺少 `[Metadata]` 段时，可一键插入包含五个标准空白字段的 `[Metadata]` 段。

### 调整与改进

- **更完整的皮肤右键菜单。** 点击皮肤配置名即可打开所在文件夹，支持从同一根目录下切换加载其他皮肤、从 Help 打开手册，以及选择接近完全透明的 `~100%` 透明度预设。
- **皮肤缩放与多皮肤多选。** 可在 Manage 或皮肤菜单中调整单个皮肤缩放，设置全局默认缩放或强制统一缩放；支持同时框选或多选多个皮肤，一起移动、缩放和修改设置。
- **更完善的文本输入。** TextEdit 组件支持剪贴板操作、撤销与重做、光标移动、选区与滚动，并对只读和密码输入框提供相应限制。
- **更丰富的图形渲染支持。** SVG 组件支持渐变、`defs`/`use` 复用定义、裁剪路径与内嵌图片；Histogram 直方图支持图片旋转与颜色矩阵。剩余差异见[兼容性说明](docs/COMPATIBILITY.md)。
- **更清晰的安装选项。** 安装皮肤包时可选择是否加载附带的皮肤或布局、是否备份被替换的皮肤；现代合并式安装包会保留无关文件，不再生成多余的整包备份。
- **支持更多 Rainmeter 命令。** 新增目标皮肤前置的命令写法、复合分组选择器、媒体键发送命令以及动态锚点切换。
- **持久化文件日志与更清晰的版本信息。** 文件日志开关状态在重启后保持不变；About 窗口显示并支持复制版本号、构建号、架构与路径详情，Debug 窗口标明随 Deskset 内置的插件实现。

### 修复

- 修复缩放到非 100% 后，原生皮肤背景、绘制内容与鼠标点击位置出现偏移的问题。
- 文件拖放操作现在会遵循删除确认与替换设置，并在替换失败时安全回滚。
- 当 `!ActivateConfig` 指向已在运行的同一变体时，只将其置前，不再重新加载或重置其数据源状态。

### 升级说明

- 已有皮肤、保存的布局和设置会完整保留。更新或替换应用前请先保存打开的编辑内容。
- 继续支持 macOS 13 及以上，以及 Apple silicon 和 Intel Mac。Windows 专用插件和程序仍无法直接在 macOS 上运行。

[查看此版本的全部改动](https://github.com/jokyme/Deskset/compare/v0.3.0...v0.5.0)

## 0.3.0

这一版新增了桌面布局保存与切换、应用内下载并安装更新，以及更清晰的安装向导体验。

### 新增

- **保存与切换桌面布局。** 可在 Manage 中保存、加载、编辑和删除桌面布局，也可直接从菜单栏快速切换布局。支持保存空布局、排除未加载的皮肤，或一并保存当前壁纸；加载普通布局前会自动将当前桌面保存为 `@Backup`。
- **布局命令与安装包支持。** 支持通过 `!LoadLayout` 加载布局、用 `!Manage Layouts` 打开布局标签页，或在安装皮肤包时直接应用其中附带的布局。
- **应用内一键更新。** 可从菜单或 General 设置检查更新（默认开启每日自动检查）。点击 **Update** 即可在应用内下载并校验适合当前 Mac 架构的安装包，随后点击 **Install and Relaunch** 完成替换与重启（重启前会提示保存未保存的编辑）。也可以选择 **Later** 稍后安装，或点 **Skip This Version** 跳过该版本的自动提醒。

### 调整与改进

- **更清晰的原生更新与安装窗口。** 更新与安装面板现在会显示进度、版本详情与易读的错误说明，适配深浅色外观与键盘操作。
- **磁盘映像与引导安装优化。** 磁盘映像包含自定义背景、拖拽到 Applications 的箭头及中英文安装说明；直接从磁盘映像打开 Deskset 即可安装或替换现有版本，校验签名、阻止降级，并在替换失败时保留旧版本以便恢复。
- **更完整的布局还原。** 布局会完整保留皮肤设置、保存的位置与锚点，并支持 Rainmeter 5.0 的 `Zoom`（10–500%）；切换布局时会等待旧皮肤的关闭动作完成后再加载新桌面。

### 修复

- 修复从磁盘映像安装应用后停留在进度窗口、未能自动打开已安装副本的问题。
- 修复退出并重新打开 Music 后，播放控制与音频频谱的恢复问题。

### 升级说明

- 从 0.2.0 或 0.2.1 升级时，请下载本版本的 DMG 或 ZIP 并替换应用；升级到 0.3.0 后即可使用应用内更新。
- 已有皮肤、保存的布局和设置会保留。手动替换前请先保存打开的编辑并退出 Deskset。

[查看此版本的全部改动](https://github.com/jokyme/Deskset/compare/v0.2.0...v0.3.0)

## 0.2.1

这一版新增了更新检查和提示，改善了安装体验，并修复了 Music 重启后音乐组件的恢复问题。

### 新增

- **检查更新与新版提示。** 可从 Deskset 菜单或 General 设置中检查更新。默认每天自动检查一次，每个新版本只自动提示一次，也可关闭自动检查。点击 **View Update** 会打开 GitHub 发布页，供你下载适合自己 Mac 的版本；不会自动下载或安装更新。

### 调整与改进

- **全新的磁盘映像安装界面。** 加入专属背景、指向 Applications 的拖拽箭头，以及中英双语安装提示。
- **引导安装与替换旧版。** 打开磁盘映像中的 Deskset 即可选择安装或替换已有版本。安装器会校验复制后应用的签名、防止降级覆盖，并要求先退出正在运行的副本；替换失败时保留原应用以便恢复。

### 修复

- 修复退出并重新打开 Music 后，播放控件与音频频谱无法正常恢复的问题。

### 升级说明

- 替换应用前，请退出 Deskset 并保存编辑。已有皮肤、设置和桌面布局会保留。
- 继续支持 macOS 13 及以上，以及 Apple silicon 和 Intel Mac。

[查看此版本的全部改动](https://github.com/jokyme/Deskset/compare/v0.2.0...v0.2.1)

## 0.2.0

这一版带来了全新的桌面小组件、更直观的代码与预览布局，以及对更多 Rainmeter 皮肤的支持。

### 新增

- **全新的 Stationery 小组件套装。** 时钟、日历、天气、系统状态、音乐播放、音频频谱、照片、待办、计时器和启动器等，让你按自己的需要布置桌面。提供深浅外观和中英文选项，多个组件可选不同尺寸。
- **天气和日出日落。** 按城市、Mac 所在时区或当前位置查看天气预报，也能查看日出、日落和月相。使用当前位置时需要允许定位。
- **更多 Mac 硬件信息。** 在桌面查看温度、风扇转速、功耗等读数；可显示的项目因 Mac 型号而异，读数为近似值。
- **更贴近 macOS 的外观。** 小组件可使用系统图标、字体和随深浅模式变化的颜色，并支持 macOS 26 的 Liquid Glass 效果；较早系统使用磨砂模糊效果。

### 调整与改进

- **重新整理皮肤编辑器。** 代码与实时预览并排显示，方便一边修改、一边查看效果。原有的可视化编辑界面（画布拖拽、图层列表、组件库和属性面板）已移除；编辑器界面目前为英文。
- **支持更多 Rainmeter 皮肤。** 新增对多项 Rainmeter 5.0 功能的支持，包括矢量图形、文字输入和文件拖放。部分功能仍有差异，详见[兼容性说明](docs/COMPATIBILITY.zh-CN.md)。
- **更清楚的权限提示。** 音乐和音频组件能区分“没有播放内容”和“尚未获得访问权限”，方便找到没有数据的原因。

### 修复

- 改善部分旧皮肤的文字编码识别，减少中文等文字显示乱码的问题。
- 修复黑胶唱片组件切换歌曲后，标题、歌手或封面没有及时更新的问题。
- 改善音频恢复后的频谱响应，并让频谱条在静音时仍可见，除非开启了闲置隐藏。
- 修复皮肤卸载、关闭时的部分稳定性问题。

### 升级说明

- 继续支持 macOS 13 及以上，以及 Apple silicon 和 Intel Mac。
- Stationery 成为新的默认组件套装。从 0.1.0 升级会保留原有的 Deskset 示例皮肤和桌面布局；新组件可在 Manage Skins（管理皮肤）中选择加载。
- Windows 专用插件和程序仍无法直接在 Mac 上运行。

[查看此版本的全部改动](https://github.com/jokyme/Deskset/compare/v0.1.0...v0.2.0)
