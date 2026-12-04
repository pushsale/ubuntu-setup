#!/usr/bin/env bash
# Cài một lượt mọi thứ đơn giản trong danh sách Initial Setup (không cần hỏi gì thêm).
# Chỉ hỏi mật khẩu sudo một lần ở đầu. Chạy lại nhiều lần được: mục đã có thì bỏ qua.
#
#   ./install-basic.sh           kiểm tra và cài
#   ./install-basic.sh --check   chỉ kiểm tra, không cài gì, không cần sudo
#
# Những thứ phức tạp (driver NVIDIA, Remote Shield, Remote Login, tự đăng nhập, ZeroTier join mạng, SSH,
# OpenVPN, font Windows, Node.js / .NET, chuyển dữ liệu từ máy cũ) KHÔNG nằm ở đây:
# Claude xử lý theo initial-setup/packages.md.
# Log: ~/.cache/initial-setup/install-basic.log. Kết thúc in bảng tổng kết giữa hai dòng "=== TỔNG KẾT ===".
set -uo pipefail

CHECK_ONLY=0
[ "${1:-}" = "--check" ] && CHECK_ONLY=1
case "${1:-}" in ""|--check) ;; -h|--help) sed -n '2,10p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;; *) echo "Không hiểu tuỳ chọn '$1'"; exit 2 ;; esac

[ "$(id -u)" -ne 0 ] || { echo "Chạy bằng user thường (không dùng sudo); script tự hỏi mật khẩu khi cần."; exit 2; }

LOG_DIR="$HOME/.cache/initial-setup"
LOG="$LOG_DIR/install-basic.log"
mkdir -p "$LOG_DIR"
exec > >(tee -a "$LOG") 2>&1
echo; echo "##### $(date '+%F %T') install-basic.sh ${1:-} #####"

ARCH=$(dpkg --print-architecture)          # amd64 / arm64
RESULTS=()                                 # "tên|kết quả|ghi chú"
FAILED=0
note() { RESULTS+=("$1|$2|${3:-}"); [ "$2" = "LỖI" ] && FAILED=1; return 0; }
summary() {
    printf '\n=== TỔNG KẾT ===\n'
    { echo "MỤC|KẾT QUẢ|GHI CHÚ"; printf '%s\n' "${RESULTS[@]}"; } | column -t -s'|'
    printf '=== TỔNG KẾT ===\n'
}
step() { echo; echo "== $*"; }
have_session() { [ -n "${DBUS_SESSION_BUS_ADDRESS:-}" ] && command -v gsettings >/dev/null; }

# ---------- 1. mạng (tiên quyết) ----------
step "Kiểm tra mạng"
if ping -c1 -W3 1.1.1.1 >/dev/null 2>&1 && getent hosts github.com >/dev/null && \
   curl -fsS --max-time 10 -o /dev/null https://github.com; then
    echo "Mạng OK"; note mang "OK"
else
    echo "Không có Internet hoặc không phân giải được tên miền. Dừng."
    note mang "LỖI" "kiểm tra cáp / Wi-Fi / DNS"
    summary
    exit 1
fi

# ---------- 2. card màn hình (chỉ báo, cài driver để Claude hỏi người dùng) ----------
step "Kiểm tra card màn hình"
GPU=$(lspci | grep -iE 'vga|3d' | sed 's/^[^:]*: //' | head -2 | paste -sd ';' -)
echo "Card: ${GPU:-không thấy}"
if lspci | grep -iE 'vga|3d' | grep -qi nvidia; then
    if nvidia-smi >/dev/null 2>&1; then note card-man-hinh "OK" "NVIDIA, driver độc quyền đang chạy"
    else note card-man-hinh "CẦN XỬ LÝ" "NVIDIA chưa có driver độc quyền: Claude hỏi trước rồi cài"; fi
elif lspci -k | grep -A3 -iE 'vga|3d' | grep -q 'Kernel driver in use'; then
    note card-man-hinh "OK" "$(lspci -k | grep -A3 -iE 'vga|3d' | awk -F': ' '/Kernel driver in use/{print $2; exit}')"
else
    note card-man-hinh "CẦN XỬ LÝ" "không thấy driver đang chạy"
fi
[ "${XDG_SESSION_TYPE:-}" = "wayland" ] || echo "Lưu ý: phiên hiện tại là '${XDG_SESSION_TYPE:-?}', không phải Wayland."

# ---------- sudo một lần ----------
if [ "$CHECK_ONLY" = 0 ]; then
    step "Xin quyền sudo (nhập mật khẩu đăng nhập Ubuntu, gõ không hiện ký tự)"
    if ! sudo -v; then
        echo "Không có quyền sudo (nhập sai mật khẩu, hết giờ chờ nhập, hoặc user không có quyền sudo). Dừng, chưa cài gì."
        note sudo "LỖI" "chạy lại script và nhập mật khẩu ngay khi được hỏi"
        summary
        exit 1
    fi
    ( while kill -0 $$ 2>/dev/null; do sudo -n true 2>/dev/null; sleep 50; done ) &
fi

# ---------- 3. phím tắt kiểu Windows ----------
step "Phím tắt kiểu Windows"
if ! have_session; then
    note phim-tat "BỎ QUA" "không có phiên desktop (chạy script trong Terminal của máy)"
else
    if [ "$(gsettings get org.gnome.shell.keybindings toggle-overview)" = "['<Super>s']" ]; then
        note super-s-tim-kiem "ĐÃ CÓ"
    elif [ "$CHECK_ONLY" = 1 ]; then note super-s-tim-kiem "CHƯA CÓ"
    else
        old="$(gsettings get org.gnome.shell.keybindings toggle-quick-settings) / $(gsettings get org.gnome.shell.keybindings toggle-overview)"
        gsettings set org.gnome.shell.keybindings toggle-quick-settings "[]" && \
        gsettings set org.gnome.shell.keybindings toggle-overview "['<Super>s']" && \
            note super-s-tim-kiem "ĐÃ CÀI" "cũ: $old" || note super-s-tim-kiem "LỖI"
    fi
    if gsettings list-schemas | grep -qx org.gnome.Ptyxis.Shortcuts; then
        if [ "$(gsettings get org.gnome.Ptyxis.Shortcuts copy-clipboard)" = "'<ctrl>c'" ] && \
           [ "$(gsettings get org.gnome.Ptyxis.Shortcuts paste-clipboard)" = "'<ctrl>v'" ]; then
            note terminal-copy-paste "ĐÃ CÓ"
        elif [ "$CHECK_ONLY" = 1 ]; then note terminal-copy-paste "CHƯA CÓ"
        else
            gsettings set org.gnome.Ptyxis.Shortcuts copy-clipboard "'<ctrl>c'" && \
            gsettings set org.gnome.Ptyxis.Shortcuts paste-clipboard "'<ctrl>v'" && \
                note terminal-copy-paste "ĐÃ CÀI" "Ctrl+C copy, Ctrl+V paste, Ctrl+Shift+C dừng lệnh" || note terminal-copy-paste "LỖI"
        fi
    else
        note terminal-copy-paste "CẦN XỬ LÝ" "không có Ptyxis (Ubuntu cũ dùng GNOME Terminal): đổi trong Preferences → Shortcuts"
    fi
fi

# ---------- 4. gói apt ----------
step "Gói apt"
apt_has() { dpkg -s "$1" >/dev/null 2>&1; }
if [ "$CHECK_ONLY" = 0 ]; then
    # PPA bộ gõ tiếng Việt (nguồn đã duyệt: bamboo-engine/ibus-bamboo)
    if ! apt_has ibus-bamboo && ! grep -rqs "bamboo-engine/ibus-bamboo" /etc/apt/sources.list.d/; then
        sudo add-apt-repository -y ppa:bamboo-engine/ibus-bamboo || note ppa-ibus-bamboo "LỖI" "không thêm được PPA"
    fi
    # Kho apt chính thức của ZeroTier (nguồn đã duyệt: download.zerotier.com), khoá kiểm đúng fingerprint
    ZT_FPR=74A5E9C458E1A431F1DA57A71657198823E52A61
    ZT_LIST=/etc/apt/sources.list.d/zerotier.list
    if ! apt_has zerotier-one && [ ! -f "$ZT_LIST" ]; then
        codename=$(. /etc/os-release && echo "${VERSION_CODENAME:-}")
        zt_key=$(mktemp)
        if curl -fsSL --max-time 30 -o "$zt_key" 'https://download.zerotier.com/contact%40zerotier.com.gpg' && \
           gpg --show-keys --with-colons "$zt_key" 2>/dev/null | grep -q "^fpr:::::::::$ZT_FPR:" && \
           curl -fsS --max-time 20 -o /dev/null "https://download.zerotier.com/debian/$codename/dists/$codename/Release"; then
            sudo install -d -m 0755 /etc/apt/keyrings && \
            gpg --dearmor < "$zt_key" | sudo tee /etc/apt/keyrings/zerotier.gpg >/dev/null && \
            echo "deb [signed-by=/etc/apt/keyrings/zerotier.gpg] https://download.zerotier.com/debian/$codename $codename main" | \
                sudo tee "$ZT_LIST" >/dev/null || note kho-zerotier "LỖI" "không ghi được kho apt"
        else
            note kho-zerotier "LỖI" "không tải được khoá, khoá sai fingerprint, hoặc ZeroTier chưa có bản cho '$codename'"
        fi
        rm -f "$zt_key"
    fi
    sudo apt-get update || echo "Cảnh báo: apt-get update có lỗi (xem log phía trên)."
fi
APT_PKGS=(git gcc gnome-remote-desktop remmina remmina-plugin-rdp ibus-bamboo wl-clipboard zerotier-one)
for p in "${APT_PKGS[@]}"; do
    if apt_has "$p"; then note "$p" "ĐÃ CÓ"
    elif [ "$CHECK_ONLY" = 1 ]; then note "$p" "CHƯA CÓ"
    elif sudo DEBIAN_FRONTEND=noninteractive apt-get install -y "$p"; then note "$p" "ĐÃ CÀI"
    else note "$p" "LỖI" "apt-get install thất bại"; fi
done

# ---------- 5. bộ gõ Bamboo trong danh sách bộ gõ ----------
step "Thêm bộ gõ Bamboo"
if ! have_session; then note nguon-nhap-bamboo "BỎ QUA" "không có phiên desktop"
else
    cur=$(gsettings get org.gnome.desktop.input-sources sources)
    if grep -q "'ibus', 'Bamboo'" <<<"$cur"; then note nguon-nhap-bamboo "ĐÃ CÓ"
    elif [ "$CHECK_ONLY" = 1 ]; then note nguon-nhap-bamboo "CHƯA CÓ"
    elif ! apt_has ibus-bamboo; then note nguon-nhap-bamboo "LỖI" "chưa cài được ibus-bamboo"
    else
        new=$(python3 -c "import ast,sys; s=sys.argv[1].replace('@a(ss) ',''); l=ast.literal_eval(s) if s.strip() else []; l=list(l)+[('ibus','Bamboo')]; print(str(l))" "$cur") && \
        gsettings set org.gnome.desktop.input-sources sources "$new" && \
            note nguon-nhap-bamboo "ĐÃ CÀI" "cũ: $cur; dùng được đầy đủ sau khi đăng nhập lại" || note nguon-nhap-bamboo "LỖI"
    fi
fi

# ---------- 6. .deb chính thức của hãng ----------
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
step "Google Chrome"
if apt_has google-chrome-stable; then note google-chrome "ĐÃ CÓ"
elif [ "$ARCH" != amd64 ]; then note google-chrome "BỎ QUA" "Google không có bản $ARCH cho Linux"
elif [ "$CHECK_ONLY" = 1 ]; then note google-chrome "CHƯA CÓ"
elif curl -fL --max-time 300 -o "$TMP/chrome.deb" https://dl.google.com/linux/direct/google-chrome-stable_current_amd64.deb && \
     sudo DEBIAN_FRONTEND=noninteractive apt-get install -y "$TMP/chrome.deb"; then note google-chrome "ĐÃ CÀI"
else note google-chrome "LỖI"; fi

step "RustDesk"
if apt_has rustdesk; then note rustdesk "ĐÃ CÓ" "$(dpkg-query -W -f='${Version}' rustdesk)"
elif [ "$CHECK_ONLY" = 1 ]; then note rustdesk "CHƯA CÓ"
else
    case "$ARCH" in amd64) RA=x86_64 ;; arm64) RA=aarch64 ;; *) RA="" ;; esac
    url=""
    [ -n "$RA" ] && url=$(curl -fsS --max-time 20 https://api.github.com/repos/rustdesk/rustdesk/releases/latest | \
        python3 -c "import json,sys; d=json.load(sys.stdin); t=d['tag_name']; n=f'rustdesk-{t}-$RA.deb'; print(next((a['browser_download_url'] for a in d['assets'] if a['name']==n), ''))")
    if [ -z "$url" ]; then note rustdesk "LỖI" "không tìm thấy file .deb cho $ARCH trên GitHub"
    elif curl -fL --max-time 300 -o "$TMP/rustdesk.deb" "$url" && \
         sudo DEBIAN_FRONTEND=noninteractive apt-get install -y "$TMP/rustdesk.deb"; then note rustdesk "ĐÃ CÀI" "$(basename "$url"); đặt mật khẩu truy cập trong app"
    else note rustdesk "LỖI"; fi
fi

step "VS Code"
if apt_has code; then note vscode "ĐÃ CÓ" "$(dpkg-query -W -f='${Version}' code)"
elif [ "$CHECK_ONLY" = 1 ]; then note vscode "CHƯA CÓ"
else
    case "$ARCH" in amd64) VA=linux-deb-x64 ;; arm64) VA=linux-deb-arm64 ;; *) VA="" ;; esac
    # Gói .deb tự thêm kho apt của Microsoft để cập nhật; trả lời trước câu hỏi debconf cho chắc
    echo "code code/add-microsoft-repo boolean true" | sudo debconf-set-selections
    if [ -z "$VA" ]; then note vscode "BỎ QUA" "không có bản cho $ARCH"
    elif curl -fL --max-time 300 -o "$TMP/code.deb" "https://code.visualstudio.com/sha/download?build=stable&os=$VA" && \
         sudo DEBIAN_FRONTEND=noninteractive apt-get install -y "$TMP/code.deb"; then note vscode "ĐÃ CÀI"
    else note vscode "LỖI"; fi
fi
if ! command -v code >/dev/null; then
    [ "$CHECK_ONLY" = 1 ] && note vscode-claude-code "CHƯA CÓ" || note vscode-claude-code "BỎ QUA" "chưa có VS Code"
elif code --list-extensions 2>/dev/null | grep -qix anthropic.claude-code; then note vscode-claude-code "ĐÃ CÓ"
elif [ "$CHECK_ONLY" = 1 ]; then note vscode-claude-code "CHƯA CÓ"
elif code --install-extension anthropic.claude-code >/dev/null 2>&1; then note vscode-claude-code "ĐÃ CÀI"
else note vscode-claude-code "LỖI" "code --install-extension thất bại"; fi

# ---------- 7. snap ----------
step "Gói snap"
for spec in "onlyoffice-desktopeditors" "notepadnext --classic" "dbeaver-ce --classic"; do
    name=${spec%% *}
    if snap list "$name" >/dev/null 2>&1; then note "$name" "ĐÃ CÓ"
    elif [ "$CHECK_ONLY" = 1 ]; then note "$name" "CHƯA CÓ"
    # shellcheck disable=SC2086
    elif sudo snap install $spec; then note "$name" "ĐÃ CÀI"
    else note "$name" "LỖI" "snap install thất bại"; fi
done

# ---------- 8. công cụ trong repo (chạy bằng user, không cần sudo) ----------
REPO=$(cd "$(dirname "$0")/.." && pwd)
SHELL_MAJOR=$(gnome-shell --version 2>/dev/null | grep -oE '[0-9]+' | head -1)

step "System HUD"
HUD_UUID=system-hud@ubuntu-assistant
if [ -f "$HOME/.local/share/gnome-shell/extensions/$HUD_UUID/metadata.json" ] && \
   have_session && gsettings get org.gnome.shell enabled-extensions | grep -q "$HUD_UUID"; then
    note system-hud "ĐÃ CÓ"
elif ! have_session; then note system-hud "BỎ QUA" "không có phiên desktop"
elif ! grep -q "\"${SHELL_MAJOR:-x}\"" "$REPO/system-hud/$HUD_UUID/metadata.json"; then
    note system-hud "BỎ QUA" "chỉ hỗ trợ GNOME $(python3 -c "import json,sys;print(','.join(json.load(open(sys.argv[1]))['shell-version']))" "$REPO/system-hud/$HUD_UUID/metadata.json"), máy là GNOME ${SHELL_MAJOR:-?}"
elif [ "$CHECK_ONLY" = 1 ]; then note system-hud "CHƯA CÓ"
elif "$REPO/system-hud/install.sh"; then note system-hud "ĐÃ CÀI" "hiện sau khi đăng nhập lại; cấu hình: system-hud/hud-config.sh"
else note system-hud "LỖI"; fi

step "Quick Shot (phím Print)"
if [ -f "$HOME/.local/share/quick-shot/quick-shot.js" ]; then note quick-shot "ĐÃ CÓ"
elif ! have_session; then note quick-shot "BỎ QUA" "không có phiên desktop"
elif [ "$CHECK_ONLY" = 1 ]; then note quick-shot "CHƯA CÓ"
elif ! command -v wl-copy >/dev/null; then note quick-shot "LỖI" "chưa cài được wl-clipboard"
else
    old=$(gsettings get org.gnome.shell.keybindings show-screenshot-ui)
    if "$REPO/quick-shot/install.sh"; then note quick-shot "ĐÃ CÀI" "Print = Quick Shot, Ctrl+Print = chụp gốc GNOME; cũ: show-screenshot-ui=$old"
    else note quick-shot "LỖI"; fi
fi

# ---------- tổng kết ----------
summary
echo "Còn lại (Claude xử lý theo initial-setup/packages.md): driver NVIDIA nếu cần, Remote Shield + Desktop Sharing + Remote Control, Remote Login, tự đăng nhập, ZeroTier join mạng, SSH, OpenVPN, font Windows, LibreOffice, Node.js / .NET, chuyển dữ liệu từ máy cũ."
echo "Log: $LOG"
[ "$CHECK_ONLY" = 1 ] || echo "Đăng xuất rồi đăng nhập lại để bộ gõ tiếng Việt và System HUD hoạt động đầy đủ."
exit "$FAILED"
