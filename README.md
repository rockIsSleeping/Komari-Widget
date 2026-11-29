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

<sub>自动随 GitHub 深浅色主题切换预览（图中节点名称与数据均为脱敏演示数据）</sub>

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
      常驻 <code>desktopIconWindow + 2</code> 系统桌面小组件层，采用系统毛玻璃材质；「显示桌面」时稳固留驻，进入调度中心自动淡出不遮挡。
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
      <strong>📊 负载、月流量与三网延迟</strong><br>
      一屏展示 CPU / 内存占用、当月上下行流量与重置日倒计时，以及 20 格三网延迟历史色块（悬停查看各地区采样明细）。
    </td>
    <td width="50%">
      <strong>🔐 钥匙串凭据与多屏位置记忆</strong><br>
      API Key 保存在 macOS 钥匙串中绝不落盘；按外接显示器组合独立记录窗口比例位置，合盖、插拔外接屏自动归位。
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

### 1. 将 API Key 写入 macOS 钥匙串

```bash
security add-generic-password -U \
  -s komari-widget \
  -a komari.example.com \
  -w "YOUR_KOMARI_API_KEY"
```

> [!NOTE]
> 参数 `-s` 和 `-a` 需分别与配置文件中的 `keychainService`（默认 `komari-widget`）和 `keychainAccount` 保持一致。

### 2. 编译、安装并注册开机自启

```bash
git clone https://github.com/rockIsSleeping/Komari-Widget.git
cd Komari-Widget
./install.sh
```

脚本会自动编译 `KomariWidget.app`、安装至 `~/Applications/KomariWidget.app`，并注册 `LaunchAgent` 实现登录自启与异常自动拉起。

### 3. 修改面板地址并重载配置

首次启动会在 `~/Library/Application Support/KomariWidget/config.json` 生成默认配置。右键点击桌面卡片（或点击顶部菜单栏的服务器图标）选择 **编辑配置…**，修改 `baseURL` 与 `keychainAccount` 后，再点击 **重新载入配置** 即可生效。

> [!TIP]
> 仅需编译不安装时，可直接运行 `./build.sh`（产物位于 `build/KomariWidget.app`）。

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
| `excludedNodeIDs` | `[String]` | `[]` | 需要隐藏的节点 UUID 列表 |
| `resetDays` | `[String: Int]` | `{}` | 每月流量重置日，键支持节点 UUID 或节点名 |

### 常用交互

| 操作 | 效果 |
| :--- | :--- |
| **左键单击卡片** | 在默认浏览器中打开 Komari 面板 |
| **右键卡片 / 点击菜单栏图标** | 打开菜单：立即刷新、移到当前屏幕右上角、解锁/锁定拖动、编辑或重载配置、退出 |
| **解锁后拖动卡片** | 自由摆放位置（靠边 `24pt` 内自动吸附），并按当前显示器组合独立记忆 |
| **悬停图标 / 延迟色块** | 查看节点完整操作系统名称、各采样轮次时间与分地区延迟明细 |

<details>
<summary><strong>📄 查看完整 <code>config.json</code> 配置示例</strong></summary>

```json
{
  "baseURL": "https://komari.example.com",
  "excludedNodeIDs": [],
  "historyMinutes": 10,
  "keychainAccount": "komari.example.com",
  "keychainService": "komari-widget",
  "offlineAfterSeconds": 30,
  "refreshSeconds": 10,
  "resetDays": {
    "00000000-0000-0000-0000-000000000001": 12,
    "Tokyo-01": 1
  }
}
```

</details>

<details>
<summary><strong>📡 三网延迟探针命名规则与色阶</strong></summary>

- 默认匹配 Komari Ping 任务名：`北京电信`、`浙江电信`、`福建电信`、`北京联通`、`浙江联通`、`福建联通`、`北京移动`、`浙江移动`、`福建移动`，每个运营商按三个地区的中位数着色（可在 `KomariWidget.swift` 的 `LatencyCarrier.regions` 中自定义地区列表）。
- 延迟色阶阈值：`≤60 ms`（深绿）、`≤100 ms`（亮绿）、`≤160 ms`（黄绿）、`≤200 ms`（黄色）、`>200 ms` 或超时（红色）。

</details>

<details>
<summary><strong>🛠️ macOS 桌面层与调度中心实现细节</strong></summary>

- **窗口层级**：使用 `CGWindowLevelForKey(.desktopIconWindow) + 2` 配合 `.stationary`、`.canJoinAllSpaces`、`.ignoresCycle`，确保关闭「桌面显示图标」时依然常驻桌面，且「显示桌面」手势不会将小组件推离屏幕。
- **调度中心自动淡出**：监听 Dock 进程动态创建的 `layer 18` / `layer 20` 全屏覆盖窗口（启动时记录常驻的程序坞基线以排除误判），进入调度中心时淡出并穿透点击，退出后平滑恢复。

</details>

---

## 版权声明与致谢

- 本项目是面向 [Komari](https://github.com/komari-monitor/komari) 监控面板的**非官方第三方 macOS 桌面客户端**，与 Komari 官方项目无从属或官方背书关系。`Komari` 名称及相关品牌权益归原项目作者所有（Komari 后端项目采用 MIT 协议开源）。
- 三网延迟色块的信号色分级参考了社区主题 [Komari Glassmorphism](https://github.com/sanrokamlan-prog/komari-theme-Glassmorphism) 的视觉风格；本项目未拷贝任何第三方源码或图片素材，全部界面与 16 种操作系统矢量图标均由 SwiftUI 原生实现。

## 许可证

本项目基于 [GNU General Public License v3.0 (GPL-3.0)](LICENSE) 开源。
