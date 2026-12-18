# System HUD (macOS) — Tổng quan

Bảng thông số hệ thống trong suốt, nằm sát mép trái (hoặc phải) màn hình Mac. HUD hiện ngay trên hình nền, luôn nằm dưới mọi cửa sổ, không nhận chuột và không hiện ở Dock.

## Bài toán giải quyết

| Bài toán | Cách xử lý |
|---|---|
| Muốn nhìn nhanh tải máy Mac (CPU, RAM, GPU, ổ đĩa, mạng, nhiệt độ) mà không mở Activity Monitor | Bảng vẽ thẳng lên hình nền, cập nhật mỗi 5 giây |
| Bản gốc chỉ chạy trên Ubuntu (GNOME Shell extension) | Dùng lại nguyên văn phần vẽ của bản Ubuntu (`hud.js`, `animator.js`) qua một lớp giả Cairo/Pango trên Canvas, chỉ viết mới phần đọc số liệu cho macOS. Đủ 5 giao diện như bản gốc |
| Apple Silicon không có `/proc`, `/sys`, `nvidia-smi` | Đọc qua API của macOS: Mach, IOKit, SystemConfiguration, cảm biến nhiệt IOHID, AppleSMC; không cần root |
| Widget không được che công việc | Cửa sổ ở tầng hình nền, chuột xuyên qua, có mặt ở mọi Space |

## Kiến trúc

```
 Mach (CPU, RAM)  IOKit (GPU, ổ đĩa)  IOHID (nhiệt độ)  AppleSMC (quạt, công suất)  sysctl / SC (mạng)  top
          \               |                  |                     |                      |             /
           +-------------------- Sensors.swift (mỗi intervalMs) --------------------------------------+
                                             |
                               state (JSON, cùng cấu trúc sensors.js)
                                             |
                        WKWebView: main.js -> Animator (animator.js gốc)
                                             |
                  hud.js gốc (drawHud) -> cairo-shim.js (Cairo/Pango trên Canvas 2D)
                                             |
                 NSWindow trong suốt, tầng hình nền, chuột xuyên qua
                                             |
                                    Màn hình người dùng

        config.json (sửa là áp dụng trong 1 giây)      Biểu tượng trên thanh menu
```

## Vai trò từng lớp

| Lớp | Vai trò | Công nghệ |
|---|---|---|
| Sensors | Đọc số liệu phần cứng và hệ điều hành | Swift, Mach, IOKit, IOHIDEventSystem, AppleSMC, sysctl |
| main.js | Nhận số liệu, chạy hiệu ứng chuyển số, gọi drawHud | JavaScript trong WKWebView |
| hud.js / animator.js | Vẽ 5 giao diện, nội suy | Dùng lại nguyên văn từ `system-hud/` |
| cairo-shim.js | Cài lại phần Cairo/Pango mà `hud.js` dùng trên Canvas 2D | JavaScript |
| HudApp (main.swift) | Cửa sổ desktop, vị trí theo màn hình, menu, theo dõi config | AppKit, WebKit |

## Feature cung cấp gì cho từng đối tượng

- **Người dùng máy**: nhìn nhanh tình trạng máy trên hình nền. HUD tự chạy khi đăng nhập. Đổi giao diện, trái/phải, màn hình và bật/tắt tự chạy từ biểu tượng trên thanh menu.
- **IT / vận hành**: `./install.sh` một lệnh, không cần quyền admin, cấu hình bằng `config.json`.
- **Dev**: sửa giao diện ở `system-hud/.../hud.js` thì bản Mac nhận theo khi build lại. `SystemHud --dump` in một mẫu số liệu JSON để kiểm tra cảm biến.

## Tính năng chính theo mốc thời gian

| Ngày | Nội dung |
|---|---|
| 2026-12-14 | Bản đầu: đủ 5 giao diện của bản Ubuntu, số liệu CPU từng nhân, nhiệt độ CPU/GPU/SSD, RAM, swap, GPU, quạt, ổ đĩa (APFS tính đúng dung lượng container), mạng; menu trên thanh menu; LaunchAgent tự chạy khi đăng nhập |

## Tech stack

Swift 5 (AppKit, WebKit, IOKit, SystemConfiguration), JavaScript (Canvas 2D). Build bằng `swiftc` của Xcode Command Line Tools, không cần Xcode hay project file.

## Quy mô hiện tại

- Khoảng 1.400 dòng (Swift, C header, JavaScript, HTML), chưa tính `hud.js` / `animator.js` dùng lại.
- Khi chạy (Mac mini M1, giao diện orbital, 5 giây/mẫu, 10 khung/giây): tổng khoảng 12% một nhân CPU và khoảng 235 MB RAM (app + các tiến trình WebKit).

## Đặc điểm nổi bật

- Không chép lại mã vẽ: một nguồn `hud.js` cho cả Ubuntu và Mac, nên đổi giao diện bên Ubuntu thì Mac có theo.
- Đọc nhiệt độ Apple Silicon và tốc độ quạt không cần root.
- APFS: các volume trong cùng container (`/`, `/System/Volumes/Data`...) chỉ tính dung lượng một lần.

## Giới hạn hiện tại

- **Xung nhịp CPU**: Apple Silicon không cho đọc khi không có root, nên CLOCK hiện `--`.
- **POWER (khối GPU)**: là công suất toàn hệ thống (SMC `PSTR`). macOS không tách riêng công suất GPU. Không có giới hạn công suất (`-- W`).
- **VRAM**: Apple Silicon dùng bộ nhớ hợp nhất, nên tổng là RAM máy và "đã dùng" là phần GPU đang giữ.
- Chỉ build cho kiến trúc của máy đang build (`uname -m`), ký ad-hoc. Chưa có bản ký số để phân phối.
- Mới chạy thử trên Mac mini M1. Mac Intel chưa thử: tên cảm biến nhiệt khác nên nhiệt độ có thể hiện `--`.
- Font Noto nhúng chỉ có các kiểu theme Orbital dùng. Giao diện `tactical` dùng font thay thế gần nhất, `terminal` dùng Menlo.

## Roadmap (tạm dự kiến)

- Đọc xung nhịp CPU / GPU qua IOReport (không cần root, như các app macmon / Stats).
- Thử trên Mac Intel và Mac nhiều màn hình.

## Tài liệu liên quan

- Chi tiết kỹ thuật: [system.md](system.md)
- Mục lục: [../index.md](../index.md)
- Hướng dẫn cài / dùng: [system-hud-mac/README.md](../../system-hud-mac/README.md)
- Bản gốc Ubuntu: [../system-hud/overview.md](../system-hud/overview.md)
