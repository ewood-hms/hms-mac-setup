#!/bin/bash
# install-apps.sh - installs Firefox, Chrome, VLC, Zoom, Dropbox, Slack and CrashPlan.
# Downloads from the vendor, verifies the code signature (and Team ID where
# known), installs with built-in tools, and logs. Safe to rerun: apps that are
# already in /Applications are skipped.
#
# Usage: sudo ./install-apps.sh [--dry-run]
set -u

DRY_RUN=0
for arg in "$@"; do
  case "$arg" in
    --dry-run) DRY_RUN=1 ;;
    *) echo "Unknown option: $arg" >&2; exit 2 ;;
  esac
done
[ "$(id -u)" -eq 0 ] || { echo "Run with sudo." >&2; exit 1; }

LOG=/var/log/mac-setup.log
log() { echo "$(date '+%F %T') $*" | tee -a "$LOG"; }

############ CONFIG ############
# CrashPlan: the installer comes from YOUR organization's CrashPlan console
# (it carries your deployment URL / registration). Fill these in.
CRASHPLAN_URL="https://console.us2.crashplan.com/api/v3/download/agent/macos"
CRASHPLAN_KIND="auto"   # auto = detect pkg vs dmg after download
CRASHPLAN_TEAM_ID="UGHXR79U6M"  # CrashPlan Group, LLC (seen in install log)

# Vendor Developer Team IDs (checked against each app's signature).
FIREFOX_TEAM="43AQ936H96"
CHROME_TEAM="EQHXZ8M8AV"
ZOOM_TEAM="BJ4HAAB9B3"
DROPBOX_TEAM="G7HH3F8CAK"
VLC_TEAM="75GAHG3SZQ"
SLACK_TEAM="BQR82RBBHL"
################################

ARCH="$(uname -m)"
FAILED=""
SKIPPED=""

# Check a signed .app: valid signature, and Team ID matches if one is given.
check_app() {
  local app="$1" want="$2" got err
  err="$(codesign --verify --deep --strict "$app" 2>&1)" || { log "  signature INVALID: $app"; log "  codesign said: $err"; return 1; }
  got="$(codesign -dv "$app" 2>&1 | sed -n 's/^TeamIdentifier=//p')"
  log "  signed by Team ID: ${got:-none}"
  [ -n "$got" ] || return 1
  [ -z "$want" ] || [ "$got" = "$want" ] || { log "  Team ID mismatch (expected $want)"; return 1; }
  return 0
}

# Check a signed .pkg the same way.
check_pkg() {
  local pkg="$1" want="$2" out
  out="$(pkgutil --check-signature "$pkg" 2>&1)" || { log "  pkg signature INVALID"; return 1; }
  echo "$out" | grep -q 'Developer ID Installer' || { log "  pkg not signed with a Developer ID"; return 1; }
  log "  $(echo "$out" | grep -m1 'Developer ID Installer' | sed 's/^ *[0-9]*\. *//')"
  [ -z "$want" ] || echo "$out" | grep -q "($want)" || { log "  Team ID mismatch (expected $want)"; return 1; }
  return 0
}

# install_app <label> <url> <pkg|dmg> <App Name.app> <team-id>
install_app() {
  local label="$1" url="$2" kind="$3" appname="$4" team="$5"
  local dest="/Applications/$appname" work file mnt src pkgsrc

  if [ -d "$dest" ]; then log "$label: already installed, skipping"; return 0; fi
  if [ -z "$url" ]; then log "$label: no download URL - SKIPPED"; SKIPPED="$SKIPPED $label"; return 0; fi
  if [ "$DRY_RUN" -eq 1 ]; then log "DRY-RUN: would install $label from $url"; return 0; fi

  work="$(mktemp -d /tmp/macsetup.XXXXXX)" || { FAILED="$FAILED $label"; return 1; }
  file="$work/download.${kind}"
  log "$label: downloading"
  if ! curl -fsL --retry 3 --retry-delay 2 --connect-timeout 20 -o "$file" "$url"; then
    log "$label: DOWNLOAD FAILED ($url)"; FAILED="$FAILED $label"; rm -rf "$work"; return 1
  fi

  if [ "$kind" = "auto" ]; then
    if [ "$(head -c4 "$file" 2>/dev/null)" = "xar!" ]; then kind="pkg"; else kind="dmg"; fi
    mv "$file" "$work/download.$kind"; file="$work/download.$kind"
    log "$label: detected $kind"
  fi

  if [ "$kind" = "pkg" ]; then
    check_pkg "$file" "$team" || { FAILED="$FAILED $label"; rm -rf "$work"; return 1; }
    log "$label: installing pkg"
    installer -pkg "$file" -target / >>"$LOG" 2>&1 || { log "$label: INSTALLER FAILED"; FAILED="$FAILED $label"; rm -rf "$work"; return 1; }
  else
    mnt="$work/mnt"; mkdir -p "$mnt"
    echo Y | hdiutil attach -nobrowse -readonly -noverify -mountpoint "$mnt" "$file" >/dev/null 2>&1 \
      || { log "$label: could not mount dmg"; FAILED="$FAILED $label"; rm -rf "$work"; return 1; }
    src="$(find "$mnt" -maxdepth 2 -name "$appname" -type d 2>/dev/null | head -1)"
    if [ -z "$src" ]; then
      # Some vendors (CrashPlan) ship a .pkg inside the dmg instead of an app.
      pkgsrc="$(find "$mnt" -maxdepth 2 -name '*.pkg' -type f 2>/dev/null | head -1)"
      if [ -n "$pkgsrc" ]; then
        log "$label: dmg contains installer: $(basename "$pkgsrc")"
        if check_pkg "$pkgsrc" "$team" && installer -pkg "$pkgsrc" -target / >>"$LOG" 2>&1; then
          hdiutil detach "$mnt" -quiet; rm -rf "$work"
          if [ -d "$dest" ]; then log "$label: installed OK"; return 0; fi
          log "$label: not found at $dest after install"; FAILED="$FAILED $label"; return 1
        fi
        log "$label: pkg check or install FAILED"
        hdiutil detach "$mnt" -quiet; FAILED="$FAILED $label"; rm -rf "$work"; return 1
      fi
      log "$label: '$appname' not found in dmg. Contents: $(ls "$mnt" | tr '\n' ' ')"
      hdiutil detach "$mnt" -quiet; FAILED="$FAILED $label"; rm -rf "$work"; return 1
    fi
    if ! check_app "$src" "$team"; then
      # Some vendors (Dropbox) ship files with leftover Finder metadata that
      # strict verification rejects. Retry on a clean copy with that stripped;
      # the signature and Team ID must still pass on the clean copy.
      log "$label: retrying check on a clean copy (stripping extended attributes)"
      mkdir -p "$work/stage"
      if ditto --noextattr --norsrc "$src" "$work/stage/$appname" && check_app "$work/stage/$appname" "$team"; then
        src="$work/stage/$appname"
      else
        hdiutil detach "$mnt" -quiet; FAILED="$FAILED $label"; rm -rf "$work"; return 1
      fi
    fi
    log "$label: copying to /Applications"
    ditto "$src" "$dest" || { log "$label: COPY FAILED"; hdiutil detach "$mnt" -quiet; FAILED="$FAILED $label"; rm -rf "$work"; return 1; }
    hdiutil detach "$mnt" -quiet
  fi
  rm -rf "$work"

  if [ -d "$dest" ]; then log "$label: installed OK"; else log "$label: not found at $dest after install"; FAILED="$FAILED $label"; return 1; fi
}

# Latest VLC universal dmg, read from VideoLAN's download index.
vlc_url() {
  local base="https://get.videolan.org/vlc/last/macosx/" f
  f="$(curl -fsL --retry 3 "$base" 2>/dev/null | grep -o 'vlc-[0-9][0-9.]*-universal\.dmg' | head -1)"
  [ -n "$f" ] && echo "$base$f"
}

# Apple silicon vs Intel variants where the vendor splits them.
if [ "$ARCH" = "arm64" ]; then
  ZOOM_URL="https://zoom.us/client/latest/zoomusInstallerFull.pkg?archType=arm64"
  DROPBOX_URL="https://www.dropbox.com/download?plat=mac&full=1&arch=arm64"
else
  ZOOM_URL="https://zoom.us/client/latest/zoomusInstallerFull.pkg"
  DROPBOX_URL="https://www.dropbox.com/download?plat=mac&full=1"
fi

log "=== install-apps.sh start (dry-run=$DRY_RUN arch=$ARCH) ==="
install_app "Firefox"   "https://download.mozilla.org/?product=firefox-latest-ssl&os=osx&lang=en-US" dmg "Firefox.app" "$FIREFOX_TEAM"
install_app "Chrome"    "https://dl.google.com/chrome/mac/universal/stable/GGRO/googlechrome.dmg"     dmg "Google Chrome.app" "$CHROME_TEAM"
install_app "VLC"       "$(vlc_url)"                                                                  dmg "VLC.app" "$VLC_TEAM"
install_app "Zoom"      "$ZOOM_URL"                                                                   pkg "zoom.us.app" "$ZOOM_TEAM"
install_app "Dropbox"   "$DROPBOX_URL"                                                                dmg "Dropbox.app" "$DROPBOX_TEAM"
install_app "Slack"     "https://slack.com/ssb/download-osx-universal"                                dmg "Slack.app" "$SLACK_TEAM"
install_app "CrashPlan" "$CRASHPLAN_URL" "$CRASHPLAN_KIND" "CrashPlan.app" "$CRASHPLAN_TEAM_ID"

log "--- Summary ---"
[ -z "$SKIPPED" ] || log "Skipped:$SKIPPED"
if [ -n "$FAILED" ]; then log "FAILED:$FAILED"; exit 1; fi
log "=== done ==="
