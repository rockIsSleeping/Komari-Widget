<div align="center">

# Komari-Widget

**A native macOS desktop-layer server monitor widget for Komari — single-file SwiftUI, zero dependencies.**

[简体中文](README.md) · English

[![macOS](https://img.shields.io/badge/macOS-14.0%2B-000000?style=flat-square&logo=apple&logoColor=white)](https://www.apple.com/macos/)
[![Swift](https://img.shields.io/badge/Swift-5-F05138?style=flat-square&logo=swift&logoColor=white)](https://swift.org/)
[![Framework](https://img.shields.io/badge/SwiftUI-Charts%20%2B%20AppKit-0A84FF?style=flat-square)](#)
[![Dependencies](https://img.shields.io/badge/Dependencies-Zero-2EA043?style=flat-square)](#)
[![License](https://img.shields.io/badge/License-GPL--3.0-blue?style=flat-square)](LICENSE)

<br>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="assets/preview-dark.png">
  <source media="(prefers-color-scheme: light)" srcset="assets/preview.png">
  <img alt="Komari-Widget Desktop Preview" src="assets/preview-dark.png" width="760">
</picture>

<sub>Automatically adapts to GitHub's light/dark theme (all node names & metrics shown above are synthetic demo data)</sub>

</div>

---

## Highlights

<table>
  <tr>
    <td width="50%">
      <strong>⚡ Single-File & Zero Dependencies</strong><br>
      Everything lives in one <code>KomariWidget.swift</code> file using only Apple's system frameworks (<code>AppKit</code>, <code>SwiftUI</code>, <code>Charts</code>). Compiles directly via <code>swiftc</code> — no Xcode project needed.
    </td>
    <td width="50%">
      <strong>🪟 Native macOS Desktop Layer</strong><br>
      Renders on <code>desktopIconWindow + 2</code> with frosted glass vibrancy. Stays pinned during "Show Desktop" and fades out smoothly when entering Mission Control.
    </td>
  </tr>
  <tr>
    <td width="50%">
      <strong>📈 Full-Width Sparkline & Inline Scale</strong><br>
      Edge-to-edge 10-minute upload/download chart with auto-scaled inline labels tucked inside gridlines and smooth left-boundary interpolation.
    </td>
    <td width="50%">
      <strong>🟢 Pulsing Dot & Vector OS Badges</strong><br>
      GPU-driven Core Animation radar ping dot on the top-left; 16 crisp pure-SwiftUI vector OS icons + region flags on the top-right (hover for full OS details).
    </td>
  </tr>
  <tr>
    <td width="50%">
      <strong>📊 Metrics, Traffic & Latency Bars</strong><br>
      At-a-glance CPU/RAM bars, monthly traffic with reset countdown, and 20-slot multi-carrier latency history bars with hover tooltips.
    </td>
    <td width="50%">
      <strong>🔐 Keychain Security & Multi-Display Memory</strong><br>
      Stores your API key strictly in macOS Keychain (never written to disk) and remembers proportional positions per display arrangement.
    </td>
  </tr>
</table>

---

## Appearance & Live Animation

| Light Mode | Dark Mode & Pulsing Dot |
| :---: | :---: |
| <img src="assets/preview.png" alt="Light Mode Preview" width="380"> | <img src="assets/preview-pulse.gif" alt="Dark Mode Pulse Animation" width="380"> |

---

## Quick Start

### Requirements

- **macOS 14.0 (Sonoma)** or later
- **Xcode Command Line Tools** (`xcode-select --install` for `swiftc`)
- A running [Komari](https://github.com/komari-monitor/komari) monitoring server and API key

### 1. Save your API key to macOS Keychain

```bash
security add-generic-password -U \
  -s komari-widget \
  -a komari.example.com \
  -w "YOUR_KOMARI_API_KEY"
```

> [!NOTE]
> Make sure `-s` and `-a` match `keychainService` (default: `komari-widget`) and `keychainAccount` in your `config.json`.

### 2. Build, install & enable launch at login

```bash
git clone https://github.com/rockIsSleeping/Komari-Widget.git
cd Komari-Widget
./install.sh
```

This builds `KomariWidget.app`, installs it to `~/Applications/KomariWidget.app`, and registers a `LaunchAgent` for automatic startup.

### 3. Configure your Komari URL

On first launch, a default config file is created at `~/Library/Application Support/KomariWidget/config.json`. Right-click any card (or click the menu bar server icon) → **编辑配置… (Edit Config)** to set your `baseURL` and `keychainAccount`, then click **重新载入配置 (Reload Config)**.

> [!TIP]
> To compile locally without installing, run `./build.sh` (output: `build/KomariWidget.app`).

### Uninstall

```bash
./uninstall.sh
```

> Removes the app bundle and `LaunchAgent` while preserving your `config.json` and Keychain entry.

---

## Configuration & Controls

### `config.json` Reference

| Key | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `baseURL` | `String` | `https://komari.example.com` | Komari dashboard base URL |
| `keychainService` | `String` | `komari-widget` | Keychain service name (`-s`) |
| `keychainAccount` | `String` | `komari.example.com` | Keychain account name (`-a`) |
| `refreshSeconds` | `Double` | `10` | Polling interval in seconds (min `3`) |
| `historyMinutes` | `Double` | `10` | Time window for speed sparkline (minutes) |
| `offlineAfterSeconds` | `Double` | `30` | Threshold in seconds before marking a node offline |
| `excludedNodeIDs` | `[String]` | `[]` | Node UUIDs to hide from the widget |
| `resetDays` | `[String: Int]` | `{}` | Monthly traffic reset day (keyed by node UUID or name) |

### Controls

| Action | Behavior |
| :--- | :--- |
| **Left-click card** | Opens your Komari dashboard in the default browser |
| **Right-click / Menu bar icon** | Refresh now, snap to top-right, lock/unlock dragging, edit or reload config, quit |
| **Drag when unlocked** | Freely reposition (snaps within `24pt` of edges); saved per connected display combo |
| **Hover OS icon / latency bars** | Shows full OS string or per-round regional latency breakdown |

<details>
<summary><strong>📄 Sample <code>config.json</code></strong></summary>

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
<summary><strong>📡 Latency Probe Matching & Color Thresholds</strong></summary>

- Matches Komari ping task names by `<region><carrier>` (default regions: `北京`, `浙江`, `福建`; carriers: `电信`, `联通`, `移动` — customizable via `LatencyCarrier.regions` in `KomariWidget.swift`) and plots the median per round.
- Signal color thresholds: `≤60 ms` (emerald), `≤100 ms` (green), `≤160 ms` (lime), `≤200 ms` (yellow), `>200 ms` or timeout (rose).

</details>

<details>
<summary><strong>🛠️ Desktop Layer & Mission Control Notes</strong></summary>

- **Desktop placement**: Uses `CGWindowLevelForKey(.desktopIconWindow) + 2` with `.stationary`, `.canJoinAllSpaces`, and `.ignoresCycle` so the widget stays visible even when desktop icons are hidden and isn't pushed aside by "Show Desktop".
- **Mission Control fade-out**: Watches Dock overlay windows (`layer 18` / `layer 20`, baselining persistent Dock layers) to fade out and ignore mouse events while Mission Control is active.

</details>

---

## Attribution & Disclaimer

- This is an **unofficial third-party macOS desktop widget** built for [Komari](https://github.com/komari-monitor/komari) (MIT License) and is not affiliated with or endorsed by the Komari project. The `Komari` name and trademarks belong to their respective owners.
- The 5-tier latency signal palette draws visual inspiration from the community theme [Komari Glassmorphism](https://github.com/sanrokamlan-prog/komari-theme-Glassmorphism). No third-party source code or image assets are bundled; all UI components and 16 OS vector icons are drawn natively in SwiftUI.

## License

Licensed under the [GNU General Public License v3.0 (GPL-3.0)](LICENSE).
