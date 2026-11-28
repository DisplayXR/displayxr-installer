#!/usr/bin/env bash
# audit-pkg-signatures.sh — will Apple's notary service accept this .pkg?
#
# Notarization rejects a package if ANY Mach-O inside it lacks a Developer ID
# Application signature, the hardened runtime, or a secure timestamp. The
# bundle re-wraps component .pkgs that each repo signs (or not) at its own
# release, so one ad-hoc-signed demo makes the whole bundle un-notarizable.
# This checks every Mach-O in every component BEFORE a notary round trip, and
# names the component + file that would be rejected.
#
# Usage: audit-pkg-signatures.sh [--passing-out <file>] <pkg>...
#   <pkg> may be a product archive (the bundle: each embedded component is
#   audited) or a flat component .pkg (audited as one component).
#   --passing-out <file>  append the path of every <pkg> argument whose
#                         components ALL pass (used to build a notarization
#                         probe from the signable components).
#
# Output: one line per component —
#   OK   <pkg>:<component>  <n> Mach-O, all Developer ID + hardened + timestamp
#   FAIL <pkg>:<component>  <k>/<n> Mach-O not notarizable
#   followed by up to 20 "  - <path>: <reason>" lines per failing component.
# Exit: 0 every component passes, 1 at least one fails, 2 usage error.
#
# Read-only: expands into a temp dir that is deleted on exit. macOS only.
set -euo pipefail

PASSING_OUT=""
PKGS=()
while [ $# -gt 0 ]; do
    case "$1" in
        --passing-out) PASSING_OUT="${2:?}"; shift 2 ;;
        -h|--help) sed -n '2,24p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) PKGS+=("$1"); shift ;;
    esac
done
[ ${#PKGS[@]} -gt 0 ] || { echo "usage: $0 [--passing-out <file>] <pkg>..." >&2; exit 2; }

WORK="$(mktemp -d "${RUNNER_TEMP:-${TMPDIR:-/tmp}}/pkg-audit.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT

# Reason a single Mach-O would be rejected, or nothing when it is fine.
reject_reason() {
    local info
    info="$(codesign -dvv "$1" 2>&1 || true)"
    if grep -q 'code object is not signed' <<<"$info"; then echo "not signed"; return; fi
    if grep -q '^Signature=adhoc' <<<"$info"; then echo "ad-hoc signature"; return; fi
    grep -q '^Authority=Developer ID Application' <<<"$info" || { echo "not a Developer ID Application signature"; return; }
    grep -q 'flags=.*runtime' <<<"$info" || { echo "no hardened runtime"; return; }
    grep -q '^Timestamp=' <<<"$info" || { echo "no secure timestamp"; return; }
}

# audit_component <label> <expanded-component-dir> → 0 ok / 1 fail
audit_component() {
    local label="$1" dir="$2" f r total=0 bad=0 lines=""
    while IFS= read -r -d '' f; do
        file -b "$f" 2>/dev/null | grep -q 'Mach-O' || continue
        total=$((total + 1))
        r="$(reject_reason "$f")"
        if [ -n "$r" ]; then
            bad=$((bad + 1))
            [ "$bad" -le 20 ] && lines+="  - ${f#"$dir"/Payload/}: $r"$'\n'
        fi
    done < <(find "$dir" -type f -print0)
    if [ "$bad" -eq 0 ]; then
        echo "OK   $label  $total Mach-O, all Developer ID + hardened + timestamp"
        return 0
    fi
    echo "FAIL $label  $bad/$total Mach-O not notarizable"
    printf '%s' "$lines"
    [ "$bad" -le 20 ] || echo "  - … and $((bad - 20)) more"
    return 1
}

rc=0
i=0
for pkg in "${PKGS[@]}"; do
    [ -f "$pkg" ] || { echo "ERROR: no such package: $pkg" >&2; exit 2; }
    i=$((i + 1))
    x="$WORK/$i"
    pkgutil --expand-full "$pkg" "$x" >/dev/null
    name="$(basename "$pkg")"
    pkg_ok=1
    comps=()
    while IFS= read -r d; do [ -n "$d" ] && comps+=("$d"); done \
        < <(find "$x" -mindepth 1 -maxdepth 1 -type d -name '*.pkg' | sort)
    if [ ${#comps[@]} -eq 0 ]; then
        audit_component "$name" "$x" || pkg_ok=0
    else
        for d in "${comps[@]}"; do
            audit_component "$name:$(basename "$d")" "$d" || pkg_ok=0
        done
    fi
    if [ "$pkg_ok" -eq 1 ]; then
        [ -n "$PASSING_OUT" ] && echo "$pkg" >> "$PASSING_OUT"
    else
        rc=1
    fi
done
exit "$rc"
