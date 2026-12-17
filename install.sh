#!/bin/bash
# Install (or reinstall) the LaunchAgent that keeps PIPAgent patched.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
label=local.pip-free
plist=$HOME/Library/LaunchAgents/$label.plist
log=$HOME/Library/Logs/pip-free.log
domain=gui/$(id -u)

chmod +x "$here/pip-free.sh"
launchctl bootout "$domain/$label" 2>/dev/null || true

cat > "$plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>Label</key>
	<string>$label</string>
	<key>ProgramArguments</key>
	<array>
		<string>/bin/bash</string>
		<string>$here/pip-free.sh</string>
		<string>--watch</string>
	</array>
	<key>RunAtLoad</key>
	<true/>
	<key>KeepAlive</key>
	<true/>
	<key>ThrottleInterval</key>
	<integer>30</integer>
	<key>ProcessType</key>
	<string>Background</string>
	<key>StandardOutPath</key>
	<string>$log</string>
	<key>StandardErrorPath</key>
	<string>$log</string>
</dict>
</plist>
EOF
plutil -lint "$plist"
launchctl bootstrap "$domain" "$plist"
echo "Installed $label. Log: $log"
