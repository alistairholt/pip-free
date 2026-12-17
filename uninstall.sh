#!/bin/bash
# Remove the LaunchAgent and restart PIPAgent unpatched.
set -uo pipefail
label=local.pip-free
launchctl bootout "gui/$(id -u)/$label" 2>/dev/null
rm -f "$HOME/Library/LaunchAgents/$label.plist"
killall PIPAgent 2>/dev/null
echo "Uninstalled $label. PIPAgent restarts unpatched the next time PiP is used."
