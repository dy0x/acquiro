#!/usr/bin/env bash
set -euo pipefail

if [[ "${1:-}" == "--help" || "${1:-}" == "-h" ]]; then
  echo "Usage: $0 [device-id]"
  echo "Pull the current branch from origin, then run a release build on your iPhone."
  echo "Device: argument > IPHONE_DEVICE_ID > 00008150-000C09C92693401C"
  exit 0
fi

if (( $# > 1 )); then
  echo "Usage: $0 [device-id]" >&2
  exit 1
fi

if [[ "$(uname -s)" != "Darwin" ]]; then
  echo "Run this script on your Mac with Flutter and Xcode installed." >&2
  exit 1
fi

command -v git >/dev/null
command -v flutter >/dev/null

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$repo_dir"

branch="$(git symbolic-ref --quiet --short HEAD)" || {
  echo "Check out a branch before running this script." >&2
  exit 1
}

if [[ -n "$(git status --porcelain)" ]]; then
  echo "Commit or stash local changes before pulling." >&2
  exit 1
fi

device_id="${1:-${IPHONE_DEVICE_ID:-00008150-000C09C92693401C}}"
echo "Pulling $branch from GitHub..."
git pull --ff-only origin "$branch"
flutter pub get
echo "Running release build on $device_id. Use 'flutter devices' to find another device ID."
exec flutter run --release -d "$device_id"
