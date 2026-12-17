#!/bin/bash
# Stop macOS Picture in Picture snapping to corners.
#
# Patches the running PIPAgent in memory so a dropped PiP window stays where it
# is dropped, as if Command were held. No files on disk change.
#   pip-free.sh          patch the running PIPAgent once
#   pip-free.sh --watch  keep running; patch each new PIPAgent (run by the
#                        LaunchAgent that install.sh sets up)
# Undo for now: killall PIPAgent.  Undo for good: ./uninstall.sh
# Background and how to redo this after a macOS update: README.md.
#
# How it works: on drag end PIPAgent checks NSEvent.modifierFlags bit 20 (Command)
# with `tbnz w0, #20` at file address 0x100021848. Without Command it snaps to the
# nearest corner. The patch replaces that with an unconditional `b` to the
# Command path. Only applies to the PIPAgent build whose hash is below (macOS 26.5);
# after an OS update it logs and does nothing.
set -uo pipefail
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
FILE_ADDR=0x100021848
EXPECTED=0x37a001c0   # tbnz w0, #0x14, +0x38
PATCHED=0x1400000e    # b +0x38
BIN=/System/Library/CoreServices/PIPAgent.app/Contents/MacOS/PIPAgent
EXPECTED_SHA=f7813d545a2a4f95bd887160a521bfff45556775f4f4b6f8129f56d6b5398ce8
LLDB=(/usr/bin/xcrun lldb --batch --no-lldbinit)

log() { echo "$(date '+%Y-%m-%d %H:%M:%S') $*"; }

binary_ok() {
  local sha
  sha=$(shasum -a 256 "$BIN" | cut -d' ' -f1)
  [ "$sha" = "$EXPECTED_SHA" ] || { log "PIPAgent changed (sha $sha); not patching"; return 1; }
}

# Patch one PIPAgent process. 0 = patched or already patched, 1 = refused or failed.
patch_pid() {
  local pid=$1 slide addr cur after
  slide=$("${LLDB[@]}" -p "$pid" -o 'image list -o -f PIPAgent' -o detach 2>/dev/null \
    | awk '/\[  0\]/ {print $3}')
  [ -n "$slide" ] || { log "pid $pid: could not attach"; return 1; }
  addr=$(printf '0x%x' $(( FILE_ADDR + slide )))
  cur=$("${LLDB[@]}" -p "$pid" -o "memory read -s4 -fx -c1 $addr" -o detach 2>/dev/null \
    | awk -v a="$addr" '$1 == a":" {print $2}')
  if [ "$cur" = "$PATCHED" ]; then log "pid $pid: already patched"; return 0; fi
  [ "$cur" = "$EXPECTED" ] || { log "pid $pid: unexpected instruction '$cur' at $addr; not patching"; return 1; }
  after=$("${LLDB[@]}" -p "$pid" -o "memory write -s4 $addr $PATCHED" \
    -o "memory read -s4 -fx -c1 $addr" -o detach 2>/dev/null \
    | awk -v a="$addr" '$1 == a":" {print $2}')
  if [ "$after" = "$PATCHED" ]; then log "pid $pid: patched at $addr"; return 0; fi
  log "pid $pid: write failed (read back '$after')"; return 1
}

if [ "${1:-}" = "--watch" ]; then
  log "watching for PIPAgent"
  done_pid=""
  while true; do
    pid=$(pgrep -x PIPAgent | head -1)
    if [ -n "$pid" ] && [ "$pid" != "$done_pid" ]; then
      # Mark the pid handled whatever the result, so a refusal is logged once, not every loop.
      binary_ok && patch_pid "$pid"
      done_pid=$pid
    fi
    sleep 1
  done
fi

pid=$(pgrep -x PIPAgent | head -1) || { log "PIPAgent not running"; exit 1; }
binary_ok || exit 1
patch_pid "$pid"
