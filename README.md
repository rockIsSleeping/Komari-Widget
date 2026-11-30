<div align="center">

# Komari-Widget

**原生 macOS 桌面层 Komari 服务器监控小组件 · 单文件 SwiftUI 零依赖构建**

简体中文 · [English](README_EN.md)

[![macOS](https://img.shields.io/badge/macOS-14.0%2B-000000?style=flat-square&logo=apple&logoColor=white)](https://www.apple.com/macos/)
[![Swift](https://img.shields.io/badge/Swift-5-F05138?style=flat-square&logo=swift&logoColor=white)](https://swift.org/)
[![Framework](https://img.shields.io/badge/SwiftUI-Charts%20%2B%20AppKit-0A84FF?style=flat-square)](#)
[![Dependencies](https://img.shields.io/badge/Dependencies-Zero-2EA043?style=flat-square)](#)
[![License](https://img.shields.io/badge/License-GPL--3.0-blue?style=flat-square)](LICENSE)

<br>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="assets/preview-dark.png">
  <source media="(prefers-color-scheme: light)" srcset="assets/preview.png">
  <img alt="Komari-Widget 桌面预览" src="assets/preview-dark.png" width="760">
</picture>

<sub>自动随 GitHub 深浅色主题切换预览</sub>

</div>

---

## 核心特性

<table>
  <tr>
    <td width="50%">
      <strong>⚡ 单文件零依赖编译</strong><br>
      全部代码收敛于单个 <code>KomariWidget.swift</code>，仅依赖系统 <code>AppKit</code>、<code>SwiftUI</code> 与 <code>Charts</code>，通过 <code>swiftc</code> 直接产出原生 <code>.app</code>，无需 Xcode 工程。
    </td>
    <td width="50%">
      <strong>🪟 桌面层原生融合</strong><br>
      常驻 <code>desktopIconWindow + 2</code> 系统桌面小组件层，支持<strong>毛玻璃</strong>与<strong>不透明卡片</strong>（贴近系统日历/备忘录风格）一键切换；「显示桌面」时稳固留驻，进入调度中心自动淡出。
    </td>
  </tr>
  <tr>
    <td width="50%">
      <strong>📈 全宽曲线与图内刻度</strong><br>
      10 分钟实时上下行速率曲线 100% 铺满卡片宽度，自适应单位刻度内嵌于网格线，边缘线性插值无断层。
    </td>
    <td width="50%">
      <strong>🟢 脉冲状态点与系统矢量图标</strong><br>
      左上角由 Core Animation GPU 驱动的雷达波纹脉冲点；右上角内置 16 种纯 SwiftUI 绘制的常见 OS 矢量图标与国旗（悬停显示完整系统名）。
    </td>
  </tr>
  <tr>
    <td width="50%">
      <strong>📊 负载、配额与可配置三网延迟</strong><br>
      一屏展示 CPU / 内存占用、当月流量、配额占比预警与重置倒计时；三网延迟探针支持在 <code>config.json</code> 自定义，无探针数据时自动收起。
    </td>
    <td width="50%">
      <strong>🔐 免密兼容、多屏记忆与息屏省电</strong><br>
      公开面板免 API Key 开箱即用，私有面板支持钥匙串与原生快速配置窗；多节点自动换行、状态栏在线数摘要、息屏自动暂停轮询。
    </td>
  </tr>
</table>

---

## 主题与动效

| 浅色模式 | 深色模式 & 脉冲动效 |
| :---: | :---: |
| <img src="assets/preview.png" alt="浅色模式预览" width="380"> | <img src="assets/preview-pulse.gif" alt="深色模式脉冲动效预览" width="380"> |

---

## 快速开始

### 环境要求

- **macOS 14.0 (Sonoma)** 及以上
- **Xcode Command Line Tools**（提供 `swiftc`，如未安装可执行 `xcode-select --install`）
- 一个已部署的 [Komari](https://github.com/komari-monitor/komari) 监控面板及 API Key

### 1. 编译、安装并注册开机自启

```bash
git clone https://github.com/rockIsSleeping/Komari-Widget.git
cd Komari-Widget
./install.sh
```

脚本会自动编译 `KomariWidget.app`、安装至 `~/Applications/KomariWidget.app`，并注册 `LaunchAgent` 实现登录自启与异常自动拉起。

### 2. 配置 Komari 面板地址（与可选 API Key）

启动后右键点击桌面卡片（或点击顶部菜单栏的服务器图标），选择 **面板与密钥设置…**，填入你的面板地址即可：

- **公开可读的 Komari 面板**：API Key 直接留空即可连接。
- **需要鉴权的私有面板**：在弹窗中填入 API Key（自动安全写入 macOS 钥匙串，不落盘），或用命令行写入：

```bash
security add-generic-password -U \
  -s komari-widget \
  -a komari.example.com \
  -w "YOUR_KOMARI_API_KEY"
```

> [!NOTE]
> 如需手动编辑完整配置，可在右键/菜单栏点击 **编辑配置…** 打开 `~/Library/Application Support/KomariWidget/config.json`，保存后点 **重新载入配置** 即刻生效。

> [!TIP]
> 仅需编译不安装时，可直接运行 `./build.sh`（产物位于 `build/KomariWidget.app`）。仓库也内置了 GitHub Actions（`release.yml`），推送 `v*` 标签即可自动构建 Apple Silicon + Intel 通用二进制 Release。

### 卸载

```bash
./uninstall.sh
```

> 卸载脚本会停止进程并移除 App 与 `LaunchAgent`，但会保留你的 `config.json` 与钥匙串中的 API Key，方便后续重装。

---

## 配置与交互

### `config.json` 参数说明

| 字段 | 类型 | 默认值 | 说明 |
| :--- | :--- | :--- | :--- |
| `baseURL` | `String` | `https://komari.example.com` | Komari 面板地址 |
| `keychainService` | `String` | `komari-widget` | 钥匙串服务名（对应 `-s`） |
| `keychainAccount` | `String` | `komari.example.com` | 钥匙串账号名（对应 `-a`） |
| `refreshSeconds` | `Double` | `10` | 实时数据刷新间隔（秒，最低 `3`） |
| `historyMinutes` | `Double` | `10` | 速率曲线展示的时间窗口（分钟） |
| `offlineAfterSeconds` | `Double` | `30` | 节点超过该秒数无上报判定为离线 |
| `columns` | `Int` | `4` | 每行最多展示的卡片数，超出自动换行（设为 `1` 即竖排） |
| `showLatency` | `Bool` | `true` | 是否显示三网延迟色块（无匹配探针时自动隐藏） |
| `latencyRegions` | `[String]` | `["浙江"]` | 延迟探针地区前缀列表（多地区自动取中位数，留空 `[]` 则直接匹配运营商名） |
| `latencyCarriers` | `[String]` | `["电信", "联通", "移动"]` | 延迟探针线路名列表 |
| `showStatusBarCount` | `Bool` | `true` | 是否在菜单栏图标旁显示在线节点摘要（如 `3/3`） |
| `cardStyle` | `String` | `"solid"` | 卡片背景样式：`"solid"`（类原生不透明卡片）或 `"glass"`（毛玻璃），支持右键一键切换 |
| `excludedNodeIDs` | `[String]` | `[]` | 需要隐藏的节点 UUID 列表 |
| `resetDays` | `[String: Int]` | `{}` | 每月流量重置日，键支持节点 UUID 或节点名 |

### 常用交互

| 操作 | 效果 |
| :--- | :--- |
| **左键单击卡片** | 在默认浏览器中打开 Komari 面板 |
| **右键卡片 / 点击菜单栏图标** | 立即刷新、移到右上角、解锁/锁定拖动、**切换毛玻璃/不透明卡片**、**面板与密钥设置**、编辑或重载配置、退出 |
| **解锁后拖动卡片** | 自由摆放位置（靠边 `24pt` 内自动吸附），并按当前显示器组合独立记忆 |
| **悬停图标 / 延迟色块** | 查看节点完整操作系统名称、各采样轮次时间与分地区延迟明细 |

<details>
<summary><strong>📄 查看完整 <code>config.json</code> 配置示例</strong></summary>

```json
{
  "baseURL": "https://komari.example.com",
  "cardStyle": "solid",
  "columns": 4,
  "excludedNodeIDs": [],
  "historyMinutes": 10,
  "keychainAccount": "komari.example.com",
  "keychainService": "komari-widget",
  "latencyCarriers": ["电信", "联通", "移动"],
  "latencyRegions": ["浙江"],
  "offlineAfterSeconds": 30,
  "refreshSeconds": 10,
  "resetDays": {
    "00000000-0000-0000-0000-000000000001": 12,
    "Tokyo-01": 1
  },
  "showLatency": true,
  "showStatusBarCount": true
}
```

</details>

<details>
<summary><strong>📡 三网延迟探针命名规则与色阶</strong></summary>

- 默认在 `config.json` 中匹配 `latencyRegions × latencyCarriers` 组合（默认 `浙江电信`、`浙江联通`、`浙江移动`）；配置多个地区时自动按中位数着色，若节点未配置对应探针则自动隐藏延迟区。
- 延迟色阶阈值：`≤60 ms`（深绿）、`≤100 ms`（亮绿）、`≤160 ms`（黄绿）、`≤200 ms`（黄色）、`>200 ms` 或超时（红色）。

</details>

<details>
<summary><strong>🛠️ macOS 桌面层与调度中心实现细节</strong></summary>

- **窗口层级**：使用 `CGWindowLevelForKey(.desktopIconWindow) + 2` 配合 `.stationary`、`.canJoinAllSpaces`、`.ignoresCycle`，确保关闭「桌面显示图标」时依然常驻桌面，且「显示桌面」手势不会将小组件推离屏幕。
- **调度中心自动淡出**：监听 Dock 进程动态创建的 `layer 18` / `layer 20` 全屏覆盖窗口（启动时记录常驻的程序坞基线以排除误判），进入调度中心时淡出并穿透点击，退出后平滑恢复。

</details>

---

## 版权声明与致谢

> [!WARNING]
> 本项目仅供合法监控自有或已获明确授权的服务器使用。请勿将其用于未经授权的访问、高频轮询或其他滥用行为；开发者不对任何未经授权或滥用行为及其产生的后果承担责任。

- 本项目是面向 [Komari](https://github.com/komari-monitor/komari) 监控面板的**非官方第三方 macOS 桌面客户端**，与 Komari 官方项目无从属或官方背书关系。`Komari` 名称及相关品牌权益归原项目作者所有（Komari 后端项目采用 MIT 协议开源）。
- 三网延迟色块的信号色分级参考了社区主题 [Komari Glassmorphism](https://github.com/sanrokamlan-prog/komari-theme-Glassmorphism) 的视觉风格；本项目未拷贝任何第三方源码或图片素材，全部界面与 16 种操作系统矢量图标均由 SwiftUI 原生实现。

## 许可证

本项目基于 [GNU General Public License v3.0 (GPL-3.0)](LICENSE) 开源。
