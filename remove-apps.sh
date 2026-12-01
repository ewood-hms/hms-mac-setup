#!/bin/bash
# remove-apps.sh - removes CrashPlan and Firefox from a Mac. Safe to rerun.
#
# Usage: sudo ./remove-apps.sh [--dry-run] [--keep-profiles]
#   --dry-run         show what would happen, change nothing
#   --keep-profiles   keep Firefox profiles (bookmarks, saved logins).
#                     Default is to delete them (fine for new installs).
set -u

DRY_RUN=0
PURGE_PROFILES=1
for arg in "$@"; do
  case "$arg" in
    --dry-run) DRY_RUN=1 ;;
    --keep-profiles) PURGE_PROFILES=0 ;;
    *) echo "Unknown option: $arg" >&2; exit 2 ;;
  esac
done

[ "$(id -u)" -eq 0 ] || { echo "Run with sudo." >&2; exit 1; }

LOG=/var/log/mac-setup.log
log() { echo "$(date '+%F %T') $*" | tee -a "$LOG"; }
run() { if [ "$DRY_RUN" -eq 1 ]; then log "DRY-RUN: $*"; else "$@"; fi; }

remove_path() {
  [ -e "$1" ] || [ -L "$1" ] || return 0
  log "Removing $1"
  run rm -rf "$1"
}

forget_pkgs() {   # $1 = case-insensitive regex of package IDs
  pkgutil --pkgs 2>/dev/null | grep -i -E "$1" | while read -r id; do
    log "Forgetting pkg receipt $id"
    run pkgutil --forget "$id" >/dev/null
  done
}

user_homes() { for h in /Users/*; do [ -d "$h" ] && [ "$(basename "$h")" != "Shared" ] && echo "$h"; done; }

log "=== remove-apps.sh start (dry-run=$DRY_RUN purge-profiles=$PURGE_PROFILES) ==="

############ CrashPlan ############
log "--- CrashPlan ---"
# Stop services first so files aren't recreated
for plist in /Library/LaunchDaemons/*[Cc]rash[Pp]lan*.plist /Library/LaunchDaemons/*[Cc]ode42*.plist \
             /Library/LaunchAgents/*[Cc]rash[Pp]lan*.plist /Library/LaunchAgents/*[Cc]ode42*.plist; do
  [ -e "$plist" ] || continue
  log "Unloading $plist"
  run launchctl bootout system "$plist" 2>/dev/null
  remove_path "$plist"
done
run pkill -f CrashPlan 2>/dev/null   # -f: macOS truncates process names to 15 chars

remove_path "/Applications/CrashPlan.app"
remove_path "/Library/Application Support/CrashPlan"
remove_path "/Library/Logs/CrashPlan"
remove_path "/Library/Caches/CrashPlan"
forget_pkgs 'crashplan|code42'
for h in $(user_homes); do
  remove_path "$h/Library/Application Support/CrashPlan"
  remove_path "$h/Library/Logs/CrashPlan"
  remove_path "$h/Library/Caches/CrashPlan"
  remove_path "$h/Library/Caches/com.crashplan.app"
  remove_path "$h/Library/Preferences/com.crashplan.app.plist"
done

############ Firefox ############
log "--- Firefox ---"
run pkill -x firefox 2>/dev/null
remove_path "/Applications/Firefox.app"
forget_pkgs '^org\.mozilla\.firefox'
for h in $(user_homes); do
  remove_path "$h/Library/Caches/Firefox"
  remove_path "$h/Library/Caches/Mozilla"
  remove_path "$h/Library/Preferences/org.mozilla.firefox.plist"
  remove_path "$h/Library/Saved Application State/org.mozilla.firefox.savedState"
  if [ "$PURGE_PROFILES" -eq 1 ]; then
    remove_path "$h/Library/Application Support/Firefox"
  elif [ -d "$h/Library/Application Support/Firefox" ]; then
    log "Keeping Firefox profile in $h (--keep-profiles was set)"
  fi
done

############ Verify ############
log "--- Verify ---"
fail=0
for p in /Applications/CrashPlan.app /Applications/Firefox.app "/Library/Application Support/CrashPlan"; do
  if [ -e "$p" ]; then log "STILL PRESENT: $p"; fail=1; fi
done
if pgrep -il 'crashplan|firefox' >/dev/null 2>&1; then log "STILL RUNNING: $(pgrep -il 'crashplan|firefox' | tr '\n' ' ')"; fail=1; fi
[ "$DRY_RUN" -eq 1 ] && fail=0
if [ "$DRY_RUN" -eq 1 ]; then log "=== dry run complete, nothing changed ==="
elif [ "$fail" -eq 0 ]; then log "=== done: clean ==="
else log "=== done: items remain, see above ==="; fi
exit "$fail"
