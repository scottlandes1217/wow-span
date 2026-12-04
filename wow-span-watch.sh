#!/bin/zsh
# Run by the LaunchAgent (see install.sh).
#
# A healthy helper stays resident while Offhand is on, so its canvas is available before WoW
# launches. A failed helper is not relaunched until the next WoW session or watcher restart.
#
# The canvas sits to the LEFT of every physical screen, so Lan Mouse's edge barrier (which sits
# at the union box's right edge) stays on the real right edge of the desktop.
#
# Offhand's account-wide on/off switch, as WoW last saved it, decides whether we run at all.
dir=${0:A:h}
# macOS truncates process names at 16 characters ("World of Warcraf"), so
# pgrep -x 'World of Warcraft' never matches. Match the full path instead.
wow_pid() { pgrep -f 'World of Warcraft\.app/Contents/MacOS/World of Warcraft' | head -1; }
helper() { pgrep -f 'WowSpan\.app/Contents/MacOS/wow-span' >/dev/null 2>&1; }
# Offhand's account-wide on/off switch, as WoW last saved it
offhand_on() {
  local -a saves=("$wtf"/Account/*/SavedVariables/Offhand.lua(N))
  (( ${#saves} == 0 )) || ! grep -qs '^\["enabled"\] = false' "${saves[@]}"
}
# WoW saves its window size on quit and it drifts (resizes, macOS clamping), but Offhand only
# recognizes a canvas of the exact pixel size it was set up on. Pin it back to the biggest window
# that fits the span under the title bar, in pixels (--retina = 2x): 2528x1080 -> 4924x2104.
titlebar=28                # calibration knob: WoW's title bar height in points
normal_window=1920x1080   # WoW window size with Offhand off - set it to your game screen
set_window() { sed -i '' "s/^SET GxWindowedResolution .*/SET GxWindowedResolution \"$1\"/" "$wtf/Config.wtf" }
# HardwareCursor 1: the game does not draw a cursor into its frame. WowSpan draws the arrow on the
# physical screens at the live pointer position instead, so clicking is not a frame behind.
hardware_cursor() {
  grep -q '^SET HardwareCursor ' "$wtf/Config.wtf" || echo 'SET HardwareCursor "1"' >> "$wtf/Config.wtf"
  sed -i '' 's/^SET HardwareCursor .*/SET HardwareCursor "1"/' "$wtf/Config.wtf"
}
pin_window() {
  if ! offhand_on; then set_window $normal_window; return; fi
  hardware_cursor
  local size=$(grep -o '[0-9]*x[0-9]* is live' "$dir/run.log" | tail -1 | cut -d' ' -f1)
  [[ -n $size ]] || return
  local W=${size%x*} H=${size#*x}
  local h=$(( (H - titlebar) * 2 ))
  set_window "$(( h * W / H ))x$h"
}

# The game directory does not change between runs, and we need it BEFORE WoW starts: the canvas
# has to exist when the client launches, or the client opens on the wrong display. So resolve it
# from the running client when there is one, and fall back to the installed location.
wtf=""
game_dir=""
attempted=0
last_wow_pid=""
retry_at=0
log="$dir/run.log"
resolve_game_dir() {
  local pid=$1
  if [[ -n $pid ]]; then
    game_dir=$(ps -o command= -p $pid | sed -E 's|^(.*)/World of Warcraft\.app/.*|\1|')
  elif [[ -z $game_dir ]]; then
    # Pick the install that actually has a WTF/Account tree (several sibling dirs exist).
    for candidate in "$HOME"/Games/World\ of\ Warcraft/*/; do
      if [[ -d ${candidate}WTF/Account ]]; then game_dir=${candidate%/}; break; fi
    done
  fi
  [[ -n $game_dir && -d $game_dir/WTF ]] || return 1
  wtf="$game_dir/WTF"
}

while true; do
  pid=$(wow_pid)
  if [[ -n $pid && $pid != $last_wow_pid ]]; then
    attempted=0
  fi
  last_wow_pid=$pid
  now=$EPOCHSECONDS

  if resolve_game_dir "$pid"; then
    if offhand_on; then
      if helper; then
        attempted=1
        if [[ -z $pid && -f $wtf/Config.wtf ]]; then pin_window; fi
      elif (( ! attempted )) || (( now >= retry_at )); then
        # The helper failed. Try again, but slowly: the helper never asks for a permission by
        # itself, so a slow retry cannot turn into a dialog loop - and it means granting the
        # permission in System Settings is enough to get it running, with no manual restart.
        attempted=1
        retry_at=$(( now + 60 ))
        # LaunchServices starts a separate process; redirect its output, not just open's.
        # 1x, not 2x: the mirror is what the eye judges, and 1x captures a quarter of the pixels,
        # which keeps the pointer responsive. Add --retina for a sharper picture on a 4K panel.
        open -g -a "$dir/WowSpan.app" --stdout "$log" --stderr "$log" --args >> "$log" 2>&1
      fi
    else
      # Offhand is off: remove the canvas and restore the normal window size.
      if helper; then
        pkill -f 'WowSpan\.app/Contents/MacOS/wow-span' 2>/dev/null || true
      fi
      attempted=0
      retry_at=0
      if [[ -z $pid && -f $wtf/Config.wtf ]]; then pin_window; fi
    fi
  fi
  sleep 2
done
