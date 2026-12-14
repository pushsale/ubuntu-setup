#!/bin/bash
# Xem / sửa cấu hình System HUD cho macOS. HUD tự áp dụng trong vòng 1 giây, không cần chạy lại.
#   ./hud-config.sh                     xem cấu hình hiện tại
#   ./hud-config.sh theme orbitalLight  đổi một khoá
#   ./hud-config.sh edit                mở config.json bằng TextEdit
set -euo pipefail
CFG="$HOME/Library/Application Support/SystemHud/config.json"
mkdir -p "$(dirname "$CFG")"
[ -f "$CFG" ] || echo '{}' > "$CFG"

case "${1:-}" in
    "")
        cat "$CFG"
        ;;
    edit)
        open -e "$CFG"
        ;;
    *)
        key=$1
        val=${2:?Thiếu giá trị. Ví dụ: ./hud-config.sh side right}
        # số và true/false giữ nguyên kiểu, còn lại là chuỗi
        if [[ "$val" =~ ^-?[0-9]+(\.[0-9]+)?$ || "$val" == true || "$val" == false ]]; then
            jq --arg k "$key" --argjson v "$val" '.[$k] = $v' "$CFG" > "$CFG.tmp"
        else
            jq --arg k "$key" --arg v "$val" '.[$k] = $v' "$CFG" > "$CFG.tmp"
        fi
        mv "$CFG.tmp" "$CFG"
        cat "$CFG"
        ;;
esac
