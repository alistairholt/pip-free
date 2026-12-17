# pip-free

Stops macOS Picture in Picture snapping to a corner. A dropped PiP window stays where you drop it, as if you had held ⌘ while dragging. Works for every app that uses the system PiP (Safari, QuickTime, TV, …).

This is a personal hack for one Mac. It patches a running Apple process in memory, so it needs a Mac where that is allowed (see [Requirements](#requirements)). It can't ship in an app.

## Use

```sh
./install.sh     # LaunchAgent that patches every new PIPAgent within a few seconds
./uninstall.sh   # remove it and restart PIPAgent clean
./pip-free.sh    # patch the running PIPAgent once
```

Log: `~/Library/Logs/pip-free.log`. Undo for the moment: `killall PIPAgent`.

## Requirements

- Xcode at `/Applications/Xcode.app` (for `lldb`).
- Developer mode on and the user in `_developer`, so attaching needs no password (`DevToolsSecurity -status`).
- SIP's debugging restrictions off, so `lldb` can attach to an Apple binary. On this Mac `csrutil status` shows a custom configuration with "Debugging Restrictions: disabled".

## How it works

The PiP window belongs to `PIPAgent` (`/System/Library/CoreServices/PIPAgent.app`), not the app playing the video. It saves only a `Corner` and a `Size` (`defaults read com.apple.PIPAgent`). There is no setting for free placement.

When a drag ends, `-[PIPController windowDidEndDragging:]` (`0x100021b00`) reaches `sub_100021804`, which does:

```
0x100021844  bl    modifierFlags
0x100021848  tbnz  w0, #20, 0x100021880   ; Command (0x100000) held → free placement
0x10002184c  ...                          ; else sub_10001fb40 picks the nearest corner
0x100021880  mov   x23, #0 / mov w24, #1 / mov w22, #4   ; corner 4 = none
```

The patch turns `tbnz` (`0x37a001c0`) into an unconditional `b +0x38` (`0x1400000e`), so every drop takes the Command path. It is written into the live process with `lldb memory write`. Nothing on disk changes, and the sealed system volume is untouched. The debugger-attached process can run a modified code page because attaching marks it as debugged.

The script refuses to write unless the binary's SHA-256 and the instruction both match, so a macOS update makes it log and do nothing instead of patching the wrong place.

Addresses are for **macOS 26.5**, PIPAgent SHA-256 `f7813d545a2a4f95bd887160a521bfff45556775f4f4b6f8129f56d6b5398ce8`.

## After a macOS update

If the log says `PIPAgent changed`:

1. Open the new `PIPAgent` binary in a disassembler (Hopper via REA was used here).
2. Find `-[_TtC8PIPAgent13PIPController windowDidEndDragging:]` and follow it to the function that calls `modifierFlags` and tests bit 20 (`0x100000`, Command).
3. Put that instruction's file address, its current encoding and the encoding of a `b` to the same target into `FILE_ADDR`, `EXPECTED` and `PATCHED` in `pip-free.sh`, plus the new hash in `EXPECTED_SHA`.
4. Run `./pip-free.sh`, drag a PiP window without ⌘, then `./install.sh`.

## Verified (2026-12-17, macOS 26.5)

- Patched PIPAgent pid 27218: a Safari PiP window stayed where it was dropped without ⌘.
- `killall PIPAgent` → new pid 43720 at a different slide; the LaunchAgent patched it about 5 s later (`patched at 0x102461848`).

## Not checked

- Whether moving to another display, changing screens or resizing still re-anchors the window to a corner.
- A drop in the first few seconds after a fresh PIPAgent starts may still snap, before the watcher patches it.
