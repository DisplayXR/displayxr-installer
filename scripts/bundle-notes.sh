#!/usr/bin/env bash
# Print the install notes that go first in a bundle release.
#
#   scripts/bundle-notes.sh true|false
#
# true:  .github/release-notes/bundle.md as it is (the release carries the Android zip).
# false: the release has no Android zip, so the "Installing from a computer" paragraph names
#        the rolling android-bundle-latest download, not an asset this release does not have.
set -euo pipefail
src="$(cd "$(dirname "$0")/.." && pwd)/.github/release-notes/bundle.md"
case "${1:-}" in
  true) cat "$src" ;;
  false)
    awk '
      /^\*\*Installing from a computer instead/ {
        n++
        print "**Installing from a computer instead (adb, offline)?** This release has no Android zip of its own. Download the newest one, [`displayxr-tablet-bundle.zip`](https://github.com/DisplayXR/displayxr-installer/releases/download/android-bundle-latest/displayxr-tablet-bundle.zip), unzip it and follow `INSTALL.md` inside. Its versions can be older than the ones in this release."
        next
      }
      { print }
      END { if (n != 1) { print "bundle-notes: expected one \"Installing from a computer\" paragraph, found " n+0 > "/dev/stderr"; exit 1 } }
    ' "$src" ;;
  *) echo "usage: $0 true|false" >&2; exit 2 ;;
esac
