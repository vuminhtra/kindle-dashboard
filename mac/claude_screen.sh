#!/bin/bash
# Lấy mức dùng Claude bằng cách mở trang claude.ai Settings → Usage trên trình duyệt,
# chụp màn hình, đọc chữ (OCR) rồi gửi lên Apps Script cho dashboard Kindle.
# Thay cho claude_usage.sh (API nội bộ bị giới hạn 429 từ 12/2026). launchd gọi 30 phút/lần.
# Cần: Mac mini đang mở khoá màn hình, trình duyệt đã đăng nhập claude.ai,
#      quyền Screen Recording (Ghi màn hình) cho Terminal/bash.

export PATH="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
DIR="$(cd "$(dirname "$0")" && pwd)"
LOG="$DIR/claude_screen.log"
URL_FILE="$HOME/.kindle-dashboard-url"
BROWSER="${CLAUDE_USAGE_BROWSER:-Google Chrome}"   # đổi thành Safari nếu dùng Safari
PAGE="https://claude.ai/settings/usage"
IMG="/tmp/kindle_usage_screen.png"   # screencapture không ghi được vào thư mục ẩn tên bắt đầu bằng dấu chấm

log() { echo "$(date '+%Y-%m-%d %H:%M:%S') $*" >> "$LOG"; tail -n 300 "$LOG" > "$LOG.tmp" && mv "$LOG.tmp" "$LOG"; echo "$*"; }

# Chỉ chạy 7:45–22:15 (dashboard chỉ vẽ 8h–22h), chạy tay thì bỏ qua giới hạn này
if [ -z "$FORCE" ] && [ -z "$PS1" ] && ! [ -t 1 ]; then
  HM=$((10#$(date +%H%M)))
  if [ "$HM" -lt 745 ] || [ "$HM" -gt 2215 ]; then exit 0; fi
fi

DATA_URL="$(cat "$URL_FILE" 2>/dev/null)"
[ -n "$DATA_URL" ] || { log "Thiếu file $URL_FILE"; exit 1; }
[ -x "$DIR/ocr" ] || { log "Thiếu $DIR/ocr (chạy lại install_screen.sh)"; exit 1; }

caffeinate -u -t 40 &            # đánh thức màn hình
sleep 2
open -a "$BROWSER" "$PAGE" || { log "Không mở được $BROWSER"; exit 1; }
sleep 15                          # chờ trang tải xong
osascript -e "tell application \"$BROWSER\" to activate" >/dev/null 2>&1
sleep 2
rm -f "$IMG"
ERR="$(screencapture -x "$IMG" 2>&1)"
[ -s "$IMG" ] || { log "Chụp màn hình thất bại: $ERR (thiếu quyền Ghi màn hình?)"; exit 1; }

# Đóng tab Usage để khỏi mở chồng nhiều tab
osascript -e "tell application \"$BROWSER\" to repeat with w in windows
  close (every tab of w whose URL contains \"settings/usage\")
end repeat" >/dev/null 2>&1

"$DIR/ocr" "$IMG" > "$DIR/.usage_ocr.txt" 2>>"$LOG"
BODY="$(python3 "$DIR/parse_usage.py" < "$DIR/.usage_ocr.txt" 2>"$DIR/.usage_err.txt")"
if [ -z "$BODY" ]; then
  log "Không đọc được số: $(cat "$DIR/.usage_err.txt" | tail -1) (màn hình khoá / chưa đăng nhập claude.ai / thiếu quyền Ghi màn hình?)"
  exit 1
fi
rm -f "$IMG"

POST="$(curl -s -L -m 30 -H 'Content-Type: application/json' --data "$BODY" "$DATA_URL")"
case "$POST" in
  *'"ok":true'*) log "OK $BODY" ;;
  *) log "Gửi lên Apps Script lỗi: $(echo "$POST" | cut -c1-160)" ;;
esac
