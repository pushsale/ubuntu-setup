// System HUD cho macOS: cửa sổ trong suốt nằm ngay trên hình nền (dưới mọi cửa sổ, không nhận chuột), hiện
// một WKWebView chạy hud.js của bản Ubuntu qua lớp giả Cairo/Pango (web/cairo-shim.js). Số liệu do Sensors.swift
// lấy theo chu kỳ intervalMs rồi đẩy sang trang web. Biểu tượng trên thanh menu để đổi giao diện, mép, màn hình.

import AppKit
import WebKit

// MARK: - Cấu hình

struct HudConfig: Codable, Equatable {
    var theme = "orbital"         // tactical | terminal | orbital | orbitalLight | card
    var monitor = "primary"       // primary | secondary | số thứ tự màn hình (0, 1, ...)
    var side = "left"             // left | right
    var widthFraction = 0.25
    var gap = 12.0
    var intervalMs = 5000.0
    var animMs = 5000.0
    var fps = 10.0
    var showMenuBarIcon = true
    var hostname = ""             // tên hiện ở tiêu đề; rỗng = tự lấy tên máy, bỏ phần "Mac-mini-cua-"

    init() {}

    // khoá thiếu trong file thì lấy mặc định
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = HudConfig()
        theme = (try? c.decode(String.self, forKey: .theme)) ?? d.theme
        if let s = try? c.decode(String.self, forKey: .monitor) { monitor = s }
        else if let n = try? c.decode(Int.self, forKey: .monitor) { monitor = String(n) }
        side = (try? c.decode(String.self, forKey: .side)) ?? d.side
        widthFraction = (try? c.decode(Double.self, forKey: .widthFraction)) ?? d.widthFraction
        gap = (try? c.decode(Double.self, forKey: .gap)) ?? d.gap
        intervalMs = max(500, (try? c.decode(Double.self, forKey: .intervalMs)) ?? d.intervalMs)
        animMs = max(0, (try? c.decode(Double.self, forKey: .animMs)) ?? d.animMs)
        fps = min(60, max(1, (try? c.decode(Double.self, forKey: .fps)) ?? d.fps))
        showMenuBarIcon = (try? c.decode(Bool.self, forKey: .showMenuBarIcon)) ?? d.showMenuBarIcon
        hostname = (try? c.decode(String.self, forKey: .hostname)) ?? d.hostname
    }
}

let THEMES = ["orbital", "orbitalLight", "card", "tactical", "terminal"]
let supportDir = FileManager.default.homeDirectoryForCurrentUser
    .appendingPathComponent("Library/Application Support/SystemHud", isDirectory: true)
let configURL = supportDir.appendingPathComponent("config.json")
let launchAgentURL = FileManager.default.homeDirectoryForCurrentUser
    .appendingPathComponent("Library/LaunchAgents/local.system-hud.plist")

func loadConfig() -> HudConfig {
    guard let data = try? Data(contentsOf: configURL),
          let cfg = try? JSONDecoder().decode(HudConfig.self, from: data) else { return HudConfig() }
    return cfg
}

func saveConfig(_ cfg: HudConfig) {
    try? FileManager.default.createDirectory(at: supportDir, withIntermediateDirectories: true)
    let enc = JSONEncoder()
    enc.outputFormatting = [.prettyPrinted, .sortedKeys]
    if let data = try? enc.encode(cfg) { try? data.write(to: configURL, options: .atomic) }
}

// MARK: - App

final class HudApp: NSObject, NSApplicationDelegate, WKScriptMessageHandler {
    private var window: NSWindow!
    private var web: WKWebView!
    private var cfg = loadConfig()
    private var cfgMTime: Date?
    private lazy var sensors: Sensors = {
        Sensors.hostOverride = cfg.hostname
        return Sensors()
    }()
    private var sampleTimer: Timer?
    private var watchTimer: Timer?
    private var statusItem: NSStatusItem?
    private var webReady = false

    func applicationDidFinishLaunching(_ note: Notification) {
        if !FileManager.default.fileExists(atPath: configURL.path) { saveConfig(cfg) }
        cfgMTime = mtime()

        let wc = WKWebViewConfiguration()
        wc.userContentController.add(self, name: "ready")
        wc.userContentController.add(self, name: "log")
        web = WKWebView(frame: .zero, configuration: wc)
        web.setValue(false, forKey: "drawsBackground")

        window = NSWindow(contentRect: .zero, styleMask: [.borderless], backing: .buffered, defer: false)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.ignoresMouseEvents = true
        // ngay trên hình nền, dưới biểu tượng desktop và mọi cửa sổ; có mặt ở mọi Space, không bị Mission Control gom
        window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow)))
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
        window.contentView = web
        layout()
        window.orderFrontRegardless()

        if let res = Bundle.main.resourceURL?.appendingPathComponent("web") {
            web.loadFileURL(res.appendingPathComponent("index.html"), allowingReadAccessTo: res)
        }

        NotificationCenter.default.addObserver(self, selector: #selector(screensChanged),
                                               name: NSApplication.didChangeScreenParametersNotification, object: nil)
        // đổi Space / thức dậy: vẽ lại vị trí cho chắc
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(screensChanged),
                                                          name: NSWorkspace.didWakeNotification, object: nil)
        watchTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.checkConfig() }
        updateStatusItem()
        startSampling()
    }

    // MARK: Bố cục

    private func targetScreen() -> NSScreen {
        let screens = NSScreen.screens
        guard let main = screens.first else { return NSScreen.main! }
        switch cfg.monitor {
        case "primary": return main
        case "secondary": return screens.count > 1 ? screens[1] : main
        default:
            if let i = Int(cfg.monitor), i >= 0, i < screens.count { return screens[i] }
            return main
        }
    }

    private func layout() {
        // visibleFrame đã trừ thanh menu và Dock
        let vf = targetScreen().visibleFrame
        let g = cfg.gap
        let w = (vf.width * min(1, max(0.1, cfg.widthFraction))).rounded()
        let x = cfg.side == "right" ? vf.maxX - g - w : vf.minX + g
        window.setFrame(NSRect(x: x, y: vf.minY + g, width: w, height: vf.height - 2 * g), display: true)
    }

    @objc private func screensChanged() {
        layout()
    }

    // MARK: Số liệu

    private func startSampling() {
        sampleTimer?.invalidate()
        sensors.update()
        sendSample()
        sampleTimer = Timer.scheduledTimer(withTimeInterval: cfg.intervalMs / 1000, repeats: true) { [weak self] _ in
            self?.sensors.update()
            self?.sendSample()
        }
        sampleTimer?.tolerance = 0.1
    }

    private func sendSample() {
        guard webReady,
              let data = try? JSONSerialization.data(withJSONObject: sensors.state),
              let json = String(data: data, encoding: .utf8) else { return }
        web.evaluateJavaScript("window.hud && window.hud.push(\(json))")
    }

    private func sendConfig() {
        let c: [String: Any] = ["theme": cfg.theme, "intervalMs": cfg.intervalMs, "animMs": cfg.animMs, "fps": cfg.fps]
        guard let data = try? JSONSerialization.data(withJSONObject: c),
              let json = String(data: data, encoding: .utf8) else { return }
        web.evaluateJavaScript("window.hud && window.hud.config(\(json))")
    }

    func userContentController(_ uc: WKUserContentController, didReceive message: WKScriptMessage) {
        if message.name == "ready" {
            webReady = true
            sendConfig()
            sendSample()
        } else if message.name == "log" {
            NSLog("[system-hud] %@", "\(message.body)")
        }
    }

    // MARK: Theo dõi config.json

    private func mtime() -> Date? {
        (try? FileManager.default.attributesOfItem(atPath: configURL.path))?[.modificationDate] as? Date
    }

    private func checkConfig() {
        let m = mtime()
        guard m != cfgMTime else { return }
        cfgMTime = m
        apply(loadConfig())
    }

    private func apply(_ new: HudConfig) {
        let old = cfg
        cfg = new
        Sensors.hostOverride = new.hostname
        if old.intervalMs != new.intervalMs { startSampling() }
        layout()
        sendConfig()
        updateStatusItem()
    }

    private func change(_ f: (inout HudConfig) -> Void) {
        var c = cfg
        f(&c)
        saveConfig(c)
        cfgMTime = mtime()
        apply(c)
    }

    // MARK: Thanh menu

    private func updateStatusItem() {
        guard cfg.showMenuBarIcon else {
            if let s = statusItem { NSStatusBar.system.removeStatusItem(s) }
            statusItem = nil
            return
        }
        if statusItem == nil {
            statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
            statusItem?.button?.image = NSImage(systemSymbolName: "gauge.with.dots.needle.33percent",
                                                accessibilityDescription: "System HUD")
        }
        statusItem?.menu = buildMenu()
    }

    private func buildMenu() -> NSMenu {
        let menu = NSMenu()
        let themes = NSMenuItem(title: "Theme", action: nil, keyEquivalent: "")
        let tm = NSMenu()
        for t in THEMES {
            let it = NSMenuItem(title: t, action: #selector(pickTheme(_:)), keyEquivalent: "")
            it.target = self
            it.representedObject = t
            it.state = t == cfg.theme ? .on : .off
            tm.addItem(it)
        }
        themes.submenu = tm
        menu.addItem(themes)

        let side = NSMenuItem(title: "Side", action: nil, keyEquivalent: "")
        let sm = NSMenu()
        for s in ["left", "right"] {
            let it = NSMenuItem(title: s == "left" ? "Left" : "Right", action: #selector(pickSide(_:)), keyEquivalent: "")
            it.target = self
            it.representedObject = s
            it.state = s == cfg.side ? .on : .off
            sm.addItem(it)
        }
        side.submenu = sm
        menu.addItem(side)

        if NSScreen.screens.count > 1 {
            let mon = NSMenuItem(title: "Display", action: nil, keyEquivalent: "")
            let mm = NSMenu()
            for (i, s) in NSScreen.screens.enumerated() {
                let it = NSMenuItem(title: "\(i): \(s.localizedName)", action: #selector(pickMonitor(_:)), keyEquivalent: "")
                it.target = self
                it.representedObject = String(i)
                let cur = cfg.monitor == "primary" ? "0" : cfg.monitor == "secondary" ? "1" : cfg.monitor
                it.state = cur == String(i) ? .on : .off
                mm.addItem(it)
            }
            mon.submenu = mm
            menu.addItem(mon)
        }

        menu.addItem(.separator())
        let login = NSMenuItem(title: "Start at Login", action: #selector(toggleLogin(_:)), keyEquivalent: "")
        login.target = self
        login.state = FileManager.default.fileExists(atPath: launchAgentURL.path) ? .on : .off
        menu.addItem(login)
        let open = NSMenuItem(title: "Open config.json", action: #selector(openConfig), keyEquivalent: ",")
        open.target = self
        menu.addItem(open)
        menu.addItem(.separator())
        let quit = NSMenuItem(title: "Quit System HUD", action: #selector(quit), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)
        return menu
    }

    @objc private func pickTheme(_ s: NSMenuItem) { change { $0.theme = s.representedObject as! String } }
    @objc private func pickSide(_ s: NSMenuItem) { change { $0.side = s.representedObject as! String } }
    @objc private func pickMonitor(_ s: NSMenuItem) { change { $0.monitor = s.representedObject as! String } }

    @objc private func openConfig() {
        NSWorkspace.shared.open(configURL)
    }

    /// Bật/tắt tự chạy khi đăng nhập: tạo hoặc xoá LaunchAgent (có hiệu lực từ lần đăng nhập sau)
    @objc private func toggleLogin(_ s: NSMenuItem) {
        let fm = FileManager.default
        if fm.fileExists(atPath: launchAgentURL.path) {
            try? fm.removeItem(at: launchAgentURL)
        } else {
            let plist: [String: Any] = [
                "Label": "local.system-hud",
                "ProgramArguments": [Bundle.main.executablePath ?? ""],
                "RunAtLoad": true,
                // Quit trong menu (thoát bình thường) thì không bật lại; bị lỗi văng thì launchd chạy lại
                "KeepAlive": ["SuccessfulExit": false],
                "LimitLoadToSessionType": "Aqua",
                "ProcessType": "Interactive",
            ]
            try? fm.createDirectory(at: launchAgentURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            if let data = try? PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0) {
                try? data.write(to: launchAgentURL)
            }
        }
        updateStatusItem()
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}

// SystemHud --dump: in một mẫu số liệu (JSON) rồi thoát, để kiểm tra phần đọc cảm biến
if CommandLine.arguments.contains("--dump") {
    let s = Sensors()
    s.update()
    Thread.sleep(forTimeInterval: 1)
    RunLoop.main.run(until: Date().addingTimeInterval(0.3)) // cho kết quả `top` kịp về
    s.update()
    let data = try! JSONSerialization.data(withJSONObject: s.state, options: [.prettyPrinted, .sortedKeys])
    print(String(data: data, encoding: .utf8)!)
    exit(0)
}

let app = NSApplication.shared
let delegate = HudApp()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
