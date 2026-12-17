# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

Three bash scripts that stop macOS Picture in Picture snapping to corners by patching the **running** `PIPAgent` process in memory with `lldb`. No build, no tests, no dependencies beyond Xcode's `lldb`. README.md has the full mechanism and the update procedure; read it before changing the patch.

- `pip-free.sh` — patch once, or `--watch` to poll `pgrep -x PIPAgent` every second and patch each new pid.
- `install.sh` — generates `~/Library/LaunchAgents/local.pip-free.plist` with this folder's absolute path and bootstraps it. Rerun after moving the folder. `uninstall.sh` reverses it and `killall PIPAgent`.
- Log: `~/Library/Logs/pip-free.log`.

## How the patch fits together

- PIPAgent (`/System/Library/CoreServices/PIPAgent.app`) owns every system PiP window. On drag end, `-[PIPController windowDidEndDragging:]` → `sub_100021804`, which tests `modifierFlags` bit 20 (Command) with `tbnz` at file address `0x100021848`. The patch rewrites that one instruction to an unconditional `b` to the Command (free-placement) path.
- Runtime address = file address + the image slide, read from `lldb image list -o -f PIPAgent` (third field). The slide changes on every PIPAgent launch.
- Two guards must both pass before any write: the binary's SHA-256 (`EXPECTED_SHA`) and the current instruction word (`EXPECTED`). Keep both when changing anything; they are what makes a macOS update a no-op instead of a bad write.
- All constants are for **macOS 26.5**. After an update, follow "After a macOS update" in README.md to find the new address, then update `FILE_ADDR`, `EXPECTED`, `PATCHED`, `EXPECTED_SHA` together.

## Verifying a change

There is no test suite. Verify on the real process:

```sh
bash pip-free.sh                 # expect "patched at …" or "already patched"
./install.sh && sleep 15 && tail ~/Library/Logs/pip-free.log
```

Read back the instruction to confirm (`0x37a001c0` unpatched, `0x1400000e` patched):

```sh
P=$(pgrep -x PIPAgent)
S=$(DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcrun lldb --batch --no-lldbinit -p $P \
  -o 'image list -o -f PIPAgent' -o detach 2>/dev/null | awk '/\[  0\]/ {print $3}')
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcrun lldb --batch --no-lldbinit -p $P \
  -o "memory read -s4 -fx -c1 $(printf '0x%x' $((0x100021848 + S)))" -o detach
```

The real proof is dragging a PiP window and dropping it mid-screen without ⌘; that needs the user or computer-use with Accessibility and Screen Recording granted.

## Gotchas

- `killall PIPAgent` (and `uninstall.sh`) closes any open PiP window. Check none is open first (list on-screen windows owned by `PIPAgent` via `CGWindowListCopyWindowInfo`).
- `lldb` runs with `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`, so it works even when `xcode-select` points at the Command Line Tools.
- The first `lldb` attach under launchd takes ~10 s, so the watcher patches a fresh PIPAgent a few seconds late.
- Attaching works without prompts only when developer mode is on and SIP debugging restrictions are off (README "Requirements"). Never add `sudo` or anything that raises a password or TCC prompt.
- This repo is public. Keep usernames and absolute home paths out of committed files; scripts use `$HOME` and the script's own directory.
