# System HUD (macOS) — Chi tiết kỹ thuật

## Tổng quan

App AppKit chỉ nằm trên thanh menu (`LSUIElement`, `.accessory`): một `NSWindow` không viền, trong suốt, ở tầng hình nền (`CGWindowLevelForKey(.desktopWindow)`), chuột xuyên qua, có mặt ở mọi Space. Trong cửa sổ là một `WKWebView` nền trong suốt chạy **nguyên văn** `hud.js` và `animator.js` của bản Ubuntu. Lớp `web/cairo-shim.js` cài lại các hàm Cairo / Pango / PangoCairo mà `hud.js` dùng trên Canvas 2D. Cứ `intervalMs`, `Sensors.swift` đọc số liệu thành một object cùng cấu trúc `state` của `sensors.js` rồi đẩy sang trang qua `evaluateJavaScript("hud.push(...)")`. `main.js` chạy `Animator` và gọi `drawHud` theo `fps`, giống `_onSample()` trong `core.js`.

Mã nguồn nằm ở `system-hud-mac/`; mọi đường dẫn trong file này tính từ thư mục đó. Tương ứng giữa các file:

| Ubuntu | macOS |
|---|---|
| `sensors.js` (/proc, /sys, nvidia-smi) | `src/Sensors.swift` (+ `src/Bridge.h`) |
| `animator.js` | dùng lại nguyên văn (gộp vào `hud.bundle.js` lúc build) |
| `hud.js` | dùng lại nguyên văn, chạy qua `web/cairo-shim.js` |
| `core.js` (St.DrawingArea trong background group, timer, theo dõi config) | `src/main.swift` (`HudApp`) + `web/main.js` |
| `config.json` + `hud-config.sh` | `~/Library/Application Support/SystemHud/config.json` + `hud-config.sh` + menu trên thanh menu |
| `install.sh` (gnome-extensions) | `install.sh` (build, chép vào `~/Applications`, LaunchAgent) |

### Tech stack

- Swift 5 mode (biên dịch bằng Swift 6.x của Command Line Tools), target macOS 13, chỉ kiến trúc của máy build.
- Framework: AppKit, WebKit, IOKit, SystemConfiguration. Hàm riêng (không có header công khai): `IOHIDEventSystemClient*`, `IOHIDServiceClient*`, `IOHIDEventGetFloatValue` (khai báo trong `src/Bridge.h`, link qua IOKit).
- Không dùng Xcode project hay Swift Package: `build.sh` gọi thẳng `swiftc`.
- Font: Noto lấy từ `../system-hud-windows/fonts` lúc build, nạp bằng `@font-face`.

### Cách chạy

```bash
cd system-hud-mac
./build.sh                                    # -> dist/SystemHud.app
./dist/SystemHud.app/Contents/MacOS/SystemHud # chạy thử (tắt bản đã cài trước, xem dưới)
./dist/SystemHud.app/Contents/MacOS/SystemHud --dump   # in một mẫu số liệu JSON rồi thoát
./install.sh [theme]                          # cài vào ~/Applications + LaunchAgent + chạy

# tắt / bật bản đã cài
launchctl bootout gui/$(id -u)/local.system-hud
launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/local.system-hud.plist

# log lỗi vẽ trong trang (gửi qua message handler "log")
log show --predicate 'process == "SystemHud"' --last 10m | grep system-hud
```

## Kiến trúc + pipeline

```
Timer intervalMs (main thread)
  └─ Sensors.update()
       ├─ Thermal.read()          IOHIDEventSystem, PrimaryUsagePage 0xff00 / Usage 5
       ├─ readCpu                 host_processor_info (delta tick từng nhân), getloadavg
       ├─ readMem                 host_statistics64(HOST_VM_INFO64), vm.swapusage
       ├─ findDisks (mỗi 10 mẫu)  getfsstat -> IOMedia -> lần lên IOBlockStorageDriver
       ├─ readProcCount (mỗi 10)  /usr/bin/top -l 1 -n 0 (bất đồng bộ)
       ├─ readDisks               IOBlockStorageDriver "Statistics"
       ├─ readNet                 SCDynamicStore PrimaryInterface, sysctl NET_RT_IFLIST2
       └─ readGpu                 IOAccelerator "PerformanceStatistics", SMC F0Ac / PSTR
  └─ JSONSerialization -> web.evaluateJavaScript("window.hud.push(json)")

web/main.js
  push(state): state.historySeconds = 60 × intervalMs / 1000; Animator.push; vẽ ngay
  setInterval(1000/fps) khi Animator.running: Animator.frame -> drawHud(cr, canvas.width, canvas.height, state, theme)
```

`drawHud` nhận kích thước pixel thật (CSS px × devicePixelRatio) và tự co giãn theo bề rộng thiết kế 480, nên màn Retina nét mà không cần `scale` thêm. Bộ đệm nền (`bgCache` trong `hud.js`) là `Cairo.ImageSurface` của shim, tức một canvas ẩn.

## Luồng chi tiết

### Cửa sổ — `HudApp.applicationDidFinishLaunching`, `layout()` (main.swift)

- `styleMask .borderless`, `isOpaque = false`, `backgroundColor = .clear`, `ignoresMouseEvents = true`, `hasShadow = false`.
- `level = CGWindowLevelForKey(.desktopWindow)`: trên hình nền, dưới icon desktop và mọi cửa sổ. `collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]`: có ở mọi Space, Mission Control không gom.
- Vị trí: `visibleFrame` của màn hình được chọn (đã trừ thanh menu và Dock), rộng `widthFraction`, cách mép `gap`. Gọi lại khi `didChangeScreenParametersNotification` và khi máy thức dậy.
- WebView: `setValue(false, forKey: "drawsBackground")` để trong suốt. Trang báo `ready` (message handler) sau khi font nạp xong. Trước đó Swift không đẩy số liệu.

### Cấu hình — `HudConfig`, `checkConfig()`

- Đọc `config.json` bằng `Codable` với `init(from:)` tự viết: khoá thiếu hoặc sai kiểu lấy mặc định, `monitor` nhận cả chuỗi lẫn số.
- Mỗi 1 giây so `modificationDate`; đổi thì `apply()`: đổi `intervalMs` thì tạo lại timer, luôn `layout()` + gửi `hud.config({theme, intervalMs, animMs, fps})`.
- Menu trên thanh menu ghi thẳng vào `config.json` (`change { ... }`), nên menu, `hud-config.sh` và sửa tay đi chung một đường.

### Số liệu — `Sensors`

| Trường `state` | Nguồn | Ghi chú |
|---|---|---|
| `sys.hostname` | `SCDynamicStoreCopyLocalHostName`, rút gọn bằng `shortHost` | Bỏ phần chung chung phía trước ("Mac-mini-cua-", "MacBook-Pro-of-"), tối đa 14 ký tự; `hostname` trong config để đặt tay |
| `sys.os`, `sys.kernel`, `sys.uptime` | `operatingSystemVersion`, `uname().release`, `kern.boottime` | |
| `cpu.usage`, `cpu.perCore`, `cpu.history` | `host_processor_info(PROCESSOR_CPU_LOAD_INFO)` | Delta tick; trừ bằng `&-` vì bộ đếm 32 bit có thể quay vòng |
| `cpu.temp` | Max cảm biến `pACC*`, `eACC*`, `PMU tdie*` | Lọc giá trị ngoài 0–150 (M1 có `PMU tdev4/5` trả −21) |
| `cpu.freq`, `cpu.freqMax` | `null` | Xem Common Pitfalls |
| `cpu.load` | `getloadavg` | |
| `cpu.procs`, `cpu.threadCount` | Dòng `Processes: N total, ... M threads` của `top` | `top` có setuid root nên đếm được luồng của mọi tiến trình; `proc_pidinfo` thì không |
| `mem.used` | (internal − purgeable + wired + compressor) × page | Như "Memory Used" của Activity Monitor |
| `mem.cached` | (external + purgeable) × page | Như "Cached Files" |
| `gpu.util`, `gpu.memUsed` | IOAccelerator `Device Utilization %`, `In use system memory` | |
| `gpu.memTotal` | `hw.memsize` | Bộ nhớ hợp nhất |
| `gpu.temp` | Max cảm biến `GPU*` | |
| `gpu.fan` | SMC `F0Ac / F0Mx × 100` | |
| `gpu.power` | SMC `PSTR` | Công suất toàn hệ thống |
| `disks[]` | `getfsstat` (chỉ `MNT_LOCAL`, nguồn `/dev/disk*`) | Gom theo ổ vật lý; APFS tính dung lượng một lần mỗi container (`diskN`); mount `MNT_DONTBROWSE` vẫn tính dung lượng nhưng không ghi tên |
| `disks[].readRate/writeRate/active` | `Statistics` của IOBlockStorageDriver | `active` = Δ(Total Time Read + Write) / Δt, kẹp 0–100 |
| `disks[0].temp`, `disk.temp` | Cảm biến `NAND*` | Chỉ ổ đầu (ổ chứa `/`) |
| `disk` | Bản sao của ổ chứa `/` + `readHist` / `writeHist` | Một số theme vẫn dùng `s.disk` |
| `net.*` | `State:/Network/Global/IPv4` → `PrimaryInterface`; `NET_RT_IFLIST2` → `if_data64` | `getifaddrs` chỉ có bộ đếm 32 bit nên không dùng cho byte; `linkSpeed = ifi_baudrate / 8` |

### Lớp giả Cairo / Pango — `web/cairo-shim.js`

Chỉ cài những gì `hud.js` gọi (liệt kê bằng `grep -oE "\bcr\.[a-zA-Z_]+" hud.js`). Khác biệt Cairo ↔ Canvas cần nhớ:

- Cairo `fill` / `stroke` / `clip` **xoá path**, Canvas thì không: shim gọi `beginPath()` sau đó. `fillPreserve` / `strokePreserve` thì giữ.
- `newSubPath`: cung tròn kế tiếp không được nối từ điểm hiện tại. Shim giữ cờ `_noPoint`, gặp cờ thì `moveTo` tới điểm đầu cung.
- `arc` của Cairo: góc cuối nhỏ hơn góc đầu thì cộng 2π cho tới khi lớn hơn.
- `setOperator(CLEAR) + paint()` → `clearRect` với transform đơn vị.
- `setSourceSurface(surf, x, y) + paint()` → `drawImage(surf.canvas, x, y)`.
- `PangoCairo.layout_path` (chữ thành path, dùng cho viền phát sáng): Canvas không đưa chữ vào path được, nên shim ghi nhớ chữ rồi vẽ bằng `strokeText` / `fillText` ở lần `stroke` / `fill` kế tiếp.
- Tên font kiểu Pango (`"Noto Sans Mono Condensed Medium 12px"`) → font CSS: đọc cỡ (px, hoặc pt × 96/72), độ đậm từ chữ (Light / Medium / Semi-Bold / Bold...), họ font: `Mono` → `HudMonoCond`, `Condensed` → `HudSansSemiCond`, `DejaVu Sans Mono` → Menlo, còn lại `HudSans`.
- Letter spacing (`Pango.attr_letter_spacing_new`): vẽ từng ký tự, mỗi ký tự cách thêm `spacing`, nửa khoảng ở đầu, giống cách Pango chia.
- `get_pixel_size` = [bề rộng, `fontBoundingBoxAscent + Descent`]; `get_baseline` = ascent × `Pango.SCALE`.

### Build — `build.sh`

1. `hud.bundle.js`: với `animator.js` và `hud.js` của `../system-hud/system-hud@ubuntu-assistant`, xoá dòng `import ... from`, bỏ chữ `export ` đầu khai báo, bọc mỗi file trong một IIFE rồi gán tên cần dùng vào `window.HudLib`. Lý do: WKWebView nạp file:// không chạy được ES module (CORS, origin `null`), và hai file có tên trùng nhau (`clone`, `lerp`...).
2. Chép `web/*` và 5 font Noto (+ `OFL.txt`).
3. Viết `Info.plist` (`LSUIElement`, `local.system-hud`).
4. `swiftc -O -import-objc-header src/Bridge.h src/Sensors.swift src/main.swift ...`.
5. `codesign --sign -` (ad-hoc).

## Data model

`state` giống hệt `sensors.js` (xem [../system-hud/system.md](../system-hud/system.md)); các trường không có trên Mac là `null` (`cpu.freq`, `cpu.freqMax`, `gpu.powerLimit`, `gpu.clock`). `HISTORY = 60` phải khớp `hud.js`.

## Settings — `config.json`

| Khoá | Mặc định | Ý nghĩa |
|---|---|---|
| `theme` | `orbital` | `orbital`, `orbitalLight`, `card`, `tactical`, `terminal` |
| `monitor` | `primary` | `primary`, `secondary` hoặc chỉ số trong `NSScreen.screens` |
| `side` | `left` | `left` / `right` (icon desktop macOS mặc định ở bên phải) |
| `widthFraction` | `0.25` | Kẹp 0.1–1 |
| `gap` | `12` | px tới mép `visibleFrame` |
| `intervalMs` | `5000` | Tối thiểu 500 |
| `animMs` | `5000` | 0 = tắt hiệu ứng |
| `fps` | `10` | 1–60 |
| `showMenuBarIcon` | `true` | |
| `hostname` | `""` | Tên ở tiêu đề; rỗng = tự lấy |

## UI

- Biểu tượng `gauge.with.dots.needle.33percent` trên thanh menu: Theme, Side, Display (khi có nhiều màn hình), Start at Login, Open config.json, Quit.
- "Start at Login" tạo / xoá `~/Library/LaunchAgents/local.system-hud.plist` (có hiệu lực từ lần đăng nhập sau). LaunchAgent: `RunAtLoad`, `KeepAlive.SuccessfulExit = false` (Quit bình thường thì không bật lại, văng lỗi thì launchd chạy lại), `LimitLoadToSessionType = Aqua`.

## Lịch sử tính năng

| Ngày | Nội dung |
|---|---|
| 2026-12-14 | Bản đầu (Mac mini M1, macOS 27.2): đủ 5 theme qua `hud.js` gốc, cảm biến macOS, menu thanh menu, LaunchAgent, `--dump` |

## Cấu trúc thư mục

```
system-hud-mac/
├── README.md          hướng dẫn cài / dùng / gỡ
├── build.sh           build dist/SystemHud.app
├── install.sh         build + cài + LaunchAgent + chạy
├── hud-config.sh      xem / sửa config.json (cần jq, có sẵn từ macOS 15)
├── src/
│   ├── Bridge.h       hàm IOHIDEventSystem riêng + struct AppleSMC
│   ├── Sensors.swift  đọc số liệu -> state
│   └── main.swift     HudApp: cửa sổ, WebView, config, menu, --dump
└── web/
    ├── index.html     canvas + @font-face
    ├── cairo-shim.js  Cairo / Pango / PangoCairo trên Canvas 2D
    └── main.js        vòng vẽ + Animator
```

## Quy ước phát triển

- Comment tiếng Việt, giải thích vì sao, như bản Ubuntu.
- **Không sửa `hud.js` / `animator.js` để chiều bản Mac.** Thiếu hàm Cairo / Pango thì thêm vào shim; khác biệt số liệu thì xử lý trong `Sensors.swift` (vd rút gọn hostname).
- Thêm trường vào `state` thì thêm cả bên `sensors.js` nếu `hud.js` cần dùng.
- Đổi phần vẽ ở bản Ubuntu thì chạy lại `./install.sh` trên Mac và chụp cả 5 theme để kiểm tra.

## Workflow xử lý issue

1. Số liệu sai: `SystemHud --dump | jq`, đối chiếu Activity Monitor, `df`, `top`, `ioreg -r -c IOAccelerator`.
2. Vẽ sai: xem log `system-hud` (lỗi JS được gửi qua handler `log`); kiểm tra hàm Cairo nào trong `hud.js` chưa có trong shim.
3. Kiểm tra giao diện: `./hud-config.sh theme <tên>` rồi `screencapture -x -R x,y,w,h out.png` (cần quyền Screen Recording cho tiến trình chạy lệnh).
4. Sửa xong: ghi Common Pitfalls nếu là bẫy mới, cập nhật lịch sử tính năng.

## Onboarding checklist cho session mới

1. Đọc: memory của project → [../index.md](../index.md) → file này → [../system-hud/system.md](../system-hud/system.md) (phần vẽ).
2. Code path cheatsheet:

| Cần làm | File |
|---|---|
| Thêm / sửa số liệu | `src/Sensors.swift` |
| Hàm IOKit riêng, struct SMC | `src/Bridge.h` |
| Vị trí, tầng cửa sổ, menu, khoá cấu hình | `src/main.swift` |
| Hàm Cairo / Pango còn thiếu, font | `web/cairo-shim.js`, `web/index.html` |
| Hiệu ứng, fps | `web/main.js` |
| Giao diện, toạ độ, màu | `../system-hud/system-hud@ubuntu-assistant/hud.js` (dùng chung) |

3. Cần Xcode Command Line Tools (`xcode-select --install`).

## Đồng bộ với bản Ubuntu

Phần vẽ dùng chung nên tự đồng bộ khi build lại. Cần để ý:

- `hud.js` gọi thêm hàm Cairo / Pango mới → thêm vào shim (nếu thiếu, lỗi `... is not a function` hiện trong log `system-hud`).
- `sensors.js` thêm trường mới → thêm vào `Sensors.swift`, nếu không thì `hud.js` gặp `undefined`.
- `HISTORY` đổi → sửa `HISTORY` trong `Sensors.swift` và `web/main.js`.
- Khác biệt cố ý: không có cửa sổ cấu hình GTK (dùng menu thanh menu + `config.json`); thêm khoá `hostname`; `showIndicator` của Ubuntu tương ứng `showMenuBarIcon`.

## Architectural Decisions & Rationale

| Quyết định | Lý do |
|---|---|
| Chạy `hud.js` gốc trong WKWebView qua shim, thay vì viết lại phần vẽ bằng Core Graphics như bản Windows (GDI+) | `hud.js` dùng một tập Cairo nhỏ (khoảng 25 hàm) ánh xạ gần 1:1 sang Canvas 2D; một nguồn vẽ cho hai nền tảng, có ngay cả 5 theme (bản Windows chỉ port được 2) |
| Swift cho phần cảm biến, không làm bằng shell / JXA | Tải từng nhân (`host_processor_info`), nhiệt độ IOHID, SMC không gọi được từ shell khi không có root; JXA gọi hàm C kiểu Carbon / IOKit bị crash |
| Gộp module thành script thường lúc build | WKWebView không nạp ES module từ file:// |
| `CGWindowLevelForKey(.desktopWindow)` | Tương đương background group của GNOME: trên hình nền, dưới mọi cửa sổ, không cần hook z-order như Windows |
| LaunchAgent thay vì `SMAppService` | Chạy được với app ký ad-hoc, không cần Developer ID; `install.sh` và menu cùng dùng một file plist |
| `top` cho số luồng | `proc_pidinfo` không đọc được tiến trình của root khi không có quyền; `top` có setuid |
| `NET_RT_IFLIST2` thay vì `getifaddrs` | `if_data` của `getifaddrs` là 32 bit, quay vòng sau 4 GB |

## Common Pitfalls

- **Xung nhịp CPU trên Apple Silicon**: `hw.cpufrequency` không tồn tại, `powermetrics` cần root. Hiện để `null` (`--`). Muốn có thì đọc residency P-state qua IOReport (libIOReport, riêng tư).
- **Dung lượng ổ bị cộng gấp 4 lần** (bản đầu, ra 980 GB cho ổ 256 GB): các volume APFS cùng container có `f_blocks` bằng nhau nhưng `f_bfree` khác nhau nên khoá `blocks-bfree` không gộp được. Nay gộp theo container `diskN` lấy từ tên BSD, dùng `f_bavail` như df / Finder.
- **`Bridge.h` không có `CF_IMPLICIT_BRIDGING_ENABLED`**: Swift nhập hàm trả CF là `Unmanaged<...>`, phải `takeRetainedValue` thủ công. Khai báo các kiểu IOHID là `CFTypeRef` và bọc bridging để Swift tự quản lý theo quy tắc Create / Copy.
- **`statfs` vừa là hàm vừa là struct** trong Swift: `[statfs](repeating: statfs(), ...)` lỗi. Dùng `UnsafeMutablePointer<statfs>.allocate`.
- **Tên máy dài đè lên đồng hồ** ở theme orbital (tiêu đề chữ 36px chứa khoảng 14 ký tự): macOS đặt tên kiểu `Mac-mini-cua-<user>`. Rút gọn trong `Sensors.shortHost`, không sửa `hud.js`.
- **`screencapture` báo "could not create image from display"**: tiến trình chạy lệnh chưa có quyền Screen Recording (System Settings → Privacy & Security → Screen & System Audio Recording).
- **Mẫu đầu CPU / tốc độ bằng 0**: cần hai lần đọc; `--dump` đọc hai lần cách 1 giây.

## Memory files & external resources

- Code: `system-hud-mac/` (repo `github.com/pushsale/ubuntu-setup`)
- Bản Ubuntu: `system-hud/`, tài liệu [../system-hud/system.md](../system-hud/system.md); bản Windows: [../system-hud-windows/system.md](../system-hud-windows/system.md)
- Memory: memory Claude Code của project trên máy phát triển (`~/.claude/projects/<thư-mục-project>/memory/`), nằm ngoài repo
