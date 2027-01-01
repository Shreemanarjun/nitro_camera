#!/usr/bin/env bash
# Android consumer regression test for the published plugin package.
#
# Creates a throwaway Flutter app and builds it twice:
#   1. with OLD_VERSION from pub.dev, populating the project build cache;
#   2. with the package under test, WITHOUT `flutter clean`.
#
# The second build catches stale Kotlin incremental-cache failures when the
# pub-cache path changes between versions (for example 0.0.5 -> 0.0.7 failed
# with `Unresolved reference 'PhotoOutput'` in CameraSession.kt), and fails if
# the package triggers Flutter's "plugins that apply Kotlin Gradle Plugin
# (KGP)" warning.
#
# Usage:
#   tool/android_consumer_test.sh
#       Tests the current checkout (new path dependency) after building 0.0.5.
#   tool/android_consumer_test.sh --new-version 0.0.7
#       Tests a published version instead of the checkout.
#   tool/android_consumer_test.sh --old-version 0.0.5 --new-version 0.0.7
#   tool/android_consumer_test.sh --keep
#
# Requires flutter, an Android SDK, and network access for pub.dev.

set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OLD_VERSION="0.0.5"
NEW_VERSION=""
NEW_PATH="$ROOT"
KEEP=0

usage() {
  sed -n '1,25p' "$0" | sed 's/^# \{0,1\}//'
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    --old-version)
      OLD_VERSION="${2:?--old-version needs a version}"
      shift 2
      ;;
    --new-version)
      NEW_VERSION="${2:?--new-version needs a version}"
      NEW_PATH=""
      shift 2
      ;;
    --new-path)
      NEW_PATH="${2:?--new-path needs a directory}"
      NEW_VERSION=""
      shift 2
      ;;
    --keep)
      KEEP=1
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "unknown argument: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
done

if ! command -v flutter >/dev/null 2>&1; then
  echo "flutter is required on PATH" >&2
  exit 1
fi
if [ -n "$NEW_PATH" ]; then
  if [ ! -f "$NEW_PATH/pubspec.yaml" ]; then
    echo "--new-path must point at the nitro_camera package root: $NEW_PATH" >&2
    exit 1
  fi
  NEW_VERSION="$(awk '/^version:/ { print $2; exit }' "$NEW_PATH/pubspec.yaml")"
fi
if [ -z "$NEW_VERSION" ]; then
  echo "could not determine the new nitro_camera version" >&2
  exit 1
fi

WORK="$(mktemp -d "${TMPDIR:-/tmp}/nitro_camera_consumer_test.XXXXXX")"
cleanup() {
  if [ "$KEEP" -eq 1 ]; then
    echo "kept: $WORK"
  else
    rm -rf "$WORK"
  fi
}
trap cleanup EXIT

cd "$WORK"
flutter create --platforms=android --org dev.nitrocamera.consumer --project-name nitro_camera_consumer_test . >/dev/null

python3 - "$OLD_VERSION" "$NEW_VERSION" "${NEW_PATH:-}" <<'PY'
import re
import sys
from pathlib import Path

old_version, new_version, new_path = sys.argv[1:4]
pubspec = Path("pubspec.yaml")
text = pubspec.read_text()
text = re.sub(
    r"(?m)^dependencies:\n",
    "dependencies:\n  nitro: ^1.1.0\n  nitro_camera: %s\n" % old_version,
    text,
    count=1,
)
text += "\ndependency_overrides:\n  nitro: 1.1.0\n"
pubspec.write_text(text)
Path("newVersion.txt").write_text(new_version)
Path("newPath.txt").write_text(new_path)
PY

echo "== building old nitro_camera $OLD_VERSION (creates build cache) =="
flutter pub get >/dev/null
flutter build apk --debug 2>&1 | tee old-build.log | tail -3

python3 - <<'PY'
import re
from pathlib import Path

new_version = Path("newVersion.txt").read_text()
new_path = Path("newPath.txt").read_text()
pubspec = Path("pubspec.yaml")
text = pubspec.read_text()
text = re.sub(
    r"(?m)^  nitro_camera: .*$",
    "  nitro_camera: " + new_version,
    text,
    count=1,
)
if new_path:
    text += f"  nitro_camera:\n    path: {new_path}\n"
pubspec.write_text(text)
PY

echo "== building new nitro_camera $NEW_VERSION without cleaning =="
flutter pub get >/dev/null
set +e
flutter build apk --debug 2>&1 | tee new-build.log | tail -20
status=${PIPESTATUS[0]}
set -e
if [ "$status" -ne 0 ]; then
  echo "FAIL: incremental Android build of nitro_camera $NEW_VERSION failed" >&2
  if grep -q "Unresolved reference 'PhotoOutput'" new-build.log; then
    echo "  reproduced: Unresolved reference 'PhotoOutput' in CameraSession.kt" >&2
  fi
  exit 1
fi
if grep -q "applies Kotlin Gradle Plugin (KGP)" new-build.log; then
  echo "FAIL: nitro_camera $NEW_VERSION triggers Flutter's KGP migration warning" >&2
  exit 1
fi

echo "PASS: nitro_camera $NEW_VERSION builds incrementally on Android without KGP warning"
