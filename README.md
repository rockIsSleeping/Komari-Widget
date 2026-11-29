# Komari-Widget

基于 SwiftUI + AppKit 单文件实现的 macOS 原生桌面监控小组件，对接 Komari 面板 API，直接常驻于桌面层显示各服务器节点的实时状态。

![Komari-Widget 预览](assets/preview.png)

## 功能特点

- **原生单文件构建**：仅依赖系统框架（`AppKit`、`SwiftUI`、`Charts`），通过 `swiftc` 直接编译为 `.app`，无需 Xcode 工程。
- **实时监控卡片**：展示节点在线脉冲状态、系统图标与地区国旗、实时上下行速率曲线（图内浮动刻度）、CPU / 内存占用、当月流量与重置倒计时，以及三网延迟历史色块。
- **桌面层原生体验**：系统毛玻璃材质、与桌面小组件同层展示、支持锁定/解锁拖动、按多显示器组合自动记忆位置、进入调度中心时自动淡出。
- **凭证安全存储**：API Key 存储在 macOS 钥匙串中，不写入配置文件。

## 快速开始

### 环境要求
- macOS 14.0+
- Xcode Command Line Tools（提供 `swiftc`）

### 1. 将 API Key 存入钥匙串

```bash
security add-generic-password -U \
  -s komari-widget \
  -a komari.example.com \
  -w "YOUR_KOMARI_API_KEY"
```

### 2. 编译并安装（含开机自启）

```bash
./install.sh
```

安装完成后会在 `~/Library/Application Support/KomariWidget/config.json` 生成配置文件，可将 `baseURL`、`keychainAccount`（与上面 `-a` 一致）以及各节点的 `resetDays` 修改为你自己的值，然后在菜单栏图标或卡片右键菜单点击「重新载入配置」即可。

### 卸载

```bash
./uninstall.sh
```
