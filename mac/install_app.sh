#!/bin/bash
# Chạy job lấy mức dùng Claude qua 1 app nhỏ (KindleClaudeUsage.app) để macOS cấp quyền
# Ghi màn hình cho app đó. Lý do: launchd chạy /bin/bash trực tiếp bị chặn chụp màn hình
# ("could not create image from display") dù đã bật quyền cho bash.
# Cách dùng (Terminal trên Mac mini):
#   curl -fsSL https://raw.githubusercontent.com/vuminhtra/kindle-dashboard/main/mac/install_app.sh | bash
set -e
DIR="$HOME/kindle-dashboard-mac"
APP="$HOME/Applications/KindleClaudeUsage.app"
mkdir -p "$HOME/Applications"
rm -rf "$APP"
osacompile -o "$APP" -e "do shell script \"/bin/bash '$DIR/claude_screen.sh' > /dev/null 2>&1; exit 0\""

PLIST="$HOME/Library/LaunchAgents/com.trabo.claude-screen.plist"
launchctl unload "$PLIST" 2>/dev/null || true
cat > "$PLIST" <<PL
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>com.trabo.claude-screen</string>
  <key>ProgramArguments</key><array><string>/usr/bin/open</string><string>-g</string><string>-a</string><string>$APP</string></array>
  <key>StartInterval</key><integer>1800</integer>
  <key>RunAtLoad</key><false/>
</dict>
</plist>
PL
launchctl load "$PLIST"
echo "Đã cài $APP, lịch 30 phút/lần chạy qua app này."
echo "Chạy thử app (nếu macOS hỏi quyền Ghi màn hình / điều khiển Chrome cho KindleClaudeUsage thì bấm Cho phép)..."
open -a "$APP"
sleep 35
tail -2 "$DIR/claude_screen.log"
