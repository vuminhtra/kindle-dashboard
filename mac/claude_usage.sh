#!/bin/bash
# Lấy mức dùng Claude (phiên 5 giờ + giới hạn tuần) rồi gửi lên Apps Script để dashboard Kindle hiển thị.
# Chạy trên Mac mini (đã cài và đăng nhập Claude Code), launchd gọi 10 phút/lần.
# Lưu ý: endpoint này là endpoint nội bộ Claude Code dùng, chưa được Anthropic công bố — có thể đổi bất cứ lúc nào.

export PATH="/opt/homebrew/bin:/usr/local/bin:$HOME/.local/bin:$HOME/.npm-global/bin:/usr/bin:/bin"
DIR="$(cd "$(dirname "$0")" && pwd)"
LOG="$DIR/claude_usage.log"
URL_FILE="$HOME/.kindle-dashboard-url"   # chứa DATA_URL (link Web app + ?token=...), chmod 600
STAMP="$DIR/.last_refresh"
BACKOFF="$DIR/.backoff_until"   # bị 429 thì nghỉ tới mốc này (epoch giây)
HDR="$DIR/.last_headers"

log() { echo "$(date '+%Y-%m-%d %H:%M:%S') $*" >> "$LOG"; tail -n 500 "$LOG" > "$LOG.tmp" && mv "$LOG.tmp" "$LOG"; }

# Đang bị giới hạn (429) thì bỏ qua lượt này, không gọi thêm để khỏi bị khoá lâu hơn
if [ -f "$BACKOFF" ] && [ "$(date +%s)" -lt "$(cat "$BACKOFF" 2>/dev/null || echo 0)" ]; then
  exit 0
fi

DATA_URL="$(cat "$URL_FILE" 2>/dev/null)"
[ -n "$DATA_URL" ] || { log "Thiếu file $URL_FILE"; exit 1; }

get_token() {
  local creds
  creds="$(security find-generic-password -s "Claude Code-credentials" -w 2>/dev/null)"
  [ -n "$creds" ] || creds="$(cat "$HOME/.claude/.credentials.json" 2>/dev/null)"
  [ -n "$creds" ] || return 1
  osascript -l JavaScript -e 'function run(a){return JSON.parse(a[0]).claudeAiOauth.accessToken}' "$creds" 2>/dev/null
}

fetch_usage() {
  curl -s -m 20 -D "$HDR" -w '\n%{http_code}' \
    -H "Authorization: Bearer $1" \
    -H "anthropic-beta: oauth-2025-04-20" \
    -H "Content-Type: application/json" \
    "https://api.anthropic.com/api/oauth/usage"
}

TOKEN="$(get_token)" || { log "Không đọc được token Claude Code (đã đăng nhập Claude Code chưa?)"; exit 1; }
RESP="$(fetch_usage "$TOKEN")"
CODE="${RESP##*$'\n'}"; BODY="${RESP%$'\n'*}"

# Token hết hạn → chạy Claude Code 1 lệnh rất ngắn để nó tự làm mới token (tối đa 1 lần/giờ)
if [ "$CODE" = "401" ]; then
  if [ ! -f "$STAMP" ] || [ $(( $(date +%s) - $(stat -f %m "$STAMP") )) -gt 3600 ]; then
    touch "$STAMP"
    log "Token hết hạn, làm mới bằng claude -p"
    claude -p "ok" --max-turns 1 >/dev/null 2>&1
    TOKEN="$(get_token)"
    RESP="$(fetch_usage "$TOKEN")"
    CODE="${RESP##*$'\n'}"; BODY="${RESP%$'\n'*}"
  fi
fi

if [ "$CODE" = "429" ]; then
  # Server báo gọi quá nhiều: nghỉ theo retry-after (tối thiểu 20 phút, tối đa 2 giờ)
  RA="$(grep -i '^retry-after:' "$HDR" 2>/dev/null | tr -dc '0-9')"
  [ -n "$RA" ] || RA=1200
  [ "$RA" -lt 1200 ] && RA=1200
  [ "$RA" -gt 7200 ] && RA=7200
  echo $(( $(date +%s) + RA )) > "$BACKOFF"
  log "Lấy mức dùng thất bại (HTTP 429) — nghỉ $(( RA / 60 )) phút rồi thử lại"
  exit 1
fi

if [ "$CODE" != "200" ]; then
  log "Lấy mức dùng thất bại (HTTP $CODE)"
  exit 1
fi
rm -f "$BACKOFF"

POST="$(curl -s -L -m 30 -H 'Content-Type: application/json' --data "$BODY" "$DATA_URL")"
case "$POST" in
  *'"ok":true'*) log "OK $(echo "$BODY" | tr -d '\n' | cut -c1-160)" ;;
  *) log "Gửi lên Apps Script lỗi: $(echo "$POST" | cut -c1-160)" ;;
esac
