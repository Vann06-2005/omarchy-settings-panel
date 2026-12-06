#!/bin/bash
# Reads and writes settings for the Settings panel plugin.
# Every change goes through Omarchy's own commands, so it keeps working as
# Omarchy updates. Titlebars and touchpad gestures have no command yet; those
# two rows appear only when ~/.config/hypr/classic.lua exists (see README).
#
#   settings.sh get                -> key=value lines ("na" = not available here)
#   settings.sh set KEY VALUE
#   settings.sh save-mode NAME     -> save the current layout settings as a mode

CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
CLASSIC="$CONFIG_HOME/hypr/classic.lua"
SHIPPED_MODES="$(dirname "$(readlink -f "$0")")/modes"
USER_MODES="$CONFIG_HOME/omarchy/settings-panel/modes"
MODE_KEYS="layout dock titlebars gestures gaps"

have() { command -v "$1" >/dev/null 2>&1; }

mode_file() {
  if [[ -f $USER_MODES/$1.conf ]]; then echo "$USER_MODES/$1.conf"
  elif [[ -f $SHIPPED_MODES/$1.conf ]]; then echo "$SHIPPED_MODES/$1.conf"
  fi
}

classic_get() {
  [[ -f $CLASSIC ]] || { echo na; return; }
  grep -qE "^settings_$1 *= *true" "$CLASSIC" && echo on || echo off
}

classic_set() {
  [[ -f $CLASSIC ]] || return 1
  local v=false
  [[ $2 == on ]] && v=true
  sed -i -E "s/^(settings_$1 *= *).*/\1$v/" "$CLASSIC"
  hyprctl reload >/dev/null
}

on_battery() {
  local supply mains=0 battery=0
  for supply in /sys/class/power_supply/*; do
    case $(cat "$supply/type" 2>/dev/null) in
      Mains) mains=1; [[ $(cat "$supply/online" 2>/dev/null) == 1 ]] && return 1 ;;
      Battery) battery=1 ;;
    esac
  done
  ((mains == 1 && battery == 1))
}

battery_get() {
  have omarchy-battery-limit || { echo na; return; }
  local s
  s=$(omarchy-battery-limit status 2>/dev/null | head -1)
  case $s in
    on | once) echo on ;;
    off) echo off ;;
    *) echo na ;;
  esac
}

get_base() {
  echo "animations=$(omarchy-hyprland-animations-off >/dev/null 2>&1 && echo off || echo on)"
  echo "gaps=$(omarchy-hyprland-toggle-enabled window-no-gaps >/dev/null 2>&1 && echo off || echo on)"
  echo "corners=$(omarchy-hyprland-corners 2>/dev/null)"
  echo "transparency=$(omarchy-hyprland-window-transparency 2>/dev/null)"
  echo "barbg=$(omarchy-bar background 2>/dev/null)"
  echo "titlebars=$(classic_get titlebars)"
  echo "layout=$(omarchy-hyprland-workspace-layout-default 2>/dev/null)"
  echo "dock=$(omarchy-dock visibility 2>/dev/null)"
  echo "gestures=$(classic_get gestures)"
  echo "nightlight=$(omarchy-toggle-nightlight --status 2>/dev/null | grep -q '"enabled":true' && echo on || echo off)"
  echo "awake=$(omarchy-toggle-idle status 2>/dev/null | grep -q '"enabled":true' && echo on || echo off)"
  echo "dnd=$(omarchy-shell notifications isDnd 2>/dev/null | tr -d '[:space:]')"
  echo "profile=$(have powerprofilesctl && powerprofilesctl get 2>/dev/null || echo na)"
  echo "battery=$(battery_get)"
}

# Allowed values for the settings a mode can change.
valid_value() {
  case $1 in
    layout) [[ $2 =~ ^(dwindle|scrolling|floating)$ ]] ;;
    dock) [[ $2 =~ ^(off|hidden|first-app|always)$ ]] ;;
    titlebars | gestures | gaps) [[ $2 =~ ^(on|off)$ ]] ;;
    *) return 1 ;;
  esac
}

# Check the whole mode file before changing anything.
mode_valid() {
  local line mk mv
  while IFS= read -r line; do
    [[ -z $line || $line == \#* ]] && continue
    mk=${line%%=*} mv=${line#*=}
    if [[ $line != *=* ]] || ! valid_value "$mk" "$mv"; then
      echo "invalid line in $1: $line" >&2
      return 1
    fi
  done <"$1"
}

mode_keys_now() {
  get_base | grep -E "^($(echo $MODE_KEYS | tr ' ' '|'))=" | grep -v '=na$' | sort
}

current_mode() {
  local now name f
  now=$(mode_keys_now)
  for name in tiling desktop; do
    f=$(mode_file "$name")
    [[ -n $f ]] || continue
    # Compare only the keys this machine has.
    [[ $(grep -E '^[a-z]+=[a-z-]+$' "$f" | grep -E "^($(echo "$now" | cut -d= -f1 | paste -sd'|'))=" | sort) == "$now" ]] && { echo "$name"; return; }
  done
  echo custom
}

get() {
  get_base
  echo "mode=$(current_mode)"
}

set_() {
  local k=$1 v=$2
  case $k in
    animations) omarchy-toggle-animations "$v" ;;
    gaps)
      if [[ $v == on ]]; then omarchy-hyprland-toggle window-no-gaps off
      else omarchy-hyprland-toggle window-no-gaps on; fi ;;
    corners) omarchy-hyprland-corners "$v" ;;
    transparency) omarchy-hyprland-window-transparency "$v" ;;
    barbg) omarchy-bar background "$v" ;;
    titlebars | gestures) classic_set "$k" "$v" ;;
    layout) omarchy-hyprland-workspace-layout-default "$v" ;;
    dock) omarchy-dock visibility "$v" ;;
    nightlight)
      [[ $(get_base | grep ^nightlight=) == "nightlight=$v" ]] || omarchy-toggle-nightlight >/dev/null 2>&1 </dev/null ;;
    awake)
      if [[ $v == on ]]; then omarchy-toggle-idle stay-awake
      else omarchy-toggle-idle allow-idle; fi ;;
    dnd) omarchy-shell notifications setDnd "$v" >/dev/null ;;
    profile)
      local src=ac
      on_battery && src=battery
      omarchy-powerprofiles-set "$src" "$v" ;;
    battery) omarchy-battery-limit "$v" ;;
    mode)
      local f mk mv now failed=()
      f=$(mode_file "$v")
      [[ -n $f ]] || { echo "unknown mode: $v" >&2; return 1; }
      mode_valid "$f" || return 1
      now=$(get_base)
      while IFS='=' read -r mk mv; do
        [[ -n $mk && $mk != \#* ]] || continue
        grep -q "^$mk=na$" <<<"$now" && continue
        grep -qx "$mk=$mv" <<<"$now" && continue
        set_ "$mk" "$mv" >/dev/null 2>&1 </dev/null || failed+=("$mk")
      done <"$f"
      ((${#failed[@]} == 0)) || { echo "failed: ${failed[*]}" >&2; return 1; } ;;
    *) echo "unknown setting: $k" >&2; return 2 ;;
  esac
}

case $1 in
  get) get ;;
  set)
    [[ $2 =~ ^[a-z]+$ && $3 =~ ^[a-z-]+$ ]] || exit 2
    set_ "$2" "$3" ;;
  save-mode)
    [[ $2 =~ ^[a-z]+$ ]] || exit 2
    mkdir -p "$USER_MODES"
    mode_keys_now >"$USER_MODES/$2.conf" ;;
  *) echo "usage: settings.sh get | set KEY VALUE | save-mode NAME" >&2; exit 2 ;;
esac
