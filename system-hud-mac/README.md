# System HUD cho macOS

Bảng theo dõi CPU, RAM, GPU, ổ đĩa, mạng, nhiệt độ vẽ thẳng lên hình nền macOS, nằm dưới mọi cửa sổ, không nhận chuột. Bản port từ [bản Ubuntu](../system-hud/README.md): phần vẽ (`hud.js`, `animator.js`) dùng lại nguyên văn, chạy trong WebView qua một lớp giả Cairo/Pango trên Canvas. Đủ 5 giao diện: `orbital`, `orbitalLight`, `card`, `tactical`, `terminal`. Không cần quyền admin.

> **In English.** A transparent system monitor (CPU, RAM, GPU, disk, network, temperatures) drawn on the macOS desktop, below all windows. Port of the Ubuntu GNOME extension in `../system-hud`: the drawing code is reused as-is through a Cairo/Pango shim on Canvas 2D inside a WKWebView; sensors are native Swift.

## Yêu cầu

- macOS 13 trở lên. Đã chạy thử trên Mac mini M1, macOS 27.2.
- Xcode Command Line Tools để build: `xcode-select --install`.
- `hud-config.sh` dùng `jq`, có sẵn từ macOS 15. Máy cũ hơn thì sửa thẳng `config.json`.

## Cài đặt

```bash
git clone https://github.com/pushsale/ubuntu-setup.git   # bỏ qua nếu đã clone
cd ubuntu-setup/system-hud-mac
./install.sh            # hoặc ./install.sh orbitalLight
```

Script sẽ build `dist/SystemHud.app`, chép vào `~/Applications/SystemHud.app`, tạo LaunchAgent `~/Library/LaunchAgents/local.system-hud.plist` để tự chạy mỗi lần đăng nhập, rồi bật HUD ngay. Nếu app văng lỗi, launchd tự chạy lại. Thoát bằng menu thì app không tự bật lại.

## Đổi giao diện, vị trí, tốc độ cập nhật

Bấm biểu tượng đồng hồ đo trên thanh menu để: đổi giao diện, đặt trái/phải, chọn màn hình (khi có nhiều màn hình), bật/tắt tự chạy khi đăng nhập, mở `config.json`, thoát. Hoặc dùng lệnh:

```bash
./hud-config.sh                     # xem cấu hình hiện tại
./hud-config.sh theme orbitalLight  # orbital | orbitalLight | card | tactical | terminal
./hud-config.sh side right          # left | right
./hud-config.sh monitor secondary   # primary | secondary | 0 | 1 ...
./hud-config.sh widthFraction 0.3   # rộng 30% màn hình
./hud-config.sh intervalMs 3000     # lấy số liệu 3 giây/lần
./hud-config.sh hostname "MAC MINI" # tên hiện ở tiêu đề (mặc định: tên máy, bỏ phần "Mac-mini-cua-")
./hud-config.sh edit                # mở config.json bằng TextEdit
```

`config.json` nằm ở `~/Library/Application Support/SystemHud/`. Sửa và lưu là HUD áp dụng trong vòng 1 giây.

| Khoá | Giá trị |
|---|---|
| `theme` | `orbital`, `orbitalLight`, `card`, `tactical`, `terminal` |
| `monitor` | `primary`, `secondary` hoặc số thứ tự màn hình |
| `side` | `left` hoặc `right` |
| `widthFraction` | Bề rộng theo tỉ lệ màn hình (0.25 = 25%) |
| `gap` | Khoảng cách tới mép màn hình, thanh menu và Dock (px) |
| `intervalMs` | Chu kỳ lấy số liệu (ms, tối thiểu 500) |
| `animMs` | Thời gian hiệu ứng chuyển số (ms); `0` là tắt |
| `fps` | Số khung/giây khi chạy hiệu ứng |
| `showMenuBarIcon` | `false` thì ẩn biểu tượng trên thanh menu |
| `hostname` | Tên hiện ở tiêu đề; để trống là tự lấy |

## Số liệu lấy từ đâu

| Mục | Nguồn trên macOS | Ghi chú |
|---|---|---|
| CPU | `host_processor_info` (từng nhân), `getloadavg`, `top` (số tiến trình / luồng) | Apple Silicon không cho đọc xung nhịp khi không có root, nên CLOCK hiện `--` |
| Nhiệt độ CPU / GPU / SSD | IOHIDEventSystem (cảm biến `pACC`/`eACC`, `GPU MTR`, `NAND CH0`) | Lấy giá trị cao nhất của mỗi nhóm |
| RAM | `host_statistics64`, `vm.swapusage` | "Used" tính như Activity Monitor: App + Wired + Compressed |
| GPU | IOAccelerator `PerformanceStatistics` | VRAM là phần bộ nhớ hợp nhất GPU đang dùng / tổng RAM. POWER là công suất toàn máy (SMC `PSTR`), vì macOS không tách riêng công suất GPU. FAN là % tốc độ quạt so với tối đa (SMC) |
| Ổ đĩa | `getfsstat` + IOBlockStorageDriver `Statistics` | APFS: các volume trong một container chỉ tính dung lượng một lần |
| Mạng | Card mặc định theo SystemConfiguration, bộ đếm 64 bit qua `NET_RT_IFLIST2` | Tốc độ link với Wi-Fi là tốc độ kết nối hiện tại |

## Cấu trúc

- `src/main.swift`: app chỉ nằm trên thanh menu (không hiện ở Dock). Cửa sổ trong suốt ở tầng hình nền, đọc `config.json`, quản lý menu.
- `src/Sensors.swift`: đọc số liệu, trả về đúng cấu trúc `state` như `sensors.js` bản Ubuntu.
- `src/Bridge.h`: khai báo hàm IOHIDEventSystem (riêng tư, không có header công khai) và struct AppleSMC.
- `web/cairo-shim.js`: các hàm Cairo/Pango mà `hud.js` dùng, cài lại trên Canvas 2D.
- `web/main.js`: vòng vẽ và hiệu ứng, như `_onSample()` trong `core.js`.
- `build.sh`: gộp `hud.js` và `animator.js` của `../system-hud` thành `hud.bundle.js`, dùng font Noto của `../system-hud-windows/fonts`, rồi build và ký ad-hoc.

Sửa phần vẽ ở `../system-hud/system-hud@ubuntu-assistant/hud.js`, sau đó chạy lại `./install.sh` thì bản Mac nhận thay đổi theo.

Kiểm tra phần đọc số liệu mà không cần mở HUD:

```bash
~/Applications/SystemHud.app/Contents/MacOS/SystemHud --dump
```

## Gỡ

```bash
launchctl bootout gui/$(id -u)/local.system-hud
rm -rf ~/Applications/SystemHud.app ~/Library/LaunchAgents/local.system-hud.plist "$HOME/Library/Application Support/SystemHud"
```

Giấy phép: [MIT](../LICENSE). Font Noto thuộc The Noto Project Authors, giấy phép [SIL Open Font License 1.1](../system-hud-windows/fonts/OFL.txt).
