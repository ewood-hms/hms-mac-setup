#!/bin/bash
# setup.sh - one command: remove the broken apps, then install the right ones.
# Usage:  bash setup.sh            (do it)
#         bash setup.sh --dry-run  (show what would happen, change nothing)
DIR="$(cd "$(dirname "$0")" && pwd)"

if [ "$(uname)" != "Darwin" ]; then
  echo "This only works on a Mac."; exit 1
fi

# Zip downloads lose the "executable" setting; put it back.
chmod +x "$DIR/remove-apps.sh" "$DIR/install-apps.sh" 2>/dev/null

# Needs admin rights. If not already root, ask for the password and rerun.
if [ "$(id -u)" -ne 0 ]; then
  echo "This needs your Mac's admin password."
  echo "Type it and press Enter. Nothing shows on screen while you type - that's normal."
  exec sudo bash "$DIR/setup.sh" "$@"
fi

if ! curl -fsI --max-time 10 https://www.apple.com >/dev/null 2>&1; then
  echo "WARNING: couldn't reach the internet. Downloads will probably fail."
fi

echo
echo "=== Step 1 of 2: removing CrashPlan and Firefox ==="
"$DIR/remove-apps.sh" "$@" || echo "Note: some leftovers were reported above. Continuing."

echo
echo "=== Step 2 of 2: installing apps ==="
"$DIR/install-apps.sh" "$@"
rc=$?

echo
if [ "$rc" -eq 0 ]; then
  echo "ALL DONE. Nothing failed."
else
  echo "SOMETHING FAILED (see the line starting with FAILED above)."
  echo "Send the last 40 lines of this file to the person who runs this repo:"
  echo "    tail -40 /var/log/mac-setup.log"
fi
exit "$rc"
