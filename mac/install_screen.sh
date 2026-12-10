#!/bin/bash
# Cài cách lấy mức dùng Claude bằng chụp màn hình trang Settings → Usage (thay API bị 429).
# Cách dùng (Terminal trên Mac mini):
#   curl -fsSL https://raw.githubusercontent.com/vuminhtra/kindle-dashboard/main/mac/install_screen.sh | bash
set -e
DIR="$HOME/kindle-dashboard-mac"
RAW="https://raw.githubusercontent.com/vuminhtra/kindle-dashboard/main/mac"
mkdir -p "$DIR"
for f in ocr.swift parse_usage.py claude_screen.sh; do
  curl -fsSL "$RAW/$f?$(date +%s)" -o "$DIR/$f"
done
chmod +x "$DIR/claude_screen.sh" "$DIR/parse_usage.py"

if ! command -v swiftc >/dev/null 2>&1; then
  echo "Chưa có công cụ Xcode Command Line Tools → bấm Install ở hộp thoại hiện ra, cài xong chạy lại lệnh này."
  xcode-select --install || true
  exit 1
fi
echo "Đang biên dịch ocr (khoảng 30 giây)..."
swiftc -O "$DIR/ocr.swift" -o "$DIR/ocr"

# Tắt job cũ gọi API (đang bị 429)
OLD="$HOME/Library/LaunchAgents/com.trabo.claude-usage.plist"
[ -f "$OLD" ] && launchctl unload "$OLD" 2>/dev/null && echo "Đã tắt job cũ com.trabo.claude-usage"

PLIST="$HOME/Library/LaunchAgents/com.trabo.claude-screen.plist"
cat > "$PLIST" <<PL
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>com.trabo.claude-screen</string>
  <key>ProgramArguments</key><array><string>/bin/bash</string><string>$DIR/claude_screen.sh</string></array>
  <key>StartInterval</key><integer>1800</integer>
  <key>RunAtLoad</key><false/>
</dict>
</plist>
PL
launchctl unload "$PLIST" 2>/dev/null || true
launchctl load "$PLIST"
echo "Đã đặt lịch com.trabo.claude-screen 30 phút/lần."
echo "Chạy thử ngay (nếu macOS hỏi quyền Ghi màn hình / điều khiển trình duyệt thì bấm Cho phép)..."
FORCE=1 bash "$DIR/claude_screen.sh"
