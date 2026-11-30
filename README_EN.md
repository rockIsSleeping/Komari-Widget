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

<sub>Automatically adapts to GitHub's light and dark themes</sub>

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
      Renders on <code>desktopIconWindow + 2</code> with one-click switching between <strong>frosted glass</strong> and <strong>opaque native card</strong> styles (matching Apple Calendar/Notes widgets); fades out automatically in Mission Control.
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
      <strong>📊 Metrics, Traffic Quotas & Configurable Latency</strong><br>
      CPU/RAM bars, monthly traffic with quota alerts and reset countdowns, plus configurable 20-slot latency bars that auto-hide when no probes match.
    </td>
    <td width="50%">
      <strong>🔐 Keychain & Public Mode, Grid Layout & Sleep Pause</strong><br>
      Works out of the box with public panels or Keychain-backed API keys via a native setup dialog; multi-row grid layout, menu bar online summary, and auto-pause on screen sleep.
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

### 1. Build, install & enable launch at login

```bash
git clone https://github.com/rockIsSleeping/Komari-Widget.git
cd Komari-Widget
./install.sh
```

This builds `KomariWidget.app`, installs it to `~/Applications/KomariWidget.app`, and registers a `LaunchAgent` for automatic startup.

### 2. Configure your Komari URL (and optional API key)

Right-click any card (or click the menu bar server icon) → **面板与密钥设置… (Quick Setup)**:

- **Public Komari dashboards**: leave the API key blank and save.
- **Private dashboards**: enter your API key in the dialog (saved securely in macOS Keychain), or add it via CLI:

```bash
security add-generic-password -U \
  -s komari-widget \
  -a komari.example.com \
  -w "YOUR_KOMARI_API_KEY"
```

> [!NOTE]
> For advanced options, click **编辑配置… (Edit Config)** to open `~/Library/Application Support/KomariWidget/config.json`, then click **重新载入配置 (Reload Config)**.

> [!TIP]
> To compile locally without installing, run `./build.sh` (output: `build/KomariWidget.app`). Pushing a `v*` tag automatically triggers GitHub Actions (`release.yml`) to build a Universal (`arm64` + `x86_64`) Release archive.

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
| `columns` | `Int` | `4` | Max cards per row before wrapping (`1` for vertical sidebar) |
| `showLatency` | `Bool` | `true` | Show latency history bars (auto-hidden when no probes match) |
| `latencyRegions` | `[String]` | `["浙江"]` | Ping task region prefixes (median across multiple; `[]` matches carriers directly) |
| `latencyCarriers` | `[String]` | `["电信", "联通", "移动"]` | Ping task carrier/route suffixes |
| `showStatusBarCount` | `Bool` | `true` | Show online node ratio (e.g. `3/3`) next to the menu bar icon |
| `cardStyle` | `String` | `"glass"` | Card surface style: `"glass"` (frosted) or `"solid"` (opaque native widget card, toggleable from menu) |
| `excludedNodeIDs` | `[String]` | `[]` | Node UUIDs to hide from the widget |
| `resetDays` | `[String: Int]` | `{}` | Monthly traffic reset day (keyed by node UUID or name) |

### Controls

| Action | Behavior |
| :--- | :--- |
| **Left-click card** | Opens your Komari dashboard in the default browser |
| **Right-click / Menu bar icon** | Refresh now, snap to top-right, lock/unlock dragging, **toggle glass/solid card**, **quick setup**, edit/reload config, quit |
| **Drag when unlocked** | Freely reposition (snaps within `24pt` of edges); saved per connected display combo |
| **Hover OS icon / latency bars** | Shows full OS string or per-round regional latency breakdown |

<details>
<summary><strong>📄 Sample <code>config.json</code></strong></summary>

```json
{
  "baseURL": "https://komari.example.com",
  "cardStyle": "glass",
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
<summary><strong>📡 Latency Probe Matching & Color Thresholds</strong></summary>

- Matches Komari ping task names by `latencyRegions × latencyCarriers` from `config.json` (default: `浙江电信`, `浙江联通`, `浙江移动`). Multiple regions are aggregated by median; if a node has no matching probes, the latency section automatically collapses.
- Signal color thresholds: `≤60 ms` (emerald), `≤100 ms` (green), `≤160 ms` (lime), `≤200 ms` (yellow), `>200 ms` or timeout (rose).

</details>

<details>
<summary><strong>🛠️ Desktop Layer & Mission Control Notes</strong></summary>

- **Desktop placement**: Uses `CGWindowLevelForKey(.desktopIconWindow) + 2` with `.stationary`, `.canJoinAllSpaces`, and `.ignoresCycle` so the widget stays visible even when desktop icons are hidden and isn't pushed aside by "Show Desktop".
- **Mission Control fade-out**: Watches Dock overlay windows (`layer 18` / `layer 20`, baselining persistent Dock layers) to fade out and ignore mouse events while Mission Control is active.

</details>

---

## Attribution & Disclaimer

> [!WARNING]
> This project is intended solely for monitoring servers that you own or have explicit authorization to access. The author assumes no responsibility or liability for any unauthorized use, misuse, or resulting consequences.

- This is an **unofficial third-party macOS desktop widget** built for [Komari](https://github.com/komari-monitor/komari) (MIT License) and is not affiliated with or endorsed by the Komari project. The `Komari` name and trademarks belong to their respective owners.
- The 5-tier latency signal palette draws visual inspiration from the community theme [Komari Glassmorphism](https://github.com/sanrokamlan-prog/komari-theme-Glassmorphism). No third-party source code or image assets are bundled; all UI components and 16 OS vector icons are drawn natively in SwiftUI.

## License

Licensed under the [GNU General Public License v3.0 (GPL-3.0)](LICENSE).
