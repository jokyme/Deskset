# Deskset

**原生 macOS 桌面小组件、灵动岛、小组件工坊，以及永久免费的 Rainmeter 皮肤引擎。**

[![CI](https://github.com/jokyme/Deskset/actions/workflows/ci.yml/badge.svg)](https://github.com/jokyme/Deskset/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/jokyme/Deskset?include_prereleases&sort=semver)](https://github.com/jokyme/Deskset/releases)
[![License: GPL-3.0](https://img.shields.io/badge/license-GPL--3.0-blue)](LICENSE)
![macOS 14+](https://img.shields.io/badge/macOS-14%2B-lightgrey)
![Apple 芯片与 Intel](https://img.shields.io/badge/Mac-Apple%20silicon%20%7C%20Intel-lightgrey)

[English](README.md) · [官网](https://ideskset.com) · [下载 (Releases)](https://github.com/jokyme/Deskset/releases) · [更新日志](CHANGELOG.zh-CN.md) · [讨论区](https://github.com/jokyme/Deskset/discussions)

![macOS 上的 Deskset — 原生桌面小组件与灵动岛](docs/images/deskset-hero-zh.jpg)

Deskset 在 Mac 桌面上放置实时更新的原生小组件：时钟、日历与日程、天气、系统监控、音乐播放、音频频谱、待办、便笺、启动器、AI 订阅额度……同时提供刘海**灵动岛**、内置**小组件工坊（Widget Studio）**，以及永久免费的 **[Rainmeter](https://www.rainmeter.net) 皮肤引擎**——把 Windows 世界里海量的 `.rmskin` / `.ini` 皮肤直接搬到 Mac 上原生运行。

完全基于 Swift、SwiftUI 与 AppKit 原生构建，无 WebView 开销、后台低占用，支持 39 种语言。

## 名字的由来

*Desk set* 指书桌上成套摆放的物件：时钟、日历、笔座、墨水瓶，都是工作时会随手瞥一眼的小东西。Deskset 把这一套搬到了 Mac 的桌面上。

## 核心功能

### 原生桌面小组件：玻璃与极简两套外观

内置组件统一对齐 16 pt 桌面吸附网格，提供**小 / 中 / 大**三种尺寸与流畅翻折动效、多显示器位置记忆，以及两套贴合 macOS 质感的原生外观：

- **玻璃（Glass）：** 通透的原生毛玻璃卡片，自动跟随系统浅色与深色模式。
- **极简（Minimal）：** 去掉卡片底板，让数字、翻页时钟与图表直接浮在壁纸上。

全局外观免费自由切换；升级 Deskset Pro 后支持同一桌面逐个组件混搭玻璃与极简外观。

![Deskset 极简无背景小组件悬浮在桌面壁纸上的效果](docs/images/deskset-minimal-zh.jpg)

![Deskset 编辑桌面模式：浅色玻璃小组件、16 pt 吸附网格与对齐参考线](docs/images/deskset-edit-desktop-zh.jpg)

### 永久免费运行 Rainmeter 皮肤

直接导入 Windows 世界的 `.rmskin` 安装包、`.zip` 压缩包、`.ini` 皮肤或文件夹，在 macOS 上原生运行（含 Rainmeter 5.0 特性）：

- 支持各类组件（含 SVG 矢量图形与可交互输入框）、数据源、公式、变量、Bang、鼠标动作、文件拖放，以及内置沙盒限制的 Lua 5.1.5 脚本。
- 原生重写常用插件：`AudioLevel`、接 Apple Music / Spotify 的 `NowPlaying`、`WebParser`、`WiFiStatus`、`InputText`、`FileInfo`、`FolderInfo`，并内置 Mac 硬件传感器读取（温度、风扇转速、功耗、CPU 频率，自动映射 CoreTemp、SpeedFan 与 MSI Afterburner 皮肤）。
- 在**组件库（`⌘N`）**中统一管理原生 `Deskset 引擎` 组件与 `Rainmeter 引擎` 皮肤。

![Deskset 组件库界面，统一展示 Deskset 引擎与 Rainmeter 引擎组件](docs/images/deskset-library-zh.jpg)

<details>
<summary>查看内置 23 款 Rainmeter 文房（Stationery）示例皮肤（深色与浅色）</summary>

![Deskset 自带 23 款 Rainmeter 文房示例皮肤的深色与浅色主题](docs/images/example-skins.jpg)

</details>

### 灵动岛（Dynamic Island）

让高频控制与提醒自然收进 MacBook 刘海区域（无刘海显示器自动悬浮于菜单栏下方）：

- **永久免费：** Apple Music / Spotify 媒体播放控制、系统音量与亮度 HUD、到点提醒，以及 3 项文件暂存架。
- **全屏自动隐藏（默认开启）：** 进入全屏应用、看视频或玩游戏时自动收起灵动岛，暂停刘海悬停/拖放感应，并将音量与亮度按键平滑交回系统原生 HUD。
- **Deskset Pro：** 专注与倒计时常驻双翼、快捷工具箱（专注、计算器+汇率、剪贴板、速记、镜子、快捷指令）、24 项文件暂存架、划词/复制即译，以及本机 AI Agent 状态与交互审批（*Beta*，支持 Claude Code 与 Codex）。

![Deskset 灵动岛四种形态：媒体控制、专注双翼、日程提醒与系统音量 HUD](docs/images/deskset-island-zh.jpg)

### 内置小组件工坊（Widget Studio）与 `.deskpack`

无需配置外部构建环境，直接在应用内（`⇧⌘N`）编写自己的原生小组件，或随时打开社区 `.deskpack` 查看并修改源码：

- **手写与导出永久免费：** 内置语法高亮 TSX 代码编辑器、多语言文件管理、实时 SwiftUI 预览、热重载、控制台诊断，以及 `.deskpack` 一键导出。
- **沙盒化社区运行时：** 社区与自制 `.deskpack` 组件运行在独立的 JavaScriptCore 隔离域中，由 SwiftUI 原生渲染，无法触碰本机文件、钥匙串、剪贴板或验证码。
- **Deskset Pro：** 自带密钥（BYOK）AI 编程助手、报错一键 AI 修复，以及实验性 Rainmeter 转原生小组件 AI 转换（*Pro 实验室*）。

![Deskset 小组件工坊：TSX 代码编辑器、项目文件树、实时预览与自定义选项调试](docs/images/deskset-studio-zh.jpg)

### 免费版与 Deskset Pro 边界

Deskset 免费下载，并提供 **14 天免绑卡 Pro 完整试用**。试用到期后，所有免费小组件、Rainmeter 皮肤与你的配置全部保留。价格与详细对比见 [ideskset.com](https://ideskset.com)。

- **永久免费：**
  - 完整 Rainmeter 皮肤运行引擎（`.rmskin` / `.ini` / `.zip` / 文件夹）。
  - 核心原生桌面小组件（时钟、日历与日程、天气、待办、便笺、系统监控、电池、音乐、音频频谱、相册、倒数日、快捷启动、邮件、蓝牙设备、暂存架、习惯打卡、文件夹速览，以及 macOS 15+ 离线翻译）。
  - 全局玻璃 / 极简外观切换、单桌面布局与 16 pt 网格编辑。
  - 基础灵动岛（媒体控制、音量/亮度 HUD、核心到点提醒、3 项文件暂存架、全屏自动隐藏）。
  - 小组件工坊手工 TSX 编写、实时预览、热更新与 `.deskpack` 导出。
- **Deskset Pro（按需升级）：**
  - 10 款 Pro 小组件：专注、剪贴板历史（可选 AES-GCM 加密）、动态验证码（TOTP）、同步歌词、白噪音、防休眠、计算器+汇率、台风路径、AI 用量监控（*Beta*，支持 Claude、Codex、Gemini、Copilot、Cursor、Kimi Code、z.ai / GLM、OpenRouter）与查找设备（*实验室*）。
  - 单组件玻璃/极简混搭、多布局与智能自动切换（支持 macOS 专注模式过滤）、iCloud 同步与单组件触控 ID 锁定。
  - 完整灵动岛（常驻双翼、快捷工具箱、24 项暂存架、复制即译、AI Agent 状态与审批 *Beta*）。
  - 小组件工坊 BYOK AI 编程助手、报错一键 AI 修复与 Rainmeter AI 转换（*实验室*）。

---

## 系统要求

- **macOS 14 Sonoma 或更高版本**（Apple 芯片与 Intel 通用安装包）。
- 音频频谱与 Rainmeter `AudioLevel` 需 macOS 14.2+；离线翻译需 macOS 15+。
- **按需授权：** Deskset 不会在首次启动时集中索取权限，只在你添加相应组件或皮肤时按需请求（日历只读、邮件收件箱摘要自动化而不读正文、系统音频录制、音乐播放器控制、蓝牙或 Rainmeter Wi-Fi/天气所需定位服务）。

## 安装

通过 [Homebrew](https://brew.sh) 安装：

```bash
brew install --cask jokyme/tap/deskset
```

或者在 [GitHub Releases](https://github.com/jokyme/Deskset/releases) / [ideskset.com](https://ideskset.com) 下载通用安装包 `Deskset-X.Y.Z.dmg`，打开后将 **Deskset.app** 拖入「应用程序」。

- **自动更新：** 内置 Sparkle 自动更新（可在 **设置 › 通用** 或菜单栏 **检查更新…** 中触发）。
- **从旧版升级：** 先退出正在运行的旧版，将新版 `Deskset.app` 拖入「应用程序」，并将旧的 `Deskset Pro.app` 移入废纸篓。原有 Rainmeter 皮肤、小组件、布局、iCloud 同步与许可证会自动保留。

## 安全与隐私

- **社区 `.deskpack` 小组件**运行在独立的 JavaScriptCore 隔离域中，无法访问本机文件、钥匙串、剪贴板、邮件或动态验证码。
- **Rainmeter 皮肤本质上是程序**：可以运行 Lua 脚本、抓取网页或执行命令，请只安装来源可信的皮肤。安全说明与漏洞上报见 [SECURITY.md](SECURITY.md)。

## 已知限制与常见问题

- **仅限 Windows 的 Rainmeter 插件（DLL）与可执行程序**无法在 macOS 上运行。皮肤照常加载，右键 **Compatibility Notes** 会列出不支持的部分；完整说明见[兼容性文档](docs/COMPATIBILITY.zh-CN.md)。
- **硬件传感器**（温度、风扇、功耗、频率）无需特殊权限，但 Apple 未公开相关文档，可读项目因 Mac 型号而异且为近似值。
- **Windows 字体**会自动替换为相近的 Mac 字体，文字宽度可能略有差异。
- **组件无数据或权限曾被拒绝：** 前往 **系统设置 › 隐私与安全性**（系统音频录制、自动化、日历、蓝牙或定位服务）重新勾选 Deskset 即可。
- **菜单栏图标被隐藏：** 从「应用程序」中再次打开 **Deskset** 即可唤出窗口。
- **其他问题：** 欢迎在 [讨论区](https://github.com/jokyme/Deskset/discussions/categories/help) 提问，或提 GitHub Issue 反馈 bug 与皮肤兼容问题。

## 卸载

退出 Deskset，运行 `brew uninstall --cask deskset` 或将 `Deskset.app` 移到废纸篓。如需连同配置与缓存一并清除，执行：

```bash
brew uninstall --cask --zap deskset
```

或手动删除 `~/Library/Containers/com.deskset.pro`、`~/Library/Caches/com.deskset.pro` 与 `~/Library/Preferences/com.deskset.pro.plist`。

## 从源码构建

需要 Xcode 26（Swift 6.2）或更新版本：

```bash
git clone https://github.com/jokyme/Deskset.git
cd Deskset
bash scripts/build-app.sh
open build/Deskset.app
```

开发调试、自测（`swift run DesksetSelfTest`）与架构说明见 [CONTRIBUTING.md](CONTRIBUTING.md)。

## 参与贡献

欢迎贡献代码、皮肤兼容报告与文档——请先阅读 [CONTRIBUTING.md](CONTRIBUTING.md)，特别是其中的 **clean-room 规则**。

如果想帮助改进 Deskset 在你所用语言中的翻译，可以直接在 [Weblate](https://hosted.weblate.org/projects/deskset/) 上参与，无需会用 Git。

## 许可证

Copyright © 2026 jokyme.

Deskset 是自由软件，采用 [GNU 通用公共许可证 v3](LICENSE)。`DefaultSkins` 中的示例皮肤采用 MIT 许可，你可以自由在其基础上制作自己的皮肤。可选的 Deskset Pro 功能适用 [ideskset.com](https://ideskset.com) 的许可协议。第三方代码声明见 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。

Rainmeter 天气皮肤预报基于 [MET Norway](https://api.met.no/)（[CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)）的数据，离线城市名来自 [GeoNames](https://www.geonames.org/)（CC BY 4.0）；详情见 [docs/compat/weather.md](docs/compat/weather.md)（英文）。

Deskset 是独立项目，与 Rainmeter 没有关联，也未获其认可。“Rainmeter”是其所有者的商标，这里仅用于说明兼容性。Deskset 不包含任何 Rainmeter 代码，是依据 Rainmeter 公开文档独立实现的（clean-room）。
