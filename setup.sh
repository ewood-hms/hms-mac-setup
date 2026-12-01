#!/bin/bash
# setup.sh - run the whole thing: remove, then install.
# Usage: sudo ./setup.sh [--dry-run]
set -u
DIR="$(cd "$(dirname "$0")" && pwd)"
"$DIR/remove-apps.sh" "$@" || echo "remove-apps.sh reported leftovers; continuing" >&2
"$DIR/install-apps.sh" "$@"
