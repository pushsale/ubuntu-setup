# Ubuntu Setup — Mục lục tài liệu

Bộ công cụ tự viết để tuỳ biến và vận hành máy Ubuntu 26.04 (GNOME 50, Wayland): remote kiểu Windows, HUD theo dõi hệ thống (kèm bản HUD cho Windows và macOS), chụp màn hình có vẽ chú thích.

## Tài liệu

| Thư mục | Phạm vi | Trạng thái | Cập nhật |
|---|---|---|---|
| [remote-shield/](remote-shield/overview.md) | Khi có người remote bằng RDP hoặc RustDesk, màn hình thật trông như đang khóa; người remote vẫn thấy và điều khiển desktop; bấm Ctrl+Alt+Del tại máy để lấy lại máy (sau đó 30 s không nhận remote) | đang chạy | 2026-12-09 |
| [system-hud/](system-hud/overview.md) | Bảng theo dõi CPU/RAM/GPU/ổ đĩa/mạng/nhiệt độ vẽ trên desktop, dưới mọi cửa sổ (tên cũ: Sci-Fi HUD); bố cục các khối giống bản Windows (mỗi khối một vòng đo); cửa sổ cấu hình mở từ biểu tượng trên thanh trên cùng | đang chạy | 2026-11-18 |
| [system-hud-windows/](system-hud-windows/overview.md) | Bản Windows của System HUD (C# .NET Framework 4.8, GDI+): theme Orbital, font Noto nhúng sẵn, mỗi khối một vòng tròn (ổ đĩa và mạng hai vòng), cửa sổ trong suốt dưới mọi cửa sổ, tự chạy khi đăng nhập | đang chạy | 2026-11-18 |
| [system-hud-mac/](system-hud-mac/overview.md) | Bản macOS của System HUD (Swift + WKWebView): chạy nguyên văn `hud.js` / `animator.js` của bản Ubuntu qua lớp giả Cairo/Pango trên Canvas, đủ 5 theme; cảm biến macOS không cần root (nhiệt độ Apple Silicon, quạt); cửa sổ ở tầng hình nền, menu trên thanh menu, tự chạy bằng LaunchAgent | đang chạy | 2026-12-14 |
| [quick-shot/](quick-shot/overview.md) | Phím Print: chọn vùng bằng giao diện GNOME rồi vẽ chữ, mũi tên, khung; Copy hoặc Lưu PNG (thay Flameshot) | đang chạy | 2026-11-17 |
| [initial-setup/](initial-setup/overview.md) | Cài máy Ubuntu mới: script cài một lượt các thứ đơn giản (nhập mật khẩu một lần) + danh sách mục phức tạp để Claude xử lý (remote, mạng, lập trình, chuyển dữ liệu từ máy cũ) + hướng dẫn máy Windows đi cùng; người dùng chỉ dán lệnh cài Claude | đang chạy | 2026-12-07 |

Mỗi thư mục có `overview.md` (cho người không đọc code) và `system.md` (chi tiết kỹ thuật).

## File bổ sung

| File | Mục đích |
|---|---|
| `remote-shield/review-findings.md` | Kết quả review code Remote Shield (#29): 12 vấn đề, mức độ, đề xuất sửa; chờ bàn |
| `initial-setup/README.md`, `initial-setup/CLAUDE.md`, `initial-setup/packages.md`, `initial-setup/install-basic.sh`, `initial-setup/windows.md` (trong mã nguồn) | Trang chuyển tiếp cho Claude / người dùng, quy trình cho Claude, danh sách (Phần A tự động, Phần B Claude xử lý, Phần C máy Windows), script cài một lượt, hướng dẫn máy Windows (chế độ remote, winget) |
| `README.md` (gốc repo, không nằm ở `docs/`) | Chỉ hướng dẫn cài Claude Desktop rồi đưa Claude link `initial-setup/README.md`; sửa khối lệnh cài Claude thì cập nhật cùng lúc |
| `remote-shield/README.md`, `system-hud/README.md`, `system-hud-windows/README.md`, `system-hud-mac/README.md`, `quick-shot/README.md` (trong mã nguồn) | Hướng dẫn cài / dùng / gỡ từng công cụ cho người ngoài (repo public); sửa cách cài thì cập nhật cùng lúc |
| `remote-shield/packaging/README.txt` (trong mã nguồn, không nằm ở `docs/`) | Hướng dẫn cài cho người dùng cuối, được chép vào gói `remote-shield-<phiên bản>.tar.gz` |

## Quan hệ giữa các feature

`initial-setup` cài `remote-shield`, `system-hud`, `quick-shot` bằng `install.sh` của từng feature, và trỏ tới `system-hud-windows` trong `windows.md`; không feature nào phụ thuộc ngược lại. `remote-shield` và `system-hud` độc lập, đều là GNOME Shell extension của cùng user và dùng chung kiểu "file khởi động mỏng" (`extension.js` nạp `core.js?v=<thời gian>`) để cập nhật code không cần đăng xuất. Không gọi lẫn nhau. `quick-shot` là ứng dụng GTK độc lập (không phải extension), không phụ thuộc feature nào.

`system-hud-windows` là bản port của `system-hud` sang Windows: không dùng chung code (JavaScript/Cairo so với C#/GDI+) nhưng giữ cùng theme (màu, font, thang màu nhiệt) và khoá cấu hình; từ 2026-11-18 hai bản cùng bố cục từng khối (vòng tròn cho mọi khối). Đổi giao diện hoặc mặc định cấu hình ở một bản thì cân nhắc sửa bản kia trong cùng commit — bảng ánh xạ file và các khác biệt cố ý nằm trong [system-hud-windows/system.md](system-hud-windows/system.md) (mục "Đồng bộ với bản Ubuntu").

`system-hud-mac` là bản port sang macOS nhưng **dùng chung mã vẽ**: `build.sh` lấy `hud.js` và `animator.js` của `system-hud/` (và font Noto của `system-hud-windows/fonts`) lúc build, chạy qua lớp giả Cairo/Pango trên Canvas. Đổi giao diện bên Ubuntu thì bản Mac có theo khi build lại; `hud.js` gọi thêm hàm Cairo/Pango hoặc `sensors.js` thêm trường mới thì cập nhật `web/cairo-shim.js` / `src/Sensors.swift` — xem [system-hud-mac/system.md](system-hud-mac/system.md) (mục "Đồng bộ với bản Ubuntu").

## Thứ tự đọc cho session mới

1. Memory của project: memory Claude Code của project (nằm ngoài repo, trên máy phát triển: `~/.claude/projects/<thư-mục-project>/memory/`)
2. File này
3. `<feature>/system.md` của phần cần làm (chưa có `project/` vì chưa có kiến trúc dùng chung đáng kể)

## Liên hệ

- Mọi thay đổi do Claude Code thực hiện theo yêu cầu trực tiếp của chủ dự án.
- Repo: `github.com/pushsale/ubuntu-setup` (public, nhánh `main`).
