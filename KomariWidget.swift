// KomariWidget — 桌面层 Komari 监控小窗（SwiftUI，单文件，swiftc 编译）
// Copyright (C) 2026 Rockissleeping
// SPDX-License-Identifier: GPL-3.0-or-later
// API Key 存在钥匙串（service=komari-widget），通过 /usr/bin/security 读取，不落盘。

import AppKit
import Charts
import SwiftUI

// MARK: - 配置

struct WidgetConfig: Codable {
    var baseURL = "https://komari.example.com"
    var keychainService = "komari-widget"
    var keychainAccount = "komari.example.com"
    var refreshSeconds = 10.0
    var historyMinutes = 10.0
    var offlineAfterSeconds = 30.0
    var columns = 4
    var showLatency = true
    var latencyRegions: [String] = ["浙江"]
    var latencyCarriers: [String] = ["电信", "联通", "移动"]
    var showStatusBarCount = true
    var cardStyle = "glass"
    var excludedNodeIDs: Set<String> = []
    /// 每月流量重置日，键为节点 UUID（也兼容节点名），例如：["node-uuid": 1]
    var resetDays: [String: Int] = [:]

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = WidgetConfig()
        baseURL = try c.decodeIfPresent(String.self, forKey: .baseURL) ?? d.baseURL
        keychainService = try c.decodeIfPresent(String.self, forKey: .keychainService) ?? d.keychainService
        keychainAccount = try c.decodeIfPresent(String.self, forKey: .keychainAccount) ?? d.keychainAccount
        refreshSeconds = max(3, try c.decodeIfPresent(Double.self, forKey: .refreshSeconds) ?? d.refreshSeconds)
        historyMinutes = try c.decodeIfPresent(Double.self, forKey: .historyMinutes) ?? d.historyMinutes
        offlineAfterSeconds = try c.decodeIfPresent(Double.self, forKey: .offlineAfterSeconds) ?? d.offlineAfterSeconds
        columns = max(1, try c.decodeIfPresent(Int.self, forKey: .columns) ?? d.columns)
        showLatency = try c.decodeIfPresent(Bool.self, forKey: .showLatency) ?? d.showLatency
        latencyRegions = try c.decodeIfPresent([String].self, forKey: .latencyRegions) ?? d.latencyRegions
        latencyCarriers = try c.decodeIfPresent([String].self, forKey: .latencyCarriers) ?? d.latencyCarriers
        showStatusBarCount = try c.decodeIfPresent(Bool.self, forKey: .showStatusBarCount) ?? d.showStatusBarCount
        cardStyle = try c.decodeIfPresent(String.self, forKey: .cardStyle) ?? d.cardStyle
        excludedNodeIDs = try c.decodeIfPresent(Set<String>.self, forKey: .excludedNodeIDs) ?? d.excludedNodeIDs
        resetDays = try c.decodeIfPresent([String: Int].self, forKey: .resetDays) ?? d.resetDays
    }

    static let dir = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/KomariWidget")
    static let url = dir.appendingPathComponent("config.json")

    func save() {
        try? FileManager.default.createDirectory(at: Self.dir, withIntermediateDirectories: true)
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        try? enc.encode(self).write(to: Self.url)
    }

    static func load() -> WidgetConfig {
        if let data = try? Data(contentsOf: url),
           let cfg = try? JSONDecoder().decode(WidgetConfig.self, from: data) {
            return cfg
        }
        let cfg = WidgetConfig()
        cfg.save()
        return cfg
    }
}

func readAPIKey(service: String, account: String) -> String? {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/usr/bin/security")
    p.arguments = ["find-generic-password", "-s", service, "-a", account, "-w"]
    let out = Pipe()
    p.standardOutput = out
    p.standardError = FileHandle.nullDevice
    do { try p.run() } catch { return nil }
    let data = out.fileHandleForReading.readDataToEndOfFile()
    p.waitUntilExit()
    guard p.terminationStatus == 0,
          let s = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
          !s.isEmpty else { return nil }
    return s
}

@discardableResult
func saveAPIKey(_ key: String, service: String, account: String) -> Bool {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/usr/bin/security")
    p.arguments = ["add-generic-password", "-U", "-s", service, "-a", account, "-w", key]
    p.standardOutput = FileHandle.nullDevice
    p.standardError = FileHandle.nullDevice
    do { try p.run() } catch { return false }
    p.waitUntilExit()
    return p.terminationStatus == 0
}

// MARK: - API 模型

struct APIResponse<T: Decodable>: Decodable {
    let status: String
    let message: String?
    let data: T?
}

struct NodeInfo: Decodable {
    let uuid: String
    let name: String
    let weight: Int?
    let hidden: Bool?
    let os: String?
    let region: String?
    let traffic_limit: Double?
    let traffic_limit_type: String?
}

struct RecentRecord: Decodable {
    struct CPU: Decodable { let usage: Double }
    struct RAM: Decodable { let total: Double; let used: Double }
    struct Net: Decodable { let up: Double; let down: Double; let totalUp: Double; let totalDown: Double }
    let cpu: CPU
    let ram: RAM
    let network: Net
    let updated_at: String
}

struct LoadRecords: Decodable {
    struct Record: Decodable {
        let time: String
        let net_in: Double?
        let net_out: Double?
    }
    let records: [Record]?
}

struct LatencySample {
    let time: Date
    let milliseconds: Double

    var label: String {
        milliseconds < 0 ? "超时" : String(format: "%.0f ms", milliseconds)
    }
}

struct LatencyRound: Identifiable {
    let id: Int
    let time: Date?
    let regions: [String]
    let readings: [String: LatencySample]

    var median: Double? {
        let values = readings.values.map(\.milliseconds).filter { $0 >= 0 }.sorted()
        guard !values.isEmpty else { return nil }
        return (values[(values.count - 1) / 2] + values[values.count / 2]) / 2
    }

    var label: String {
        if let median { return String(format: "%.0f ms", median) }
        return readings.isEmpty ? "—" : "超时"
    }

    var detail: String {
        let timestamp = time.map { $0.formatted(date: .omitted, time: .shortened) + " · " } ?? ""
        guard !readings.isEmpty else { return timestamp + "无采样" }
        let keys = regions.isEmpty ? [""] : regions
        let regional = keys.map { region -> String in
            let prefix = region.isEmpty ? "" : "\(region) "
            return "\(prefix)\(readings[region]?.label ?? "—")"
        }
        return timestamp + label + "\n" + regional.joined(separator: " · ")
    }
}

struct LatencyHistory {
    static let segmentCount = 20
    var latestTime: Date?
    var interval: TimeInterval = 180
    var regions: [String] = []
    var carriers: [String] = []
    var samplesBySlot: [Int: [String: LatencySample]] = [:]

    var hasAnyData: Bool { !samplesBySlot.isEmpty && !carriers.isEmpty }

    func rounds(for carrier: String, now: Date) -> [LatencyRound] {
        // 容许接口将采样时间按分钟归整，给新一轮探测留出上报时间。
        let missingAfterLatest = latestTime.map {
            Int(max(0, now.timeIntervalSince($0) - 60) / interval)
        } ?? 0
        let regionKeys = regions.isEmpty ? [""] : regions
        return (1 - Self.segmentCount...0).map { offset in
            let slot = offset + missingAfterLatest
            let samples = samplesBySlot[slot] ?? [:]
            var readings: [String: LatencySample] = [:]
            for region in regionKeys {
                readings[region] = samples[region + carrier]
            }
            let time = readings.values.map(\.time).max() ?? latestTime?.addingTimeInterval(Double(slot) * interval)
            return LatencyRound(id: slot, time: time, regions: regionKeys, readings: readings)
        }
    }
}

struct PingRecords: Decodable {
    struct Probe: Decodable {
        let id: Int
        let name: String
        let interval: TimeInterval
    }

    struct Record: Decodable {
        let task_id: Int
        let time: String
        let value: Double
    }

    let tasks: [Probe]?
    let records: [Record]?

    func history(regions: [String], carriers: [String]) -> LatencyHistory {
        let regionKeys = regions.isEmpty ? [""] : regions
        let wanted = Set(carriers.flatMap { carrier in
            regionKeys.map { $0 + carrier }
        })
        let probes = Dictionary(uniqueKeysWithValues: (tasks ?? [])
            .filter { wanted.contains($0.name) }.map { ($0.id, $0) })
        let samples = (records ?? []).compactMap { record -> (String, LatencySample)? in
            guard let probe = probes[record.task_id], let time = parseDate(record.time) else { return nil }
            return (probe.name, LatencySample(time: time, milliseconds: record.value))
        }
        guard let latest = samples.map({ $0.1.time }).max() else {
            return LatencyHistory(regions: regions, carriers: carriers)
        }
        let interval = max(60, probes.values.map(\.interval).filter { $0 > 0 }.min() ?? 180)
        var history = LatencyHistory(latestTime: latest, interval: interval, regions: regions, carriers: carriers)
        for (name, sample) in samples {
            let slot = Int((sample.time.timeIntervalSince(latest) / interval).rounded())
            guard slot > -LatencyHistory.segmentCount,
                  history.samplesBySlot[slot]?[name].map({ sample.time > $0.time }) ?? true else { continue }
            history.samplesBySlot[slot, default: [:]][name] = sample
        }
        return history
    }
}

enum APIError: Error {
    case invalidURL
    case unauthorized
    case http(Int)
    case server(String)
}

func parseDate(_ s: String) -> Date? {
    // Komari 返回纳秒精度，ISO8601DateFormatter 不认，去掉小数部分
    let trimmed = s.replacingOccurrences(of: #"\.\d+"#, with: "", options: .regularExpression)
    return ISO8601DateFormatter().date(from: trimmed)
}

final class KomariAPI {
    let base: String
    let key: String?
    private let session: URLSession

    init(base: String, key: String?) {
        self.base = base.hasSuffix("/") ? String(base.dropLast()) : base
        self.key = key
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 8
        cfg.requestCachePolicy = .reloadIgnoringLocalCacheData
        session = URLSession(configuration: cfg)
    }

    func get<T: Decodable>(_ path: String, as _: T.Type) async throws -> T? {
        guard let url = URL(string: base + path) else { throw APIError.invalidURL }
        var req = URLRequest(url: url)
        if let key, !key.isEmpty {
            req.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        }
        let (data, resp) = try await session.data(for: req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        if code == 401 || code == 403 { throw APIError.unauthorized }
        guard code == 200 else { throw APIError.http(code) }
        let r = try JSONDecoder().decode(APIResponse<T>.self, from: data)
        guard r.status == "success" else { throw APIError.server(r.message ?? "") }
        return r.data
    }
}

// MARK: - 状态

struct Sample: Identifiable {
    let id = UUID()
    let t: Date
    let up: Double
    let down: Double
}

struct NodeState: Identifiable {
    let id: String
    var name: String
    var weight: Int
    var os = ""
    var region = ""
    var trafficLimit = 0.0
    var trafficLimitType = ""
    var online = false
    var lastSeen: Date?
    var hasData = false
    var cpu = 0.0
    var ramUsed = 0.0
    var ramTotal = 0.0
    var up = 0.0
    var down = 0.0
    var monthUp = 0.0
    var monthDown = 0.0
    var history: [Sample] = []
    var prefilled = false
    var latencyHistory = LatencyHistory()

    var trafficUsedForLimit: Double {
        switch trafficLimitType.lowercased() {
        case "up": return monthUp
        case "down": return monthDown
        case "max": return max(monthUp, monthDown)
        case "min": return min(monthUp, monthDown)
        default: return monthUp + monthDown
        }
    }

    var trafficUsageRatio: Double? {
        guard trafficLimit > 0 else { return nil }
        return max(0, trafficUsedForLimit / trafficLimit)
    }
}

struct NodeUpdate {
    let uuid: String
    let latest: RecentRecord?
    let prefill: [Sample]?
}

@MainActor
final class Store: ObservableObject {
    @Published var nodes: [NodeState] = []
    @Published var lastSuccess: Date?
    @Published var errorText: String?
    @Published var isStale = false
    @Published var now = Date()

    var config: WidgetConfig
    var onLayoutChange: (() -> Void)?
    var onStateChange: (() -> Void)?
    private var api: KomariAPI?
    private var lastNodeList = Date.distantPast
    private var refreshing = false
    private var nextLatencyRefresh = Date.distantPast
    private var refreshingLatency = false
    private var consecutiveFailures = 0
    private var timer: Timer?

    init(config: WidgetConfig) { self.config = config }

    func start() {
        timer?.invalidate()
        Task { await refresh() }
        timer = Timer.scheduledTimer(withTimeInterval: config.refreshSeconds, repeats: true) { [weak self] _ in
            Task { @MainActor in await self?.refresh() }
        }
    }

    func pause() {
        timer?.invalidate()
        timer = nil
    }

    func resume() {
        start()
    }

    func reloadConfig() {
        config = WidgetConfig.load()
        api = nil
        lastNodeList = .distantPast
        nextLatencyRefresh = .distantPast
        consecutiveFailures = 0
        isStale = false
        nodes = nodes.map { node in
            var node = node
            node.latencyHistory = LatencyHistory()
            return node
        }
        onLayoutChange?()
        onStateChange?()
        start()
    }

    func resetDay(for node: NodeState) -> Int? {
        config.resetDays[node.id] ?? config.resetDays[node.name]
    }

    func refresh(forceLatency: Bool = false) async {
        guard !refreshing else { return }
        refreshing = true
        defer { refreshing = false; now = Date(); onStateChange?() }

        if api == nil {
            let key = readAPIKey(service: config.keychainService, account: config.keychainAccount)
            api = KomariAPI(base: config.baseURL, key: key)
        }
        guard let api else { return }

        do {
            let countBefore = nodes.count
            if nodes.isEmpty || Date().timeIntervalSince(lastNodeList) > 300 {
                let list = try await api.get("/api/nodes", as: [NodeInfo].self) ?? []
                mergeNodeList(list.filter { $0.hidden != true && !config.excludedNodeIDs.contains($0.uuid) })
                if nodes.count != countBefore { nextLatencyRefresh = .distantPast }
                lastNodeList = Date()
            }
            refreshLatency(using: api, force: forceLatency)

            let historyStart = Date().addingTimeInterval(-(config.historyMinutes + 2) * 60)
            let targets = nodes.map { ($0.id, $0.prefilled) }
            let updates = try await withThrowingTaskGroup(of: NodeUpdate.self) { group -> [NodeUpdate] in
                for (uuid, prefilled) in targets {
                    group.addTask {
                        let recent = try await api.get("/api/recent/\(uuid)", as: [RecentRecord].self) ?? []
                        var prefill: [Sample]?
                        if !prefilled {
                            let load = try? await api.get("/api/records/load?uuid=\(uuid)&hours=1", as: LoadRecords.self)
                            prefill = (load?.records ?? []).compactMap { r in
                                guard let t = parseDate(r.time), t >= historyStart else { return nil }
                                return Sample(t: t, up: r.net_out ?? 0, down: r.net_in ?? 0)
                            }
                        }
                        return NodeUpdate(uuid: uuid, latest: recent.last, prefill: prefill)
                    }
                }
                var all: [NodeUpdate] = []
                for try await u in group { all.append(u) }
                return all
            }
            for u in updates { apply(u) }
            consecutiveFailures = 0
            isStale = false
            lastSuccess = Date()
            errorText = nil
            if nodes.count != countBefore { onLayoutChange?() }
        } catch APIError.invalidURL {
            self.api = nil
            consecutiveFailures += 1
            isStale = !nodes.isEmpty && consecutiveFailures >= 3
            errorText = "面板地址无效"
        } catch APIError.unauthorized {
            let hadKey = api.key != nil
            self.api = nil
            consecutiveFailures += 1
            isStale = !nodes.isEmpty && consecutiveFailures >= 3
            errorText = hadKey ? "API Key 无效" : "需要 API Key"
        } catch {
            consecutiveFailures += 1
            isStale = !nodes.isEmpty && consecutiveFailures >= 3
            errorText = "连接失败"
        }
    }

    private func refreshLatency(using api: KomariAPI, force: Bool) {
        guard config.showLatency, !nodes.isEmpty, !refreshingLatency, force || Date() >= nextLatencyRefresh else { return }
        let ids = nodes.map(\.id)
        let regions = config.latencyRegions
        let carriers = config.latencyCarriers
        refreshingLatency = true
        nextLatencyRefresh = Date().addingTimeInterval(60)

        Task {
            defer { refreshingLatency = false }
            let histories = await withTaskGroup(of: (String, LatencyHistory?).self) { group in
                for id in ids {
                    group.addTask {
                        let ping = try? await api.get("/api/records/ping?uuid=\(id)&hours=1", as: PingRecords.self)
                        return (id, ping?.history(regions: regions, carriers: carriers))
                    }
                }
                var byNode: [String: LatencyHistory] = [:]
                for await (id, history) in group {
                    byNode[id] = history
                }
                return byNode
            }
            guard self.api === api, !histories.isEmpty else { return }
            var visibilityChanged = false
            nodes = nodes.map { node in
                guard let history = histories[node.id] else { return node }
                if node.latencyHistory.hasAnyData != history.hasAnyData { visibilityChanged = true }
                var node = node
                node.latencyHistory = history
                return node
            }
            if visibilityChanged { onLayoutChange?() }
        }
    }

    private func mergeNodeList(_ list: [NodeInfo]) {
        var result: [NodeState] = []
        for info in list {
            if var existing = nodes.first(where: { $0.id == info.uuid }) {
                existing.name = info.name
                existing.weight = info.weight ?? 0
                existing.os = info.os ?? ""
                existing.region = info.region ?? ""
                existing.trafficLimit = info.traffic_limit ?? 0
                existing.trafficLimitType = info.traffic_limit_type ?? ""
                result.append(existing)
            } else {
                result.append(NodeState(id: info.uuid, name: info.name, weight: info.weight ?? 0,
                                        os: info.os ?? "", region: info.region ?? "",
                                        trafficLimit: info.traffic_limit ?? 0,
                                        trafficLimitType: info.traffic_limit_type ?? ""))
            }
        }
        nodes = result.sorted {
            $0.weight != $1.weight ? $0.weight < $1.weight
                : $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
    }

    private func apply(_ u: NodeUpdate) {
        guard let i = nodes.firstIndex(where: { $0.id == u.uuid }) else { return }
        var n = nodes[i]
        if let pre = u.prefill {
            let existing = n.history
            n.history = (pre + existing).sorted { $0.t < $1.t }
            n.prefilled = true
        }
        if let r = u.latest, let t = parseDate(r.updated_at) {
            n.lastSeen = t
            n.online = Date().timeIntervalSince(t) < config.offlineAfterSeconds
            n.hasData = true
            n.cpu = r.cpu.usage
            n.ramUsed = r.ram.used
            n.ramTotal = r.ram.total
            n.up = r.network.up
            n.down = r.network.down
            n.monthUp = r.network.totalUp
            n.monthDown = r.network.totalDown
            if n.history.last.map({ t > $0.t }) ?? true {
                n.history.append(Sample(t: t, up: r.network.up, down: r.network.down))
            }
        } else {
            n.online = false
        }
        let cutoff = Date().addingTimeInterval(-(config.historyMinutes + 2) * 60)
        n.history.removeAll { $0.t < cutoff }
        nodes[i] = n
    }
}

// MARK: - 格式化

func formatBytes(_ value: Double, decimals: Int? = nil) -> String {
    let units = ["B", "KB", "MB", "GB", "TB"]
    var v = max(0, value)
    var i = 0
    while v >= 1024, i < units.count - 1 { v /= 1024; i += 1 }
    if i == 0 { return "\(Int(v)) B" }
    let d = decimals ?? (v < 10 ? 2 : v < 100 ? 1 : 0)
    return String(format: "%.\(d)f %@", v, units[i])
}

func resetText(day: Int, now: Date) -> String {
    let cal = Calendar.current
    let today = cal.startOfDay(for: now)
    func resetDate(_ monthStart: Date) -> Date {
        let days = cal.range(of: .day, in: .month, for: monthStart)?.count ?? 28
        var c = cal.dateComponents([.year, .month], from: monthStart)
        c.day = min(day, days)
        return cal.date(from: c)!
    }
    let thisMonth = cal.date(from: cal.dateComponents([.year, .month], from: today))!
    var r = resetDate(thisMonth)
    if r < today { r = resetDate(cal.date(byAdding: .month, value: 1, to: thisMonth)!) }
    let n = cal.dateComponents([.day], from: today, to: r).day ?? 0
    return n == 0 ? "今天重置 (\(day) 号)" : "\(n) 天后重置 (\(day) 号)"
}

func offlineText(_ lastSeen: Date?, now: Date) -> String {
    guard let lastSeen else { return "离线" }
    let m = Int(now.timeIntervalSince(lastSeen) / 60)
    if m < 1 { return "离线" }
    if m < 60 { return "离线 \(m) 分钟" }
    if m < 1440 { return "离线 \(m / 60) 小时" }
    return "离线 \(m / 1440) 天"
}

// MARK: - 视图

let upColor = Color.orange
let downColor = Color(red: 0.25, green: 0.55, blue: 1.0)

struct VisualEffect: NSViewRepresentable {
    var radius: CGFloat

    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = .popover
        v.blendingMode = .behindWindow
        v.state = .active
        v.maskImage = Self.mask(radius)
        return v
    }

    func updateNSView(_ v: NSVisualEffectView, context: Context) {}

    static func mask(_ r: CGFloat) -> NSImage {
        let size = NSSize(width: r * 2 + 1, height: r * 2 + 1)
        let img = NSImage(size: size, flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: r, yRadius: r).fill()
            return true
        }
        img.capInsets = NSEdgeInsets(top: r, left: r, bottom: r, right: r)
        img.resizingMode = .stretch
        return img
    }
}

private struct CardSolidKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var cardSolid: Bool {
        get { self[CardSolidKey.self] }
        set { self[CardSolidKey.self] = newValue }
    }
}

struct CardSurface: View {
    var radius: CGFloat
    @Environment(\.cardSolid) private var solid
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        if solid {
            let fill = colorScheme == .dark
                ? Color(.sRGB, red: 0.145, green: 0.145, blue: 0.157, opacity: 1)
                : Color(.sRGB, white: 0.99, opacity: 1)
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(fill)
        } else {
            VisualEffect(radius: radius)
        }
    }
}

struct Card<Content: View>: View {
    @ViewBuilder var content: Content
    @Environment(\.cardSolid) private var solid
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let radius: CGFloat = solid ? 20 : 16
        let borderOpacity: Double = solid ? (colorScheme == .dark ? 0.12 : 0.08) : 0.08
        let shadowOpacity: Double = solid ? (colorScheme == .dark ? 0.36 : 0.18) : 0.22
        let shadowRadius: CGFloat = solid ? 10 : 8
        content
            .padding(12)
            .frame(width: 220, alignment: .leading)
            .background(CardSurface(radius: radius))
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(Color.primary.opacity(borderOpacity), lineWidth: 0.5)
            )
            .shadow(color: .black.opacity(shadowOpacity), radius: shadowRadius, y: 3)
    }
}

private struct SpeedAxis {
    let step: Double
    let unit: String
    let unitSize: Double

    var top: Double { step * 2 }

    init(peak: Double) {
        let neededStep = max(50, peak * 0.55)
        let steps: [Double] = [0.5, 1, 2, 2.5, 5, 10, 20, 25, 50, 100, 200, 250]
        var size = 1.0
        for unit in ["B", "KB", "MB", "GB", "TB"] {
            if let tick = steps.first(where: { $0 * size >= neededStep }) {
                self.step = tick * size
                self.unit = unit
                self.unitSize = size
                return
            }
            size *= 1024
        }
        self.step = neededStep
        self.unit = "TB"
        self.unitSize = size / 1024
    }

    func label(for value: Double) -> String {
        let number = (value / unitSize).formatted(.number.precision(.fractionLength(0...2)))
        return value == top ? "\(number) \(unit)" : number
    }
}

struct Sparkline: View {
    let samples: [Sample]
    let minutes: Double
    let now: Date

    private func windowedSamples(in window: ClosedRange<Date>) -> [Sample] {
        var visible = samples.filter { window.contains($0.t) }
        if let first = visible.first, first.t > window.lowerBound,
           let prev = samples.filter({ $0.t < window.lowerBound }).max(by: { $0.t < $1.t }) {
            let span = first.t.timeIntervalSince(prev.t)
            if span > 0 {
                let ratio = window.lowerBound.timeIntervalSince(prev.t) / span
                let up = prev.up + (first.up - prev.up) * ratio
                let down = prev.down + (first.down - prev.down) * ratio
                visible.insert(Sample(t: window.lowerBound, up: up, down: down), at: 0)
            }
        }
        return visible
    }

    var body: some View {
        let window = now.addingTimeInterval(-max(1, minutes * 60))...now
        let visibleSamples = windowedSamples(in: window)
        let peak = visibleSamples.reduce(0.0) { max($0, $1.up, $1.down) }
        let axis = SpeedAxis(peak: peak)

        Chart {
            ForEach(visibleSamples) { s in
                AreaMark(x: .value("t", s.t), y: .value("down", s.down), stacking: .unstacked)
                    .foregroundStyle(LinearGradient(colors: [downColor.opacity(0.35), downColor.opacity(0.02)],
                                                    startPoint: .top, endPoint: .bottom))
                    .interpolationMethod(.monotone)
                // 代理机上下行通常几乎重合：上行画在下面、下行画在上面，保证蓝线可见
                LineMark(x: .value("t", s.t), y: .value("v", s.up), series: .value("s", "up"))
                    .foregroundStyle(upColor)
                    .lineStyle(StrokeStyle(lineWidth: 2.2))
                    .interpolationMethod(.monotone)
                LineMark(x: .value("t", s.t), y: .value("v", s.down), series: .value("s", "down"))
                    .foregroundStyle(downColor)
                    .lineStyle(StrokeStyle(lineWidth: 1.2))
                    .interpolationMethod(.monotone)
            }
        }
        .chartXAxis(.hidden)
        .chartYAxis {
            AxisMarks(position: .leading, values: [0, axis.step, axis.top]) { mark in
                if let speed = mark.as(Double.self) {
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                        .foregroundStyle(Color.primary.opacity(speed == 0 ? 0.22 : 0.16))
                }
            }
        }
        .chartLegend(.hidden)
        .chartXScale(domain: window)
        .chartYScale(domain: 0...axis.top)
        .chartOverlay { proxy in
            GeometryReader { geometry in
                if let anchor = proxy.plotFrame {
                    let plot = geometry[anchor]
                    ZStack(alignment: .topLeading) {
                        if let topY = proxy.position(forY: axis.top) {
                            Text(axis.label(for: axis.top))
                                .offset(x: plot.minX, y: plot.minY + topY + 2)
                        }
                        if let midY = proxy.position(forY: axis.step) {
                            Text(axis.label(for: axis.step))
                                .offset(x: plot.minX, y: plot.minY + midY + 2)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .font(.system(size: 9).monospacedDigit())
                    .foregroundStyle(Color.primary.opacity(0.58))
                    .allowsHitTesting(false)
                }
            }
        }
        .overlay {
            if visibleSamples.count < 2 {
                Text("等待数据…").font(.system(size: 10)).foregroundStyle(.secondary)
            }
        }
    }
}

struct MetricBar: View {
    let title: String
    let value: Double  // 0...1

    var color: Color { value < 0.6 ? .green : value < 0.85 ? .yellow : .red }

    var body: some View {
        HStack(spacing: 8) {
            Text(title).frame(width: 28, alignment: .leading)
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.primary.opacity(0.12))
                    Capsule().fill(color.gradient)
                        .frame(width: max(3, g.size.width * min(max(value, 0), 1)))
                }
            }
            .frame(height: 6)
            Text("\(Int((value * 100).rounded()))%")
                .monospacedDigit()
                .frame(width: 36, alignment: .trailing)
        }
        .font(.system(size: 11))
    }
}

struct NodeLatencyView: View {
    let history: LatencyHistory
    let carriers: [String]
    let now: Date
    @Environment(\.colorScheme) private var colorScheme

    // Glassmorphism 的标准信号色，按网页的浅色和深色模式使用相同的 sRGB 值。
    private static let lightPalette: [UInt32] = [0x059669, 0x4ADE80, 0xA3E635, 0xFACC15, 0xF43F5E]
    private static let darkPalette: [UInt32] = [0x10B981, 0x4ADE80, 0xA3E635, 0xFDE047, 0xFB7185]

    private static func srgb(_ hex: UInt32) -> Color {
        Color(.sRGB, red: Double((hex >> 16) & 0xFF) / 255,
              green: Double((hex >> 8) & 0xFF) / 255,
              blue: Double(hex & 0xFF) / 255, opacity: 1)
    }

    private func color(for round: LatencyRound) -> Color {
        let isDark = colorScheme == .dark
        if round.readings.isEmpty {
            return Self.srgb(isDark ? 0xD0D0D9 : 0x373742).opacity(0.15)
        }
        let signal: Int
        switch round.median ?? .infinity {
        case ...60: signal = 0
        case ...100: signal = 1
        case ...160: signal = 2
        case ...200: signal = 3
        default: signal = 4
        }
        let palette = isDark ? Self.darkPalette : Self.lightPalette
        return Self.srgb(palette[signal])
    }

    var body: some View {
        let activeCarriers = history.carriers.isEmpty ? carriers : history.carriers
        VStack(spacing: 3) {
            ForEach(activeCarriers, id: \.self) { carrier in
                let rounds = history.rounds(for: carrier, now: now)
                let latest = rounds.last {
                    !$0.readings.isEmpty && ($0.time.map { now.timeIntervalSince($0) <= history.interval * 3 } ?? false)
                }
                HStack(spacing: 7) {
                    Text(carrier).foregroundStyle(.secondary)
                        .frame(width: 28, alignment: .leading)
                    HStack(spacing: 2) {
                        ForEach(rounds) { round in
                            RoundedRectangle(cornerRadius: 2, style: .continuous)
                                .fill(color(for: round))
                                .frame(maxWidth: .infinity)
                                .frame(height: 7)
                                .help("\(carrier) · \(round.detail)")
                        }
                    }
                    .accessibilityHidden(true)
                    Text(latest?.label ?? "—")
                        .fontWeight(.medium)
                        .monospacedDigit()
                        .frame(width: 42, alignment: .trailing)
                        .help(latest?.detail ?? "暂无近期采样")
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(carrier)延迟 \(latest?.label ?? "暂无数据")")
            }
        }
        .font(.system(size: 10))
        .lineLimit(1)
    }
}

// MARK: - 状态点、系统图标与国旗

final class PulsingDotNSView: NSView {
    private let ringLayer = CALayer()
    private let coreLayer = CALayer()
    private var currentOnline: Bool?
    private var currentActive: Bool?
    private var lastReducedMotion: Bool?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.masksToBounds = false
        ringLayer.masksToBounds = false
        layer?.addSublayer(ringLayer)
        layer?.addSublayer(coreLayer)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func layout() {
        super.layout()
        let d: CGFloat = 8
        let rect = CGRect(x: (bounds.width - d) / 2, y: (bounds.height - d) / 2, width: d, height: d)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        ringLayer.bounds = CGRect(origin: .zero, size: CGSize(width: d, height: d))
        ringLayer.position = CGPoint(x: rect.midX, y: rect.midY)
        ringLayer.cornerRadius = d / 2
        coreLayer.frame = rect
        coreLayer.cornerRadius = d / 2
        CATransaction.commit()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        if let online = currentOnline { applyColors(online: online, active: currentActive ?? true) }
    }

    private func applyColors(online: Bool, active: Bool) {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            let color: NSColor = !active ? .systemOrange : (online ? .systemGreen : .systemRed)
            let cgColor = color.cgColor
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            coreLayer.backgroundColor = cgColor
            ringLayer.backgroundColor = cgColor
            CATransaction.commit()
        }
    }

    func update(online: Bool, active: Bool, reduceMotion: Bool) {
        applyColors(online: online, active: active)

        guard currentOnline != online || currentActive != active || lastReducedMotion != reduceMotion else { return }
        currentOnline = online
        currentActive = active
        lastReducedMotion = reduceMotion
        ringLayer.removeAllAnimations()
        ringLayer.opacity = 0
        guard active, !reduceMotion else { return }

        let scale = CABasicAnimation(keyPath: "transform.scale")
        scale.fromValue = 1.0
        scale.toValue = 2.2
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 0.68
        fade.toValue = 0.0
        let group = CAAnimationGroup()
        group.animations = [scale, fade]
        group.duration = 1.6
        group.timingFunction = CAMediaTimingFunction(name: .easeOut)
        group.repeatCount = .infinity
        group.isRemovedOnCompletion = false
        ringLayer.add(group, forKey: "ping")
    }
}

struct StatusDot: NSViewRepresentable {
    let online: Bool
    var active: Bool = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeNSView(context: Context) -> PulsingDotNSView {
        let v = PulsingDotNSView(frame: NSRect(x: 0, y: 0, width: 18, height: 18))
        v.update(online: online, active: active, reduceMotion: reduceMotion)
        return v
    }

    func updateNSView(_ v: PulsingDotNSView, context: Context) {
        v.update(online: online, active: active, reduceMotion: reduceMotion)
    }
}

enum OSKind {
    case debian, ubuntu, aliyun, alpine, centos, rocky, alma, arch, fedora, redhat, opensuse, freebsd, openwrt, windows, macos, linux

    init(raw: String) {
        let s = raw.lowercased()
        if s.contains("debian") || s.contains("deb ") { self = .debian }
        else if s.contains("ubuntu") || s.contains("elementary") { self = .ubuntu }
        else if s.contains("aliyun") || s.contains("alibaba") { self = .aliyun }
        else if s.contains("alpine") { self = .alpine }
        else if s.contains("centos") || s.contains("cent os") { self = .centos }
        else if s.contains("rocky") { self = .rocky }
        else if s.contains("alma") { self = .alma }
        else if s.contains("arch") { self = .arch }
        else if s.contains("fedora") { self = .fedora }
        else if s.contains("redhat") || s.contains("red hat") || s.contains("rhel") { self = .redhat }
        else if s.contains("suse") { self = .opensuse }
        else if s.contains("freebsd") || s.contains("bsd") { self = .freebsd }
        else if s.contains("openwrt") || s.contains("immortal") || s.contains("istore") { self = .openwrt }
        else if s.contains("windows") || s.contains("microsoft") || s.hasPrefix("win") { self = .windows }
        else if s.contains("macos") || s.contains("darwin") || s.contains("os x") { self = .macos }
        else { self = .linux }
    }

    var shortName: String {
        switch self {
        case .debian: return "Debian"
        case .ubuntu: return "Ubuntu"
        case .aliyun: return "Alibaba Cloud Linux"
        case .alpine: return "Alpine Linux"
        case .centos: return "CentOS"
        case .rocky: return "Rocky Linux"
        case .alma: return "AlmaLinux"
        case .arch: return "Arch Linux"
        case .fedora: return "Fedora"
        case .redhat: return "Red Hat"
        case .opensuse: return "openSUSE"
        case .freebsd: return "FreeBSD"
        case .openwrt: return "OpenWrt"
        case .windows: return "Windows"
        case .macos: return "macOS"
        case .linux: return "Linux"
        }
    }
}

struct OSIconView: View {
    let os: String
    private let size: CGFloat = 13

    var body: some View {
        let kind = OSKind(raw: os)
        Group {
            switch kind {
            case .debian:
                Canvas { ctx, sz in
                    let w = sz.width, h = sz.height
                    var p = Path()
                    p.move(to: CGPoint(x: w * 0.54, y: h * 0.90))
                    p.addCurve(to: CGPoint(x: w * 0.14, y: h * 0.44),
                               control1: CGPoint(x: w * 0.22, y: h * 0.85),
                               control2: CGPoint(x: w * 0.10, y: h * 0.66))
                    p.addCurve(to: CGPoint(x: w * 0.56, y: h * 0.10),
                               control1: CGPoint(x: w * 0.18, y: h * 0.20),
                               control2: CGPoint(x: w * 0.36, y: h * 0.08))
                    p.addCurve(to: CGPoint(x: w * 0.86, y: h * 0.44),
                               control1: CGPoint(x: w * 0.78, y: h * 0.12),
                               control2: CGPoint(x: w * 0.90, y: h * 0.28))
                    p.addCurve(to: CGPoint(x: w * 0.56, y: h * 0.67),
                               control1: CGPoint(x: w * 0.83, y: h * 0.60),
                               control2: CGPoint(x: w * 0.70, y: h * 0.70))
                    p.addCurve(to: CGPoint(x: w * 0.40, y: h * 0.45),
                               control1: CGPoint(x: w * 0.44, y: h * 0.64),
                               control2: CGPoint(x: w * 0.37, y: h * 0.54))
                    p.addCurve(to: CGPoint(x: w * 0.60, y: h * 0.36),
                               control1: CGPoint(x: w * 0.43, y: h * 0.36),
                               control2: CGPoint(x: w * 0.53, y: h * 0.33))
                    ctx.stroke(p, with: .color(Color(.sRGB, red: 0.84, green: 0.04, blue: 0.32)),
                               style: StrokeStyle(lineWidth: 1.75, lineCap: .round, lineJoin: .round))
                }
            case .ubuntu:
                Canvas { ctx, sz in
                    let w = sz.width, h = sz.height
                    let c = CGPoint(x: w / 2, y: h / 2)
                    let orange = Color(.sRGB, red: 0.91, green: 0.33, blue: 0.13)
                    ctx.fill(Path(ellipseIn: CGRect(origin: .zero, size: sz)), with: .color(orange))
                    let ringR = w * 0.27
                    ctx.stroke(Path(ellipseIn: CGRect(x: c.x - ringR, y: c.y - ringR, width: ringR * 2, height: ringR * 2)),
                               with: .color(.white), lineWidth: 1.55)
                    for deg in [180.0, 60.0, -60.0] {
                        let rad = deg * .pi / 180
                        let px = c.x + cos(rad) * ringR
                        let py = c.y + sin(rad) * ringR
                        let gapR = w * 0.135
                        let dotR = w * 0.095
                        ctx.fill(Path(ellipseIn: CGRect(x: px - gapR, y: py - gapR, width: gapR * 2, height: gapR * 2)),
                                 with: .color(orange))
                        ctx.fill(Path(ellipseIn: CGRect(x: px - dotR, y: py - dotR, width: dotR * 2, height: dotR * 2)),
                                 with: .color(.white))
                    }
                }
            case .aliyun:
                Canvas { ctx, sz in
                    let w = sz.width, h = sz.height
                    let orange = Color(.sRGB, red: 1.0, green: 0.42, blue: 0.0)
                    let style = StrokeStyle(lineWidth: 1.7, lineCap: .round, lineJoin: .round)
                    var left = Path()
                    left.move(to: CGPoint(x: w * 0.30, y: h * 0.24))
                    left.addLine(to: CGPoint(x: w * 0.12, y: h * 0.34))
                    left.addLine(to: CGPoint(x: w * 0.12, y: h * 0.66))
                    left.addLine(to: CGPoint(x: w * 0.30, y: h * 0.76))
                    var right = Path()
                    right.move(to: CGPoint(x: w * 0.70, y: h * 0.24))
                    right.addLine(to: CGPoint(x: w * 0.88, y: h * 0.34))
                    right.addLine(to: CGPoint(x: w * 0.88, y: h * 0.66))
                    right.addLine(to: CGPoint(x: w * 0.70, y: h * 0.76))
                    var mid = Path()
                    mid.move(to: CGPoint(x: w * 0.34, y: h * 0.50))
                    mid.addLine(to: CGPoint(x: w * 0.66, y: h * 0.50))
                    ctx.stroke(left, with: .color(orange), style: style)
                    ctx.stroke(right, with: .color(orange), style: style)
                    ctx.stroke(mid, with: .color(orange), style: style)
                }
            case .alpine:
                Canvas { ctx, sz in
                    let w = sz.width, h = sz.height
                    let blue = Color(.sRGB, red: 0.05, green: 0.35, blue: 0.50)
                    ctx.fill(Path(roundedRect: CGRect(origin: .zero, size: sz), cornerRadius: 3), with: .color(blue))
                    var m = Path()
                    m.move(to: CGPoint(x: w * 0.16, y: h * 0.74))
                    m.addLine(to: CGPoint(x: w * 0.42, y: h * 0.30))
                    m.addLine(to: CGPoint(x: w * 0.64, y: h * 0.66))
                    m.move(to: CGPoint(x: w * 0.56, y: h * 0.52))
                    m.addLine(to: CGPoint(x: w * 0.68, y: h * 0.38))
                    m.addLine(to: CGPoint(x: w * 0.84, y: h * 0.74))
                    ctx.stroke(m, with: .color(.white), style: StrokeStyle(lineWidth: 1.4, lineCap: .round, lineJoin: .round))
                }
            case .centos:
                Canvas { ctx, sz in
                    let w = sz.width
                    let pad = w * 0.10, gap = w * 0.08
                    let cell = (w - pad * 2 - gap) / 2
                    let colors: [Color] = [
                        Color(.sRGB, red: 0.58, green: 0.13, blue: 0.47),
                        Color(.sRGB, red: 0.94, green: 0.65, blue: 0.14),
                        Color(.sRGB, red: 0.61, green: 0.80, blue: 0.16),
                        Color(.sRGB, red: 0.15, green: 0.15, blue: 0.47),
                    ]
                    let origins = [
                        CGPoint(x: pad, y: pad),
                        CGPoint(x: pad + cell + gap, y: pad),
                        CGPoint(x: pad, y: pad + cell + gap),
                        CGPoint(x: pad + cell + gap, y: pad + cell + gap),
                    ]
                    for (origin, color) in zip(origins, colors) {
                        ctx.fill(Path(roundedRect: CGRect(origin: origin, size: CGSize(width: cell, height: cell)), cornerRadius: 1.2),
                                 with: .color(color))
                    }
                }
            case .rocky:
                Canvas { ctx, sz in
                    let w = sz.width, h = sz.height
                    let green = Color(.sRGB, red: 0.06, green: 0.73, blue: 0.51)
                    ctx.fill(Path(ellipseIn: CGRect(origin: .zero, size: sz)), with: .color(green))
                    var notch = Path()
                    notch.move(to: CGPoint(x: w * 0.24, y: h * 0.74))
                    notch.addLine(to: CGPoint(x: w * 0.56, y: h * 0.36))
                    notch.addLine(to: CGPoint(x: w * 0.80, y: h * 0.64))
                    ctx.stroke(notch, with: .color(.white), style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
                }
            case .alma:
                Canvas { ctx, sz in
                    let w = sz.width, h = sz.height
                    let r = w * 0.26
                    let pts: [(CGPoint, Color)] = [
                        (CGPoint(x: w * 0.50, y: h * 0.26), Color(.sRGB, red: 1.0, green: 0.27, blue: 0.29)),
                        (CGPoint(x: w * 0.74, y: h * 0.50), Color(.sRGB, red: 0.0, green: 0.41, blue: 0.85)),
                        (CGPoint(x: w * 0.50, y: h * 0.74), Color(.sRGB, red: 0.53, green: 0.85, blue: 0.18)),
                        (CGPoint(x: w * 0.26, y: h * 0.50), Color(.sRGB, red: 1.0, green: 0.80, blue: 0.07)),
                    ]
                    for (pt, color) in pts {
                        ctx.fill(Path(ellipseIn: CGRect(x: pt.x - r, y: pt.y - r, width: r * 2, height: r * 2)),
                                 with: .color(color.opacity(0.9)))
                    }
                }
            case .arch:
                Canvas { ctx, sz in
                    let w = sz.width, h = sz.height
                    var p = Path()
                    p.move(to: CGPoint(x: w * 0.50, y: h * 0.08))
                    p.addLine(to: CGPoint(x: w * 0.88, y: h * 0.90))
                    p.addLine(to: CGPoint(x: w * 0.66, y: h * 0.82))
                    p.addQuadCurve(to: CGPoint(x: w * 0.50, y: h * 0.56), control: CGPoint(x: w * 0.64, y: h * 0.58))
                    p.addQuadCurve(to: CGPoint(x: w * 0.34, y: h * 0.82), control: CGPoint(x: w * 0.36, y: h * 0.58))
                    p.addLine(to: CGPoint(x: w * 0.12, y: h * 0.90))
                    p.closeSubpath()
                    ctx.fill(p, with: .color(Color(.sRGB, red: 0.09, green: 0.58, blue: 0.82)))
                }
            case .fedora:
                ZStack {
                    Circle().fill(Color(.sRGB, red: 0.24, green: 0.43, blue: 0.71))
                    Text("f").font(.system(size: 10, weight: .bold, design: .rounded)).foregroundStyle(.white)
                }
            case .redhat:
                Canvas { ctx, sz in
                    let w = sz.width, h = sz.height
                    let red = Color(.sRGB, red: 0.93, green: 0.0, blue: 0.0)
                    ctx.fill(Path(ellipseIn: CGRect(x: w * 0.08, y: h * 0.52, width: w * 0.84, height: h * 0.34)), with: .color(red))
                    ctx.fill(Path(roundedRect: CGRect(x: w * 0.26, y: h * 0.20, width: w * 0.48, height: h * 0.42), cornerRadius: 3), with: .color(red))
                    ctx.fill(Path(CGRect(x: w * 0.26, y: h * 0.48, width: w * 0.48, height: h * 0.10)), with: .color(.black.opacity(0.65)))
                }
            case .opensuse:
                ZStack {
                    Circle().fill(Color(.sRGB, red: 0.45, green: 0.73, blue: 0.15))
                    Text("S").font(.system(size: 8.5, weight: .bold, design: .rounded)).foregroundStyle(.white)
                }
            case .freebsd:
                Canvas { ctx, sz in
                    let w = sz.width, h = sz.height
                    let red = Color(.sRGB, red: 0.67, green: 0.17, blue: 0.16)
                    ctx.fill(Path(ellipseIn: CGRect(x: w * 0.14, y: h * 0.22, width: w * 0.72, height: h * 0.72)), with: .color(red))
                    var horns = Path()
                    horns.move(to: CGPoint(x: w * 0.26, y: h * 0.34))
                    horns.addLine(to: CGPoint(x: w * 0.10, y: h * 0.10))
                    horns.addLine(to: CGPoint(x: w * 0.40, y: h * 0.26))
                    horns.move(to: CGPoint(x: w * 0.74, y: h * 0.34))
                    horns.addLine(to: CGPoint(x: w * 0.90, y: h * 0.10))
                    horns.addLine(to: CGPoint(x: w * 0.60, y: h * 0.26))
                    ctx.fill(horns, with: .color(red))
                }
            case .openwrt:
                ZStack {
                    Circle().fill(Color(.sRGB, red: 0.0, green: 0.71, blue: 0.89))
                    Image(systemName: "wifi").font(.system(size: 7.5, weight: .bold)).foregroundStyle(.white)
                }
            case .windows:
                Canvas { ctx, sz in
                    let w = sz.width
                    let pad = w * 0.10, gap = w * 0.10
                    let cell = (w - pad * 2 - gap) / 2
                    let blue = Color(.sRGB, red: 0.0, green: 0.47, blue: 0.83)
                    for row in 0..<2 {
                        for col in 0..<2 {
                            let rect = CGRect(x: pad + CGFloat(col) * (cell + gap),
                                              y: pad + CGFloat(row) * (cell + gap),
                                              width: cell, height: cell)
                            ctx.fill(Path(roundedRect: rect, cornerRadius: 0.8), with: .color(blue))
                        }
                    }
                }
            case .macos:
                Image(systemName: "apple.logo")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(Color.primary.opacity(0.82))
            case .linux:
                ZStack {
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(Color.primary.opacity(0.14))
                    Image(systemName: "terminal")
                        .font(.system(size: 7.5, weight: .bold))
                        .foregroundStyle(Color.primary.opacity(0.75))
                }
            }
        }
        .frame(width: size, height: size)
        .help(os.isEmpty ? kind.shortName : os)
    }
}

func flagEmoji(from region: String) -> String {
    let trimmed = region.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return "" }
    if trimmed.unicodeScalars.contains(where: { (0x1F1E6...0x1F1FF).contains($0.value) }) {
        return trimmed
    }
    let upper = trimmed.uppercased()
    let scalars = Array(upper.unicodeScalars)
    if scalars.count == 2, scalars.allSatisfy({ $0.value >= 65 && $0.value <= 90 }) {
        let converted = scalars.compactMap { UnicodeScalar(0x1F1E6 + ($0.value - 65)) }
        if converted.count == 2 { return String(String.UnicodeScalarView(converted)) }
    }
    return ""
}

struct NodeHeaderBadges: View {
    let os: String
    let region: String

    var body: some View {
        let flag = flagEmoji(from: region)
        if !os.isEmpty || !flag.isEmpty {
            HStack(spacing: 4) {
                if !os.isEmpty {
                    OSIconView(os: os)
                }
                if !flag.isEmpty {
                    Text(flag)
                        .font(.system(size: 13))
                        .help(region)
                }
            }
            .fixedSize()
        }
    }
}

struct NodeCard: View {
    let node: NodeState
    let resetDay: Int?
    let reserveTrafficSubline: Bool
    let showLatency: Bool
    let latencyCarriers: [String]
    let stale: Bool
    let minutes: Double
    let now: Date

    private func quotaColor(_ ratio: Double) -> Color {
        if ratio >= 0.95 { return .red }
        if ratio >= 0.80 { return .orange }
        return .secondary
    }

    var body: some View {
        let hasResetOrQuota = resetDay != nil || (node.hasData && node.trafficUsageRatio != nil)
        Card {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    StatusDot(online: node.online, active: !stale)
                        .frame(width: 18, height: 18)
                        .padding(-5)
                    Text(node.name).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                    Spacer(minLength: 4)
                    if !node.online {
                        Text(offlineText(node.lastSeen, now: now))
                            .font(.system(size: 10)).foregroundStyle(.secondary)
                            .lineLimit(1)
                    } else {
                        NodeHeaderBadges(os: node.os, region: node.region)
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    Sparkline(samples: node.history, minutes: minutes, now: now)
                        .frame(height: 54)

                    HStack(spacing: 0) {
                        Text("↑ ").foregroundStyle(upColor)
                        Text(formatBytes(node.up) + "/s")
                        Spacer(minLength: 6)
                        Text("↓ ").foregroundStyle(downColor)
                        Text(formatBytes(node.down) + "/s")
                    }
                    .font(.system(size: 11, weight: .medium))
                    .monospacedDigit()

                    VStack(spacing: 6) {
                        MetricBar(title: "CPU", value: node.cpu / 100)
                        MetricBar(title: "MEM", value: node.ramTotal > 0 ? node.ramUsed / node.ramTotal : 0)
                    }
                    .padding(.top, 2)

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 8) {
                            Text("流量").frame(width: 28, alignment: .leading)
                            if node.hasData {
                                HStack(spacing: 0) {
                                    Text("↑ ").foregroundStyle(upColor)
                                    Text(formatBytes(node.monthUp, decimals: 1)).fontWeight(.semibold)
                                    Spacer(minLength: 6)
                                    Text("↓ ").foregroundStyle(downColor)
                                    Text(formatBytes(node.monthDown, decimals: 1)).fontWeight(.semibold)
                                }
                                .monospacedDigit()
                            } else {
                                Text("—")
                            }
                        }
                        .font(.system(size: 11))
                        if reserveTrafficSubline {
                            HStack(spacing: 6) {
                                if let day = resetDay {
                                    Text(resetText(day: day, now: now))
                                        .foregroundStyle(.secondary)
                                } else if !hasResetOrQuota {
                                    Text(" ")
                                        .opacity(0)
                                        .accessibilityHidden(true)
                                }
                                Spacer(minLength: 4)
                                if node.hasData, let ratio = node.trafficUsageRatio {
                                    Text("\(Int((ratio * 100).rounded()))% / \(formatBytes(node.trafficLimit, decimals: 0))")
                                        .monospacedDigit()
                                        .foregroundStyle(quotaColor(ratio))
                                }
                            }
                            .font(.system(size: 10))
                            .lineLimit(1)
                        }
                    }

                    if showLatency {
                        NodeLatencyView(history: node.latencyHistory, carriers: latencyCarriers, now: now)
                    }
                }
                .compositingGroup()
                .saturation(!node.online ? 0 : (stale ? 0.45 : 1))
            }
        }
        .opacity(!node.online ? 0.65 : (stale ? 0.82 : 1))
    }
}

struct ContentView: View {
    @ObservedObject var store: Store

    private static let timeFmt: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        return f
    }()

    var statusText: String {
        if let e = store.errorText {
            if let t = store.lastSuccess { return "⚠ \(e) · 上次 \(Self.timeFmt.string(from: t))" }
            return "⚠ \(e)"
        }
        if let t = store.lastSuccess { return "更新于 \(Self.timeFmt.string(from: t))" }
        return "加载中…"
    }

    private var nodeRows: [[NodeState]] {
        let cols = max(1, store.config.columns)
        return stride(from: 0, to: store.nodes.count, by: cols).map {
            Array(store.nodes[$0..<min($0 + cols, store.nodes.count)])
        }
    }

    var body: some View {
        VStack(alignment: .trailing, spacing: 6) {
            if store.nodes.isEmpty {
                Card {
                    VStack(spacing: 4) {
                        Text(store.errorText ?? "加载中…")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.secondary)
                        if store.errorText != nil {
                            Text("右键或菜单栏可快速配置")
                                .font(.system(size: 10))
                                .foregroundStyle(.tertiary)
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: 60)
                }
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(Array(nodeRows.enumerated()), id: \.offset) { _, row in
                        let rowShowsSubline = row.contains {
                            store.resetDay(for: $0) != nil || ($0.hasData && $0.trafficUsageRatio != nil)
                        }
                        let rowShowsLatency = store.config.showLatency && row.contains { $0.latencyHistory.hasAnyData }
                        HStack(alignment: .top, spacing: 10) {
                            ForEach(row) { n in
                                NodeCard(node: n, resetDay: store.resetDay(for: n),
                                         reserveTrafficSubline: rowShowsSubline,
                                         showLatency: rowShowsLatency,
                                         latencyCarriers: store.config.latencyCarriers,
                                         stale: store.isStale,
                                         minutes: store.config.historyMinutes, now: store.now)
                            }
                        }
                    }
                }
            }
            Text(statusText)
                .font(.system(size: 9.5))
                .foregroundStyle(store.errorText == nil ? Color.secondary : Color.orange)
                .padding(.horizontal, 8).padding(.vertical, 3)
                .background(CardSurface(radius: 8))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(Color.primary.opacity(store.config.cardStyle == "solid" ? 0.08 : 0), lineWidth: 0.5)
                )
                .shadow(color: .black.opacity(store.config.cardStyle == "solid" ? 0.14 : 0), radius: 4, y: 1.5)
        }
        .environment(\.cardSolid, store.config.cardStyle == "solid")
        .padding(14)
        .fixedSize()
    }
}

// MARK: - 窗口与交互

final class InteractiveHostingView<V: View>: NSHostingView<V> {
    var onClick: (() -> Void)?
    var menuProvider: (() -> NSMenu)?
    var isLocked: () -> Bool = { true }
    var onDragEnd: (() -> Void)?
    private var downPoint: NSPoint?
    private var downOrigin: NSPoint?
    private var dragging = false

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        downPoint = NSEvent.mouseLocation
        downOrigin = window?.frame.origin
        dragging = false
    }

    override func mouseDragged(with event: NSEvent) {
        guard !isLocked(), let p0 = downPoint, let o0 = downOrigin, let w = window else { return }
        let p = NSEvent.mouseLocation
        let dx = p.x - p0.x, dy = p.y - p0.y
        if !dragging, hypot(dx, dy) < 3 { return }
        dragging = true
        w.setFrameOrigin(NSPoint(x: o0.x + dx, y: o0.y + dy))
    }

    override func mouseUp(with event: NSEvent) {
        if dragging {
            onDragEnd?()
        } else if let p0 = downPoint, hypot(NSEvent.mouseLocation.x - p0.x, NSEvent.mouseLocation.y - p0.y) < 3 {
            onClick?()
        }
        downPoint = nil
        dragging = false
    }

    override func rightMouseDown(with event: NSEvent) {
        if let menu = menuProvider?() {
            NSMenu.popUpContextMenu(menu, with: event, for: self)
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let store = Store(config: WidgetConfig.load())
    var window: NSWindow!
    var hosting: InteractiveHostingView<ContentView>!

    private static let lockedKey = "positionLocked"
    var positionLocked: Bool {
        get { UserDefaults.standard.object(forKey: Self.lockedKey) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: Self.lockedKey) }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        hosting = InteractiveHostingView(rootView: ContentView(store: store))
        hosting.onClick = { [weak self] in self?.openPanel() }
        hosting.menuProvider = { [weak self] in self?.makeMenu() ?? NSMenu() }
        hosting.isLocked = { [weak self] in self?.positionLocked ?? true }
        hosting.onDragEnd = { [weak self] in self?.recordPlacement() }

        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 500, height: 260),
                         styleMask: [.borderless], backing: .buffered, defer: false)
        w.isOpaque = false
        w.backgroundColor = .clear
        w.hasShadow = false
        // 与系统桌面小组件同层（desktopIcon + 2）。+1 层在「桌面与程序坞 → 显示项目：在桌面上」
        // 关闭时会随桌面图标一起被隐藏，只在「显示桌面」时出现
        w.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 2)
        // .stationary：「显示桌面」时留在原地（.transient 会被当普通窗口推开）。
        // 调度中心里 .stationary 窗口会保持显示，由 MissionControlWatcher 检测后淡出。
        w.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
        w.isReleasedWhenClosed = false
        w.contentView = hosting
        window = w

        // 旧版用系统 frame autosave 存绝对坐标，换显示器组合会跑偏；改为按屏幕存比例
        UserDefaults.standard.removeObject(forKey: "NSWindow Frame KomariWidgetMain")
        loadPlacements()
        fitWindow()
        w.orderFrontRegardless()

        store.onLayoutChange = { [weak self] in
            DispatchQueue.main.async { self?.fitWindow() }
        }
        store.onStateChange = { [weak self] in
            DispatchQueue.main.async { self?.updateStatusItem() }
        }
        store.start()

        setupStatusItem()
        startMissionControlWatch()

        // 切换空间 / 进出全屏后主动拉回
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.window.orderFrontRegardless() }
        }
        // NSHostingView 会随内容自动改窗口尺寸；尺寸变了就按比例重新摆放
        NotificationCenter.default.addObserver(
            forName: NSWindow.didResizeNotification, object: w, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.applyPlacement() }
        }
        // 息屏 / 休眠暂停轮询省电，亮屏 / 唤醒后恢复刷新并重新摆放
        let onSleep: @Sendable (Notification) -> Void = { [weak self] _ in
            MainActor.assumeIsolated { self?.store.pause() }
        }
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.screensDidSleepNotification, object: nil, queue: .main, using: onSleep)
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.willSleepNotification, object: nil, queue: .main, using: onSleep)

        // 显示器插拔 / 合盖 / 分辨率变化：屏幕信息可能分几次更新，稍等再摆放
        let relayout: @Sendable (Notification) -> Void = { [weak self] _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                MainActor.assumeIsolated {
                    self?.applyPlacement()
                    self?.rebuildDockBaseline()  // 显示器变化后程序坞可能重建窗口
                }
            }
        }
        let onWake: @Sendable (Notification) -> Void = { [weak self] note in
            MainActor.assumeIsolated { self?.store.resume() }
            relayout(note)
        }
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main, using: relayout)
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main, using: onWake)
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main, using: onWake)

        if let path = ProcessInfo.processInfo.environment["KOMARI_WIDGET_SNAPSHOT"] {
            DispatchQueue.main.asyncAfter(deadline: .now() + 8) { [weak self] in
                self?.snapshot(to: path)
                print("SNAPSHOT=\(path) size=\(Int(w.frame.width))x\(Int(w.frame.height))")
                fflush(stdout)
            }
        }
    }

    /// 调试用：把窗口内容渲染成 PNG（毛玻璃无法离屏渲染，用灰底代替）
    func snapshot(to path: String) {
        guard let view = window.contentView else { return }
        let b = view.bounds
        guard let rep = view.bitmapImageRepForCachingDisplay(in: b) else { return }
        view.cacheDisplay(in: b, to: rep)
        let img = NSImage(size: b.size)
        img.lockFocus()
        NSColor(calibratedWhite: 0.42, alpha: 1).setFill()
        b.fill()
        rep.draw(in: b, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        img.unlockFocus()
        if let tiff = img.tiffRepresentation, let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) {
            try? png.write(to: URL(fileURLWithPath: path))
        }
    }

    /// 按内容调整窗口大小，然后按比例重新摆放
    func fitWindow() {
        guard let w = window else { return }
        hosting.layoutSubtreeIfNeeded()
        let size = hosting.fittingSize
        if size.width > 0, size.height > 0, size != w.frame.size {
            w.setContentSize(size)
        }
        applyPlacement()
    }

    // MARK: 按「显示器组合」记忆位置（类似 macOS 记窗口布局）
    //
    // 位置用比例 (fx, fy) 表示：卡片左下角在「可见区域内缩 16pt、再减去卡片尺寸」的可移动范围里的比例，
    // 0 = 左/下，1 = 右/上，所以换分辨率也能按比例还原。
    // configPlacements：键为当前连接的全部显示器 UUID（排序后拼接），值为该组合下组件所在的显示器及比例。
    //   例：只有外接显示器（合盖）一份；内建屏 + 外接显示器（开盖）一份——在哪种组合下拖动，只更新那种组合。
    // displayPlacements：每块显示器最近一次被放置的位置，用于没见过的显示器组合时兜底。

    struct Placement: Codable {
        var display: String
        var fx: Double
        var fy: Double
        var t: Double  // 记录时间，兜底时取最近的
    }

    private let cardInset: CGFloat = 14   // 卡片外的透明留白（给阴影用）
    private let edgeMargin: CGFloat = 16  // 与屏幕边缘的距离，同系统小组件
    private let snapDistance: CGFloat = 24
    private var configPlacements: [String: Placement] = [:]
    private var displayPlacements: [String: Placement] = [:]

    private func loadPlacements() {
        let d = UserDefaults.standard
        let dec = JSONDecoder()
        if let data = d.data(forKey: "configPlacements"),
           let p = try? dec.decode([String: Placement].self, from: data) { configPlacements = p }
        if let data = d.data(forKey: "displayPlacements"),
           let p = try? dec.decode([String: Placement].self, from: data) { displayPlacements = p }
        // 清掉上一版（按单块屏幕 + 首选屏幕）的数据
        d.removeObject(forKey: "placements")
        d.removeObject(forKey: "preferredDisplay")
    }

    private func savePlacements() {
        let d = UserDefaults.standard
        let enc = JSONEncoder()
        if let data = try? enc.encode(configPlacements) { d.set(data, forKey: "configPlacements") }
        if let data = try? enc.encode(displayPlacements) { d.set(data, forKey: "displayPlacements") }
    }

    private func configKey() -> String {
        NSScreen.screens.map(\.displayUUID).sorted().joined(separator: "+")
    }

    private func movableRange(on s: NSScreen, card: CGSize) -> CGRect {
        let u = s.visibleFrame.insetBy(dx: edgeMargin, dy: edgeMargin)
        return CGRect(x: u.minX, y: u.minY, width: max(0, u.width - card.width), height: max(0, u.height - card.height))
    }

    private func cardRect(_ f: NSRect) -> NSRect { f.insetBy(dx: cardInset, dy: cardInset) }

    /// 当前显示器组合下应使用的屏幕与比例
    private func resolvePlacement() -> (NSScreen, Placement)? {
        let screens = NSScreen.screens
        func screen(_ id: String) -> NSScreen? { screens.first { $0.displayUUID == id } }
        // 1. 这个组合下用户放过的位置
        if let p = configPlacements[configKey()], let s = screen(p.display) { return (s, p) }
        // 2. 没见过的组合：在现有屏幕里取最近一次放置过的
        if let p = displayPlacements.values.filter({ screen($0.display) != nil }).max(by: { $0.t < $1.t }),
           let s = screen(p.display) { return (s, p) }
        // 3. 都没有：主屏幕右上角
        guard let s = NSScreen.main ?? screens.first else { return nil }
        return (s, Placement(display: s.displayUUID, fx: 1, fy: 1, t: 0))
    }

    func applyPlacement() {
        guard let w = window, let (s, p) = resolvePlacement() else { return }
        let card = cardRect(w.frame).size
        let r = movableRange(on: s, card: card)
        let origin = NSPoint(x: (r.minX + CGFloat(p.fx) * r.width - cardInset).rounded(),
                             y: (r.minY + CGFloat(p.fy) * r.height - cardInset).rounded())
        if origin != w.frame.origin { w.setFrameOrigin(origin) }
        w.orderFrontRegardless()
    }

    private func remember(_ p: Placement) {
        configPlacements[configKey()] = p
        displayPlacements[p.display] = p
        savePlacements()
        applyPlacement()
    }

    /// 用户拖动结束：按卡片中心所在屏幕记录比例（靠边 24pt 内吸附到边），只更新当前显示器组合
    func recordPlacement() {
        guard let w = window else { return }
        let card = cardRect(w.frame)
        let center = NSPoint(x: card.midX, y: card.midY)
        guard let s = NSScreen.screens.first(where: { $0.frame.contains(center) }) ?? resolvePlacement()?.0
        else { return }
        let r = movableRange(on: s, card: card.size)
        func frac(_ v: CGFloat, _ lo: CGFloat, _ len: CGFloat) -> Double {
            guard len > 0 else { return 0 }
            if (v - lo) < snapDistance { return 0 }
            if (lo + len - v) < snapDistance { return 1 }
            return Double(min(max((v - lo) / len, 0), 1))
        }
        remember(Placement(display: s.displayUUID, fx: frac(card.minX, r.minX, r.width),
                           fy: frac(card.minY, r.minY, r.height), t: Date().timeIntervalSince1970))
    }

    func openPanel() {
        if let url = URL(string: store.config.baseURL) { NSWorkspace.shared.open(url) }
    }

    var statusItem: NSStatusItem?

    // MARK: 调度中心检测
    // 通过 Dock 的覆盖窗口判断调度中心是否打开，打开时淡出组件（细节见 isMissionControlActive）。
    private var mcTimer: Timer?
    private var missionControlActive = false
    private var dockPID: pid_t?

    func startMissionControlWatch() {
        mcTimer?.invalidate()
        _ = currentDockPID()
        rebuildDockBaseline()
        let t = Timer(timeInterval: 0.2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkMissionControl() }
        }
        t.tolerance = 0.05
        RunLoop.main.add(t, forMode: .common)
        mcTimer = t
    }

    /// 程序坞栏自身的窗口编号。程序坞本身就是一个 layer 20 的全屏透明窗口（名为 "Dock"），
    /// 自动隐藏时弹出会被误判成调度中心；调度中心的全屏窗口是打开时新建、关闭即销毁的，
    /// 所以把「平时就存在」的 layer 20 窗口记为基线并排除。
    private var dockBaseline = Set<Int>()

    private func currentDockPID() -> pid_t? {
        if let pid = dockPID, let app = NSRunningApplication(processIdentifier: pid), !app.isTerminated {
            return pid
        }
        dockPID = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first?.processIdentifier
        dockBaseline = []
        if dockPID != nil { rebuildDockBaseline() }
        return dockPID
    }

    private func dockOverlayWindows(onScreenOnly: Bool) -> [(id: Int, layer: Int, rect: CGRect, onScreen: Bool)] {
        guard let dock = dockPID else { return [] }
        let opts: CGWindowListOption = onScreenOnly ? [.optionOnScreenOnly, .excludeDesktopElements] : [.optionAll]
        let list = CGWindowListCopyWindowInfo(opts, kCGNullWindowID) as? [[String: Any]] ?? []
        return list.compactMap { w in
            guard (w[kCGWindowOwnerPID as String] as? Int).map({ pid_t($0) }) == dock,
                  let layer = w[kCGWindowLayer as String] as? Int, layer == 18 || layer == 20,
                  let id = w[kCGWindowNumber as String] as? Int,
                  let bd = w[kCGWindowBounds as String] as? NSDictionary,
                  let r = CGRect(dictionaryRepresentation: bd) else { return nil }
            return (id, layer, r, (w[kCGWindowIsOnscreen as String] as? Bool) ?? false)
        }
    }

    /// 在「调度中心没开」的时刻调用：启动时、显示器变化后
    func rebuildDockBaseline() {
        guard dockPID != nil else { return }
        let ws = dockOverlayWindows(onScreenOnly: false).filter { $0.layer == 20 }
        // 若此刻恰好在调度中心里（新建窗口在屏上），只收录不在屏上的，避免把调度中心窗口当成基线
        dockBaseline = missionControlActive ? Set(ws.filter { !$0.onScreen }.map(\.id)) : Set(ws.map(\.id))
    }

    private var mcTick = 0
    /// 上一次检查时屏上的 layer 18 全屏窗口（「显示桌面」或调度中心的底板）
    private var prevL18 = Set<Int>()
    /// 本次调度中心会话里新建的 layer 18 全屏底板
    private var mcL18 = Set<Int>()
    private var mcStartTick = 0

    /// 实测（macOS 26）：
    /// - 调度中心打开时 Dock 同时新建 layer 18 + layer 20 两个全屏窗口；
    ///   鼠标悬停到某个窗口上时，layer 20 那个会被销毁，但 layer 18 底板一直保留到调度中心关闭。
    /// - 「显示桌面」只新建 layer 18 全屏窗口，没有 layer 20。
    /// - 程序坞栏自身是常驻的 layer 20 全屏窗口（基线里排除）。
    /// 所以：以「新出现的 layer 20 全屏窗口」作为进入信号，记下同时新建的 layer 18 底板，
    /// 只要底板还在就认为调度中心仍开着。
    private func isMissionControlActive() -> Bool {
        guard currentDockPID() != nil else { return false }
        mcTick += 1
        // 每 2 秒扫一次全部窗口：把离屏的 layer 20 窗口补进基线
        //（自动隐藏的程序坞栏会离屏；调度中心窗口关闭即销毁，不会离屏留存）
        if mcTick % 10 == 0 {
            for w in dockOverlayWindows(onScreenOnly: false) where w.layer == 20 && !w.onScreen {
                dockBaseline.insert(w.id)
            }
        }
        let sizes = NSScreen.screens.map(\.frame.size)
        func fullscreen(_ r: CGRect) -> Bool {
            sizes.contains { abs($0.width - r.width) < 2 && abs($0.height - r.height) < 2 }
        }
        let ws = dockOverlayWindows(onScreenOnly: true).filter { fullscreen($0.rect) }
        let l18 = Set(ws.filter { $0.layer == 18 }.map(\.id))
        let newL20 = ws.contains { $0.layer == 20 && !dockBaseline.contains($0.id) }
        defer { prevL18 = l18 }

        if !missionControlActive {
            guard newL20 else { return false }
            // 进入调度中心：记下这一刻新建的底板
            mcL18 = l18.subtracting(prevL18)
            mcStartTick = mcTick
            return true
        }
        // 进入后 0.6 秒内新冒出的底板也算（两个窗口可能不在同一帧创建）
        if mcTick - mcStartTick <= 3 { mcL18.formUnion(l18.subtracting(prevL18)) }
        mcL18.formIntersection(l18)
        if newL20 || !mcL18.isEmpty { return true }
        mcL18 = []
        return false
    }

    private func checkMissionControl() {
        let active = isMissionControlActive()
        guard active != missionControlActive, let w = window else { return }
        missionControlActive = active
        w.ignoresMouseEvents = active
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = active ? 0.1 : 0.25
            w.animator().alphaValue = active ? 0 : 1
        }
    }

    func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let b = item.button {
            b.image = NSImage(systemSymbolName: "server.rack", accessibilityDescription: "Komari Widget")
            b.imagePosition = .imageLeading
            b.target = self
            b.action = #selector(statusItemClicked)
        }
        statusItem = item
        updateStatusItem()
    }

    func updateStatusItem() {
        guard let b = statusItem?.button else { return }
        guard store.config.showStatusBarCount else {
            b.attributedTitle = NSAttributedString(string: "")
            b.contentTintColor = nil
            return
        }
        let font = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .medium)
        if !store.nodes.isEmpty {
            let online = store.nodes.filter(\.online).count
            let total = store.nodes.count
            let degraded = online < total || store.errorText != nil
            let attrs: [NSAttributedString.Key: Any] = [
                .font: font,
                .foregroundColor: degraded ? NSColor.systemOrange : NSColor.labelColor,
            ]
            b.attributedTitle = NSAttributedString(string: " \(online)/\(total)", attributes: attrs)
            b.contentTintColor = degraded ? .systemOrange : nil
        } else if store.errorText != nil {
            let attrs: [NSAttributedString.Key: Any] = [
                .font: font,
                .foregroundColor: NSColor.systemOrange,
            ]
            b.attributedTitle = NSAttributedString(string: " !", attributes: attrs)
            b.contentTintColor = .systemOrange
        } else {
            b.attributedTitle = NSAttributedString(string: "")
            b.contentTintColor = nil
        }
    }

    @objc func statusItemClicked() {
        guard let item = statusItem else { return }
        item.menu = makeMenu()
        item.button?.performClick(nil)
        item.menu = nil
    }

    /// 移到鼠标所在屏幕的右上角（只更新当前显示器组合）
    func moveToTopRight() {
        guard let s = NSScreen.screens.first(where: { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) })
                ?? NSScreen.main else { return }
        remember(Placement(display: s.displayUUID, fx: 1, fy: 1, t: Date().timeIntervalSince1970))
    }

    func showQuickSetup() {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "面板与密钥设置"
        alert.informativeText = "输入 Komari 面板地址；公开面板可将 API Key 留空。"
        alert.addButton(withTitle: "保存并重载")
        alert.addButton(withTitle: "取消")

        let urlField = NSTextField(frame: NSRect(x: 0, y: 0, width: 280, height: 24))
        urlField.stringValue = store.config.baseURL
        urlField.placeholderString = "https://komari.example.com"

        let keyField = NSSecureTextField(frame: NSRect(x: 0, y: 0, width: 280, height: 24))
        keyField.placeholderString = "API Key（留空则保持不变 / 公开面板）"

        let stack = NSStackView(views: [
            NSTextField(labelWithString: "面板地址："),
            urlField,
            NSTextField(labelWithString: "API Key（写入 macOS 钥匙串）："),
            keyField,
        ])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 6
        stack.frame = NSRect(x: 0, y: 0, width: 280, height: 96)
        alert.accessoryView = stack

        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let rawURL = urlField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !rawURL.isEmpty else { return }

        var cfg = store.config
        cfg.baseURL = rawURL
        if let host = URL(string: rawURL)?.host, !host.isEmpty {
            cfg.keychainAccount = host
        }
        cfg.save()

        let rawKey = keyField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        if !rawKey.isEmpty {
            saveAPIKey(rawKey, service: cfg.keychainService, account: cfg.keychainAccount)
        }
        store.reloadConfig()
        fitWindow()
    }

    func makeMenu() -> NSMenu {
        let m = NSMenu()
        m.addItem(withTitle: "打开 Komari 面板", action: #selector(menuOpen), keyEquivalent: "").target = self
        m.addItem(withTitle: "立即刷新", action: #selector(menuRefresh), keyEquivalent: "").target = self
        m.addItem(.separator())
        m.addItem(withTitle: "移到当前屏幕右上角", action: #selector(menuMoveHere), keyEquivalent: "").target = self
        let lock = m.addItem(withTitle: positionLocked ? "解锁位置（允许拖动）" : "锁定位置",
                             action: #selector(menuToggleLock), keyEquivalent: "")
        lock.target = self
        let isSolid = store.config.cardStyle == "solid"
        let styleItem = m.addItem(withTitle: isSolid ? "切换为毛玻璃背景" : "切换为不透明卡片",
                                  action: #selector(menuToggleCardStyle), keyEquivalent: "")
        styleItem.target = self
        m.addItem(.separator())
        m.addItem(withTitle: "面板与密钥设置…", action: #selector(menuSetup), keyEquivalent: "").target = self
        m.addItem(withTitle: "编辑配置…", action: #selector(menuEditConfig), keyEquivalent: "").target = self
        m.addItem(withTitle: "重新载入配置", action: #selector(menuReload), keyEquivalent: "").target = self
        m.addItem(.separator())
        m.addItem(withTitle: "退出", action: #selector(menuQuit), keyEquivalent: "").target = self
        return m
    }

    @objc func menuOpen() { openPanel() }
    @objc func menuMoveHere() { moveToTopRight() }
    @objc func menuToggleLock() { positionLocked.toggle() }
    @objc func menuToggleCardStyle() {
        var cfg = store.config
        cfg.cardStyle = cfg.cardStyle == "solid" ? "glass" : "solid"
        cfg.save()
        store.reloadConfig()
        fitWindow()
    }
    @objc func menuRefresh() { Task { await store.refresh(forceLatency: true) } }
    @objc func menuSetup() { showQuickSetup() }
    @objc func menuEditConfig() { NSWorkspace.shared.open(WidgetConfig.url) }
    @objc func menuReload() { store.reloadConfig(); fitWindow() }
    @objc func menuQuit() { NSApp.terminate(nil) }
}

extension NSScreen {
    /// 显示器的稳定标识（重新插拔、重启后不变）
    var displayUUID: String {
        if let n = deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber,
           let u = CGDisplayCreateUUIDFromDisplayID(n.uint32Value)?.takeRetainedValue() {
            return CFUUIDCreateString(nil, u) as String
        }
        return localizedName
    }
}

@main
enum KomariWidgetMain {
    @MainActor
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { app.run() }
    }
}
