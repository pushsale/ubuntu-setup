# Danh sách cài đặt khi chuyển sang Ubuntu

Chia làm hai phần:

- **Phần A: tự động.** Mọi thứ chỉ cần chạy lệnh là xong, gom trong [install-basic.sh](install-basic.sh): chạy một lần, nhập mật khẩu một lần, không hỏi gì thêm. Chạy lại nhiều lần được, mục đã có thì bỏ qua.
- **Phần B: Claude xử lý.** Những thứ cần hỏi người dùng, cần nhập tài khoản, cần khởi động lại hoặc tuỳ máy. Claude làm theo [CLAUDE.md](CLAUDE.md).

Không ghi mật khẩu, token, license key, IP hay thông tin cá nhân vào đây (repo public).

## Phần A. Tự động (install-basic.sh)

Bảng dưới chỉ để xem script làm gì; muốn thêm / bớt thì sửa script (danh sách `APT_PKGS`, vòng lặp snap) rồi cập nhật bảng. Thứ tự đúng như script chạy.

| Tên | Mục đích | Cách làm | Ghi chú |
|---|---|---|---|
| mang | Có Internet, phân giải tên miền, HTTPS ra ngoài | Chỉ kiểm tra: ping `1.1.1.1`, tra `github.com`, tải `https://github.com` | **Lỗi thì script dừng ngay**, không cài gì |
| card-man-hinh | Card đồ hoạ có driver | Chỉ kiểm tra: NVIDIA cần `nvidia-smi` chạy được; Intel / AMD cần có "Kernel driver in use" | NVIDIA thiếu driver → `CẦN XỬ LÝ`, Claude làm ở Phần B |
| super-s-tim-kiem | Windows + S mở tìm kiếm app | gsettings: `toggle-quick-settings` = `[]`, `toggle-overview` = `['<Super>s']` | Ghi giá trị cũ vào bảng tổng kết. Cài đặt nhanh (Wi-Fi, âm lượng) không còn phím tắt, vẫn bấm được ở góc phải thanh trên |
| terminal-copy-paste | Trong Terminal: Ctrl+C copy, Ctrl+V paste, **Ctrl+Shift+C dừng lệnh** | gsettings Ptyxis: `copy-clipboard` = `<ctrl>c`, `paste-clipboard` = `<ctrl>v` | Ctrl+Shift+C tự thành phím dừng lệnh. Máy dùng GNOME Terminal (Ubuntu cũ) → `CẦN XỬ LÝ`, Claude hướng dẫn đổi trong Preferences → Shortcuts |
| git, gcc, gnome-remote-desktop | Nền cho Remote Shield | apt | |
| remmina, remmina-plugin-rdp | Kết nối RDP / VNC / SSH tới máy khác (như Remote Desktop Connection) | apt | |
| ibus-bamboo | Bộ gõ tiếng Việt (Telex / VNI) | PPA `bamboo-engine/ibus-bamboo` rồi apt | Nguồn ngoài kho Ubuntu, đã duyệt |
| wl-clipboard | Copy / paste từ dòng lệnh (`wl-copy`), Quick Shot cần | apt | |
| zerotier-one | Mạng riêng ảo ZeroTier, nối máy này với máy Windows / máy khác qua Internet | Kho apt chính thức `download.zerotier.com/debian/<codename>`, khoá kiểm đúng fingerprint `74A5E9C458E1A431F1DA57A71657198823E52A61` | Nguồn ngoài, đã duyệt. Chỉ cài; join mạng ở Phần B5. Ubuntu mới quá mà ZeroTier chưa có bản thì `kho-zerotier` = `LỖI` |
| nguon-nhap-bamboo | Thêm "Vietnamese (Bamboo)" vào danh sách bộ gõ, chuyển bằng Super+Space | gsettings `input-sources`: giữ danh sách cũ, thêm `('ibus', 'Bamboo')` ở cuối | Dùng đầy đủ sau khi đăng xuất / đăng nhập lại |
| google-chrome | Trình duyệt Chrome | `.deb` chính thức từ `dl.google.com` (tự thêm kho apt của Google để cập nhật) | Chỉ x86_64. Đăng nhập Google: người dùng tự làm |
| rustdesk | Điều khiển máy từ xa qua Internet (như TeamViewer / UltraViewer) | `.deb` bản mới nhất từ GitHub `rustdesk/rustdesk` (đúng tên `rustdesk-<bản>-x86_64.deb` hoặc `-aarch64.deb`) | Không tự cập nhật qua apt. Mật khẩu truy cập cố định, máy chủ ID / relay riêng: Phần B2 |
| vscode | Soạn code (VS Code) | `.deb` chính thức `code.visualstudio.com/sha/download?build=stable&os=linux-deb-x64` (arm64: `linux-deb-arm64`); trả lời trước debconf `code/add-microsoft-repo` = `true` để gói tự thêm kho apt `packages.microsoft.com/repos/code` | Nguồn ngoài, đã duyệt; cập nhật cùng `apt upgrade` |
| vscode-claude-code | Extension Claude Code trong VS Code | `code --install-extension anthropic.claude-code` (chạy bằng user) | Đăng nhập Claude trong extension: người dùng tự làm |
| onlyoffice-desktopeditors | Mở / sửa Word, Excel, PowerPoint | snap | |
| notepadnext | Thay Notepad++ (Notepad++ không có bản Linux) | snap `--classic` | |
| dbeaver-ce | Kết nối, truy vấn SQL Server / MySQL / PostgreSQL (thay SSMS) | snap `--classic` | Lần kết nối đầu bấm Download driver. SQL Server tự ký chứng chỉ: tick "Trust Server Certificate" |
| system-hud | Bảng theo dõi CPU / RAM / GPU / ổ đĩa / mạng trên desktop, tự chạy khi đăng nhập | `system-hud/install.sh` trong repo (bằng user) | Chỉ GNOME có trong `shell-version` của extension (hiện là 50), khác thì `BỎ QUA`. Hiện sau khi đăng nhập lại. Chọn màn hình, theme: `system-hud/hud-config.sh` hoặc biểu tượng trên thanh trên cùng |
| quick-shot | Phím Print: chụp vùng, vẽ chữ / mũi tên / khung (thay Flameshot) | `quick-shot/install.sh` trong repo (bằng user), sau `wl-clipboard` | Đổi phím: Print = Quick Shot, Ctrl+Print = giao diện chụp gốc GNOME (giá trị cũ ghi vào tổng kết) |

Kết quả mỗi mục trong bảng tổng kết: `OK`, `ĐÃ CÓ`, `ĐÃ CÀI`, `CHƯA CÓ` (chế độ `--check`), `BỎ QUA` (không hợp máy / không có phiên desktop), `CẦN XỬ LÝ` (Claude làm tiếp), `LỖI`.

## Phần B. Claude xử lý

Làm sau khi `install-basic.sh` chạy xong. Mỗi nhóm một bảng, làm từ trên xuống. Cách đọc cột: mục "Cách đọc `packages.md`" trong `CLAUDE.md`. Trong bảng, `\|` là dấu `|`.

### Mẫu (Claude bỏ qua khối này)

| Tên | Mục đích | Cài | Kiểm tra | Yêu cầu | Ghi chú | Trạng thái |
|---|---|---|---|---|---|---|
| ví dụ-apt | Mô tả ngắn | `apt: ten-goi` | `dpkg -s ten-goi` | | | cài |
| ví dụ-thiết-lập | | `gsettings: <schema> <key> <giá trị>` | `[ "$(gsettings get <schema> <key>)" = "<giá trị>" ]` | | | cài |

### B0. Claude (người dùng tự cài trước, Claude chỉ kiểm tra)

| Tên | Mục đích | Cài | Kiểm tra | Yêu cầu | Ghi chú | Trạng thái |
|---|---|---|---|---|---|---|
| claude-desktop | App Claude (Chat, Claude Code) | Khối lệnh ở [README.md gốc](../README.md) | `dpkg -s claude-desktop` | Ubuntu 22.04+, x86_64/arm64 | Không tự cài lại; thiếu thì báo người dùng | cài |
| kho-claude-desktop | Nhận bản cập nhật Claude qua apt | Như trên | `grep -q downloads.claude.ai/claude-desktop /etc/apt/sources.list.d/claude-desktop.list` | | | cài |

### B1. Driver card màn hình

| Tên | Mục đích | Cài | Kiểm tra | Yêu cầu | Ghi chú | Trạng thái |
|---|---|---|---|---|---|---|
| driver-nvidia | Driver độc quyền NVIDIA (cần cho Wayland ổn định, HUD đọc GPU) | `sudo ubuntu-drivers install` trong terminal của người dùng, rồi khởi động lại | `nvidia-smi >/dev/null 2>&1` | Card NVIDIA, và `install-basic.sh` báo `card-man-hinh` = `CẦN XỬ LÝ` | **hỏi trước**. Máy bật Secure Boot: Ubuntu hỏi đặt mật khẩu MOK, người dùng tự nhập và xác nhận ở màn hình xanh khi khởi động lại. Sau đó kiểm tra `echo $XDG_SESSION_TYPE` = `wayland` | cài |

### B2. Remote (Remote Shield, Desktop Sharing, Remote Control)

| Tên | Mục đích | Cài | Kiểm tra | Yêu cầu | Ghi chú | Trạng thái |
|---|---|---|---|---|---|---|
| remote-shield + desktop-sharing + remote-control | Cài Remote Shield (màn hình thật như đang khóa khi có người remote bằng RDP hoặc RustDesk; người tại máy bấm Ctrl+Alt+Del để lấy lại máy), bật **Desktop Sharing** (remote vào phiên đang đăng nhập) và **Remote Control** (người remote được điều khiển, không chỉ xem) | `repo: remote-shield/install.sh --rdp` (chạy trong terminal của người dùng). Desktop Sharing đã bật sẵn (`grdctl status` có `Status: enabled`) thì chạy `install.sh` không `--rdp` để giữ tài khoản RDP đang có | `[ -f ~/.local/lib/remote-shield/shield-shim.so ] && grdctl status \| grep -q 'Status: enabled' && grdctl status \| grep -q 'View-only: no'` | GNOME 50, Wayland; đã có git, gcc, gnome-remote-desktop (Phần A) | Script hỏi tên đăng nhập / mật khẩu RDP: người dùng tự nhập. Sau khi cài: **đăng xuất / đăng nhập lại** (shim chỉ nạp vào gnome-shell lúc đăng nhập), rồi `shieldctl status` (dòng `input_remote_names` khác 0 là bản có RustDesk) và `shieldctl test 10`. Cập nhật bản mới: `git pull` rồi chạy lại `install.sh`; `config.json` đã cài được giữ, khoá mới tự lấy mặc định. Đang có phiên remote (kể cả khi người dùng đang điều khiển máy bằng RustDesk để cài) thì `install.sh` không nạp lại extension, và shim lúc nào cũng chỉ nạp khi đăng nhập: bản mới có hiệu lực sau lần đăng nhập sau. Đang remote bằng RustDesk thì đừng đăng xuất (mất kết nối, màn đen): khởi động lại máy nếu có tự đăng nhập, hoặc vào bằng RDP Remote Login. Bật tường lửa thì `sudo ufw allow 3389:3390/tcp` | cài |
| remote-login | Remote vào khi máy chưa đăng nhập (màn hình đăng nhập) | `repo: remote-shield/install.sh --remote-login` | `systemctl is-enabled gnome-remote-desktop.service >/dev/null 2>&1 && L=$(journalctl _SYSTEMD_INVOCATION_ID=$(systemctl show -p InvocationID --value gnome-remote-desktop.service) -q --no-pager) && grep -q 'RDP server started' <<<"$L" && ! grep -q 'Credentials are not set' <<<"$L"` | | **hỏi trước**. Cần mật khẩu sudo và tài khoản RDP riêng: người dùng tự nhập. Bật thì Desktop Sharing chuyển sang cổng 3390. Dịch vụ chạy mà chưa đặt tài khoản thì từ chối mọi kết nối, log ghi "Credentials are not set" (lệnh kiểm tra chỉ xem log từ lần dịch vụ khởi động gần nhất; `install.sh --remote-login` khởi động lại dịch vụ sau khi đặt tài khoản). Dòng log đó chỉ có khi đã có người thử kết nối, và đọc log cần user thuộc nhóm `adm`: chắc chắn nhất là người dùng chạy `sudo grdctl --system status`, dòng Username / Password không được trống. Không dùng `ss -ltn` để kiểm cổng 3389: kết quả lúc có lúc không. Dòng log "Init TPM credentials failed ... using GKeyFile as fallback" ở mỗi lệnh `grdctl --system` là bình thường trên máy không có TPM dùng được: tài khoản lưu trong file | cài |
| rustdesk-thiet-lap | RustDesk nhận kết nối khi không có ai ngồi máy (như UltraViewer để sẵn) | Người dùng tự làm trong app RustDesk: Settings → Security → đặt **mật khẩu cố định**; dùng máy chủ ID / relay riêng thì Settings → Network → nhập địa chỉ và key. Claude chỉ kiểm tra dịch vụ và nhắc | `systemctl is-enabled rustdesk >/dev/null 2>&1 && systemctl is-active rustdesk >/dev/null 2>&1` | `rustdesk` ở Phần A | Không ghi mật khẩu, địa chỉ máy chủ, key vào repo. Remote Shield 2.1 tự che phiên RustDesk, không cần cấu hình thêm | cài |
| tu-dang-nhap | Máy tự đăng nhập sau khi khởi động, để RustDesk vào được ngay sau khi bật / khởi động lại máy (RustDesk không điều khiển được màn hình đăng nhập GDM trên Wayland) | Trong terminal của người dùng: `sudo sed -i -E "s/^#?\s*AutomaticLoginEnable\s*=.*/AutomaticLoginEnable = true/; s/^#?\s*AutomaticLogin\s*=.*/AutomaticLogin = $USER/" /etc/gdm3/custom.conf` (file không có hai dòng này thì thêm dưới `[daemon]`), rồi khởi động lại để thử | `grep -qiE '^\s*AutomaticLoginEnable\s*=\s*true' /etc/gdm3/custom.conf && grep -qE "^\s*AutomaticLogin\s*=\s*$USER\s*$" /etc/gdm3/custom.conf` | GDM (Ubuntu Desktop) | **hỏi trước**, nói rõ đánh đổi: (1) bật máy lên ai ngồi trước máy cũng vào thẳng desktop, Remote Shield chỉ che khi đang có phiên remote; (2) keyring không được mở khoá khi tự đăng nhập, Chrome / app lưu mật khẩu sẽ hỏi mật khẩu keyring; (3) chỉ có tác dụng lúc khởi động: đăng xuất thì RustDesk thấy màn đen, phải vào bằng RDP Remote Login (cổng 3389) hoặc khởi động lại. Không muốn tự đăng nhập thì dùng Remote Login để vào sau khi khởi động | cài |

### B3. Văn phòng bổ sung

| Tên | Mục đích | Cài | Kiểm tra | Yêu cầu | Ghi chú | Trạng thái |
|---|---|---|---|---|---|---|
| libreoffice | Bộ văn phòng bổ sung khi OnlyOffice chưa đủ (macro, file ODF, Base / Draw) | `apt: libreoffice libreoffice-l10n-vi` | `dpkg -s libreoffice-writer` | | **hỏi trước**: chỉ cài khi người dùng nói OnlyOffice chưa đủ. Ubuntu Desktop bản đầy đủ có thể đã có sẵn: kiểm tra trước | cài |
| font-windows | Font Arial, Times New Roman, Verdana... để file Word / Excel từ Windows hiển thị đúng | Người dùng đồng ý điều khoản font của Microsoft, rồi trong terminal của người dùng: `echo ttf-mscorefonts-installer msttcorefonts/accepted-mscorefonts-eula select true \| sudo debconf-set-selections && sudo apt-get install -y ttf-mscorefonts-installer` | `dpkg -s ttf-mscorefonts-installer >/dev/null 2>&1 && fc-list \| grep -qi arial` | Kho `multiverse` (Ubuntu Desktop bật sẵn) | **hỏi trước**: phải chấp nhận điều khoản (EULA) của Microsoft, Claude không tự đồng ý thay. Gói tải font từ SourceForge lúc cài | cài |

### B4. Mạng: ZeroTier, SSH, VPN

| Tên | Mục đích | Cài | Kiểm tra | Yêu cầu | Ghi chú | Trạng thái |
|---|---|---|---|---|---|---|
| zerotier-join | Vào mạng ZeroTier chung với máy Windows / máy cũ (remote và chép dữ liệu không cần mở cổng router) | Hỏi người dùng **Network ID** (16 ký tự), rồi trong terminal của người dùng: `sudo zerotier-cli join <network-id>`. Người quản trị mạng duyệt máy mới (tick Auth) trên trang quản lý ZeroTier | `ip -4 -br addr \| grep -qE '^zt'` | `zerotier-one` ở Phần A | **hỏi trước**. Không ghi Network ID, IP ZeroTier vào repo. Máy mới có node ID khác máy cũ: phải duyệt lại. Kiểm tra đường đi: `sudo zerotier-cli peers` (DIRECT tốt, RELAY chậm do NAT đối xứng: mở / chuyển tiếp UDP 9993 ở router hoặc Windows Firewall phía bên kia) | cài |
| openssh-server | SSH vào máy (chép dữ liệu bằng rsync / scp, sửa máy từ xa) | `apt: openssh-server` | `dpkg -s openssh-server >/dev/null 2>&1` | | **hỏi trước**: mở cổng 22, cho đăng nhập bằng mật khẩu Ubuntu. Máy cũ cũng cần có để máy mới kéo dữ liệu về (B6) | cài |
| openvpn-ket-noi | Kết nối VPN công ty (vào mạng nội bộ, máy chủ SQL...) | Người dùng đưa file `.ovpn`. `nmcli connection import type openvpn file <file.ovpn>`, rồi `nmcli connection modify <tên> ipv4.never-default yes` (VPN chỉ mang mạng nội bộ, không giành đường Internet). Tài khoản / mật khẩu VPN: người dùng tự nhập ở Settings → Network → VPN | `nmcli -t -f TYPE connection show \| grep -qx vpn` | Gói `network-manager-openvpn-gnome` (Ubuntu Desktop có sẵn; thiếu thì `apt`) | **hỏi trước**. Không chép file `.ovpn` vào repo. Thiếu `never-default` thì mọi traffic, kể cả ZeroTier và RustDesk, đi qua VPN và chập chờn. File `.ovpn` xuất bằng `nmcli connection export` có thể thiếu dòng `auth`: đối chiếu `nmcli -g vpn.data connection show <tên>` với máy cũ, thiếu thì `nmcli connection modify <tên> +vpn.data auth=<giá trị máy cũ>` (triệu chứng: hết giờ chờ, không có phản hồi TLS) | cài |

### B5. Lập trình (chỉ máy chạy dự án)

| Tên | Mục đích | Cài | Kiểm tra | Yêu cầu | Ghi chú | Trạng thái |
|---|---|---|---|---|---|---|
| nodejs-22 | Node.js 22 cho dự án và công cụ dòng lệnh | Tải `node-v22.*-linux-x64.tar.xz` (arm64: `-linux-arm64`) từ `https://nodejs.org/dist/latest-v22.x/`, đối chiếu SHA-256 với `SHASUMS256.txt` cùng thư mục, giải nén vào `~/.local/lib/nodejs/`, tạo symlink `node`, `npm`, `npx`, `corepack` vào `~/.local/bin`. Dịch vụ gọi `/usr/bin/node` thì thêm `apt: nodejs npm` | `~/.local/bin/node --version 2>/dev/null \| grep -q '^v22\.'` | | **hỏi trước**: chỉ cài khi người dùng chạy dự án Node trên máy này. Không cần sudo | cài |
| dotnet-sdk-10 | .NET SDK 10 cho dự án C# / ASP.NET | Script chính thức `https://dot.net/v1/dotnet-install.sh` (đọc trước khi chạy): `bash dotnet-install.sh --channel 10.0 --install-dir ~/.dotnet`. Thêm `export DOTNET_ROOT=$HOME/.dotnet` và `PATH=$PATH:$HOME/.dotnet` vào `~/.bashrc` nếu người dùng muốn gõ `dotnet` trực tiếp | `~/.dotnet/dotnet --list-sdks 2>/dev/null \| grep -q '^10\.'` | | **hỏi trước**. Không cần sudo. Build System HUD bản Windows cũng dùng được SDK này | cài |

Cơ sở dữ liệu và dịch vụ riêng của từng dự án (vd PostgreSQL chạy dưới user, dịch vụ web nội bộ) không nằm trong danh sách này: làm theo tài liệu của dự án đó sau khi đã chuyển mã nguồn (B6).

### B6. Chuyển dữ liệu từ máy cũ

Làm sau B4 (máy cũ và máy mới thấy nhau qua ZeroTier hoặc mạng LAN, máy cũ có `openssh-server`). Lệnh chung, chạy trên máy mới: `rsync -aHAX --info=progress2 <user>@<ip-máy-cũ>:<đường-dẫn>/ <đường-dẫn>/`. Người dùng chọn mục nào cần chuyển.

| Tên | Mục đích | Cài | Kiểm tra | Yêu cầu | Ghi chú | Trạng thái |
|---|---|---|---|---|---|---|
| du-lieu-lam-viec | Thư mục làm việc, mã nguồn dự án | rsync thư mục người dùng chỉ định (thường `~/works`, `~/Documents`, `~/Desktop`) | Người dùng xác nhận thư mục đã đủ | B4 | **hỏi trước**: hỏi danh sách thư mục. Giữ cùng tên user Ubuntu với máy cũ thì đường dẫn tuyệt đối trong cấu hình dự án không phải sửa | cài |
| ssh-git | Khoá SSH và cấu hình git (đẩy code lên GitHub / GitLab như máy cũ) | rsync `~/.ssh/` gồm khoá, `config`, `known_hosts` (rồi `chmod 700 ~/.ssh && chmod 600 ~/.ssh/id_* ~/.ssh/config`), chép `~/.gitconfig` nếu máy cũ có (tên / email git có thể đặt riêng trong từng repo, đi theo thư mục dự án) | `ls ~/.ssh/id_* >/dev/null 2>&1` | B4 | **hỏi trước**. Không chép đè `authorized_keys` đang có ở máy mới (gộp lại nếu cần). Thử: `ssh -T git@github.com` | cài |
| claude-cau-hinh | Cài đặt, lệnh tắt, bộ nhớ dự án của Claude Code | rsync `~/.claude/` trừ `.credentials.json`, `sessions/`, `session-env/`, `shell-snapshots/`, `file-history/`, `cache/` | `[ -f ~/.claude/CLAUDE.md ]` (hướng dẫn chung người dùng tự viết; `settings.json` không dùng được vì Claude tự tạo trên máy mới). Máy cũ không có `CLAUDE.md` riêng: người dùng xác nhận | B4 | **hỏi trước**. Đăng nhập Claude lại trên máy mới, không chép token. Bộ nhớ dự án gắn với đường dẫn thư mục dự án: giữ cùng đường dẫn thì Claude nhớ tiếp | cài |
| ket-noi-da-luu | Danh sách kết nối Remmina, DBeaver | Remmina: `~/.local/share/remmina/` và `~/.config/remmina/`. DBeaver (snap): `~/snap/dbeaver-ce/current/.local/share/DBeaverData/`. Chép khi app đang đóng | `ls ~/.local/share/remmina/*.remmina >/dev/null 2>&1` | B4; app đã cài ở Phần A | **hỏi trước**. Mật khẩu Remmina lưu trong keyring của máy cũ: phải nhập lại. RustDesk: **không** chép `~/.config/rustdesk/` (chép là nhân bản ID RustDesk của máy cũ), đặt lại trong app (B2) | cài |
| dich-vu-user | Dịch vụ, lịch chạy tự viết (systemd của user) | Chép các file `.service` / `.timer` người dùng chọn vào `~/.config/systemd/user/`, kiểm đường dẫn trong file tồn tại trên máy mới (node, dotnet, thư mục dự án), rồi `systemctl --user daemon-reload && systemctl --user enable --now <tên>`. Cần chạy cả khi chưa đăng nhập: `sudo loginctl enable-linger $USER` | `ls ~/.config/systemd/user/*.service >/dev/null 2>&1` | B5, `du-lieu-lam-viec` | **hỏi trước** từng dịch vụ. Dịch vụ kết nối máy chủ nội bộ cần VPN (B4) | cài |

### B7. Người dùng bổ sung

_Chưa có. Thứ chỉ cần một lệnh cài, không hỏi gì: thêm vào `install-basic.sh` (Phần A). Thứ phức tạp: thêm dòng vào đây._

| Tên | Mục đích | Cài | Kiểm tra | Yêu cầu | Ghi chú | Trạng thái |
|---|---|---|---|---|---|---|

## Phần C. Máy Windows đi cùng

Những gì cài trên máy Windows để remote sang máy Ubuntu này (RDP, RustDesk, ZeroTier), các chế độ remote và khi nào dùng chế độ nào, System HUD bản Windows: xem [windows.md](windows.md).
