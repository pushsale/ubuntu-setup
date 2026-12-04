# Máy Windows đi cùng

Máy Windows dùng để remote sang máy Ubuntu (ở nhà vào máy công ty, hoặc ngược lại) và chạy System HUD bản Windows. Trang này liệt kê thứ cần cài trên Windows, các chế độ remote và khi nào dùng chế độ nào.

Phía máy Ubuntu phải làm xong trước: Remote Shield + Desktop Sharing, Remote Login, thiết lập RustDesk, tự đăng nhập (nếu dùng RustDesk), ZeroTier join mạng. Xem Phần B2 và B4 trong [packages.md](packages.md).

Không ghi mật khẩu, Network ID, IP, ID RustDesk, địa chỉ máy chủ riêng vào repo (repo public).

## Dành cho Claude trên Windows

Người dùng đưa link trang này cho Claude trên máy Windows. Làm theo bảng "Cài trên Windows" từ trên xuống: chạy lệnh "Kiểm tra" (PowerShell) trước, đã có thì bỏ qua; chưa có thì chạy lệnh "Cài" trong PowerShell của người dùng (winget có thể hỏi quyền admin, người dùng tự bấm). Network ID, mật khẩu RustDesk, tài khoản RDP: hỏi người dùng hoặc để họ tự nhập, không ghi vào file nào. Cuối cùng báo bảng kết quả và cách kết nối theo bảng "Chế độ remote".

## Chế độ remote vào máy Ubuntu

| Chế độ | Dùng khi | Trên Windows | Màn hình thật tại máy Ubuntu |
|---|---|---|---|
| **RDP Desktop Sharing** (vào phiên đang mở) | Máy Ubuntu đang đăng nhập; hai máy cùng mạng LAN hoặc cùng mạng ZeroTier | Remote Desktop Connection (`mstsc`) tới `<IP-Ubuntu>:3390` nếu máy Ubuntu đã bật Remote Login, `<IP-Ubuntu>:3389` nếu chưa. Đăng nhập bằng **tài khoản RDP của Desktop Sharing** (đặt lúc chạy `install.sh --rdp`), không phải mật khẩu Ubuntu | Trông như đang khoá, bàn phím / chuột tại máy bị chặn. Người tại máy bấm **Ctrl+Alt+Del**: ngắt remote, máy khoá, hiện ô mật khẩu |
| **RDP Remote Login** (máy chưa đăng nhập) | Máy Ubuntu vừa bật / vừa đăng xuất, chưa ai đăng nhập (không bật tự đăng nhập, hoặc đã đăng xuất) | `mstsc` tới `<IP-Ubuntu>:3389`, nhập **tài khoản RDP của Remote Login**, rồi đăng nhập Ubuntu ở màn hình đăng nhập hiện ra | Không đổi, vẫn là màn hình đăng nhập. Phiên remote là phiên riêng, chạy không cần màn hình thật |
| **RustDesk** | Không cùng mạng, đi qua Internet; hoặc muốn dùng một app cho cả Windows lẫn Ubuntu | App RustDesk: nhập **ID** của máy Ubuntu và **mật khẩu cố định**. Trong mạng ZeroTier có thể nhập thẳng IP ZeroTier nếu máy Ubuntu bật Settings → Security → Enable direct IP access | Như RDP Desktop Sharing (Remote Shield 2.1 che cả RustDesk). Ctrl+Alt+Del tại máy đóng hẳn kết nối RustDesk |

Chọn chế độ:

1. Cùng mạng (LAN hoặc ZeroTier) và máy Ubuntu đang đăng nhập: **RDP Desktop Sharing**.
2. Máy Ubuntu vừa khởi động lại hoặc đã đăng xuất: **RDP Remote Login** (cổng 3389). RustDesk chỉ vào được nếu máy Ubuntu bật tự đăng nhập, và chỉ ngay sau khi khởi động; đăng xuất rồi thì RustDesk thấy màn đen.
3. Ở ngoài, không có ZeroTier: **RustDesk**.

Lưu ý chung:

- RDP của GNOME chỉ gửi màn hình chính. Cửa sổ ở màn phụ được dồn sang màn chính trong lúc remote, ngắt thì trả về chỗ cũ.
- Đang có phiên Remote Login thì không đăng nhập tại máy song song được (GNOME không cho một user hai phiên cùng lúc).
- Xem cổng thực tế trên máy Ubuntu: `grdctl status` (Desktop Sharing) và `sudo grdctl --system status` (Remote Login).

## Cài trên Windows

Lệnh chạy trong PowerShell. `winget` có sẵn trên Windows 10 1809+ / Windows 11.

| Tên | Mục đích | Cài | Kiểm tra | Ghi chú |
|---|---|---|---|---|
| remote-desktop-connection | RDP sang máy Ubuntu | Có sẵn trong Windows (`mstsc`) | `Get-Command mstsc` | Lưu kết nối: Show Options → Save As (file `.rdp`, không lưu mật khẩu vào repo) |
| rustdesk | Remote qua Internet (hai chiều) | `winget install --id RustDesk.RustDesk -e` | `winget list --id RustDesk.RustDesk -e` | Máy Ubuntu dùng máy chủ ID / relay riêng thì Windows cũng vào Settings → Network nhập **cùng** địa chỉ và key (người dùng tự nhập). Muốn remote ngược vào Windows: đặt mật khẩu cố định ở Settings → Security |
| zerotier | Chung mạng ảo với máy Ubuntu: RDP thẳng bằng IP ZeroTier, không mở cổng router | `winget install --id ZeroTier.ZeroTierOne -e`, rồi icon ZeroTier ở khay → **Join New Network** → nhập Network ID (người dùng cung cấp). Người quản trị mạng duyệt máy (tick Auth) trên trang quản lý ZeroTier | `Get-NetAdapter \| Where-Object InterfaceDescription -like '*ZeroTier*'` có IP trong mạng ZeroTier | Chậm, chập chờn: trên máy Ubuntu chạy `sudo zerotier-cli peers`, thấy `RELAY` là hai máy chưa nối thẳng (thường do NAT đối xứng ở router công ty). Cách sửa: chuyển tiếp **UDP 9993** ở router một trong hai bên tới máy đó, và cho phép UDP 9993 vào ZeroTier trong Windows Firewall |
| system-hud-windows | Bảng theo dõi CPU / RAM / GPU / ổ đĩa / mạng trên desktop Windows, tự chạy khi đăng nhập | `winget install --id Git.Git -e` và `winget install --id Microsoft.DotNet.SDK.10 -e`; mở PowerShell mới: `git clone https://github.com/pushsale/ubuntu-setup.git`, `cd ubuntu-setup\system-hud-windows`, `.\build.cmd`, chép `dist\SystemHud.exe` tới thư mục người dùng muốn (vd `%LOCALAPPDATA%\SystemHud`) rồi chạy | `Get-ItemProperty HKCU:\Software\Microsoft\Windows\CurrentVersion\Run -Name SystemHud` | Lần chạy đầu tự đăng ký chạy cùng Windows. Chuột phải icon ở khay: tối / sáng, trái / phải, màn chính / phụ, bật / tắt khởi động cùng Windows, mở `config.json`. Nhiệt độ CPU, ổ đĩa: chạy LibreHardwareMonitor (Remote Web Server cổng 8085). Chi tiết: [system-hud-windows/README.md](../system-hud-windows/README.md) |

## Remote ngược từ Ubuntu sang Windows

| Cách | Cần trên Windows | Trên Ubuntu |
|---|---|---|
| RDP | Windows bản **Pro / Enterprise**: Settings → System → Remote Desktop → bật. Bản Home không nhận RDP | Remmina (Phần A), giao thức RDP, địa chỉ IP LAN hoặc IP ZeroTier của Windows |
| RustDesk | RustDesk đã đặt mật khẩu cố định (bảng trên). Dùng được cả bản Home | App RustDesk (Phần A), nhập ID máy Windows |
