#!/usr/bin/env bash
# Build the DisplayXR end-user meta-installer .pkg for macOS.
#
# Reads versions.json, fetches the per-component asset table from
# displayxr-runtime at the pinned runtime tag, downloads each
# component's macOS .pkg (skipping components that don't ship one yet),
# extracts the embedded component .pkg(s) from each component's
# productbuild distribution, and re-wraps with our own Distribution.xml.
# Open Tracking is embedded as an unticked choice, and only when
# versions.json pins it (extract_tracking_open).
#
# Output: _out/DisplayXRBundle-<version>.pkg

set -euo pipefail

VERSION=""
KEEP_STAGE=0
while [[ $# -gt 0 ]]; do
    case "$1" in
        --version)
            VERSION="${2#v}"  # strip leading 'v' for productbuild --version
            shift 2
            ;;
        --keep-stage)
            KEEP_STAGE=1
            shift
            ;;
        -h|--help)
            cat <<EOF
Usage: $0 --version vX.Y.Z [--keep-stage]

Builds _out/DisplayXRBundle-X.Y.Z.pkg from the per-component .pkg
artifacts pinned in versions.json.

Options:
  --version vX.Y.Z   Bundle release version (required).
  --keep-stage       Keep _stage/ around after build for debugging.

Prerequisites: gh (authenticated), jq, productbuild, pkgutil.
EOF
            exit 0
            ;;
        *)
            echo "ERROR: unknown arg '$1'" >&2
            exit 1
            ;;
    esac
done

if [[ -z "$VERSION" ]]; then
    echo "ERROR: --version is required (e.g. --version v0.1.0)" >&2
    exit 1
fi

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
STAGE="$REPO_ROOT/_stage"
OUT_DIR="$REPO_ROOT/_out"

# Clean stage; preserve _out so prior builds remain inspectable.
rm -rf "$STAGE"
mkdir -p "$STAGE" "$OUT_DIR"

# 1. Source the component table from the pinned runtime tag.
export REPO_ROOT
# shellcheck source=scripts/lib/fetch-components.sh
source "$REPO_ROOT/scripts/lib/fetch-components.sh"

SHELL_TAG="$(jq -r '.shell' "$REPO_ROOT/versions.json")"
LEIA_TAG="$(jq -r '.leia_plugin' "$REPO_ROOT/versions.json")"
MCP_TAG="$(jq -r '.mcp_tools' "$REPO_ROOT/versions.json")"
OPENCONV_TAG="$(jq -r '.conversion_open' "$REPO_ROOT/versions.json")"
LEIACONV_TAG="$(jq -r '.leia_conversion // ""' "$REPO_ROOT/versions.json")"
# No pin until the component's first versions-bump lands (the runtime's
# COMPONENTS_AWAITING_FIRST_RELEASE): empty means "not chained", never an error.
TRACKING_TAG="$(jq -r '.tracking_open // ""' "$REPO_ROOT/versions.json")"
GAUSS_TAG="$(jq -r '.gauss_demo' "$REPO_ROOT/versions.json")"
MODELVIEWER_TAG="$(jq -r '.modelviewer_demo' "$REPO_ROOT/versions.json")"
MEDIAPLAYER_TAG="$(jq -r '.mediaplayer_demo' "$REPO_ROOT/versions.json")"
AVATAR_TAG="$(jq -r '.avatar_demo' "$REPO_ROOT/versions.json")"
EARTHVIEW_TAG="$(jq -r '.earthview_demo' "$REPO_ROOT/versions.json")"

cat <<EOF
==> DisplayXR bundle build
    bundle:      v$VERSION
    runtime:     $RUNTIME_TAG
    shell:       $SHELL_TAG
    leia_plugin: $LEIA_TAG
    mcp_tools:   $MCP_TAG
    conversion_open: $OPENCONV_TAG
    leia_conversion: ${LEIACONV_TAG:-<no pin>}
    tracking_open: ${TRACKING_TAG:-<no pin>}
    gauss_demo:  $GAUSS_TAG
    modelviewer: $MODELVIEWER_TAG
    mediaplayer: $MEDIAPLAYER_TAG
    avatar:      $AVATAR_TAG
    earthview:   $EARTHVIEW_TAG
EOF

# 2. Walk components; download any with a non-empty macOS asset glob and
#    extract embedded child .pkg(s) into $STAGE/components/.
COMPONENTS_DIR="$STAGE/components"
mkdir -p "$COMPONENTS_DIR"

CHOICE_LINES=""
CHOICES=""
PKG_REFS=""
# Installer JavaScript shared by the choices (emitted once, in a <script>).
DIST_SCRIPT=""

process_component() {
    local name="$1"
    local tag="$2"
    local repo glob sub pkg_file expanded

    repo="$(component_field "$name" REPO)"
    glob="$(component_field "$name" PKG_MACOS)"
    if [[ -z "$glob" ]]; then
        echo "==> [$name @ $tag] no macOS .pkg today — skipping"
        return 0
    fi

    sub="$STAGE/dl/$name"
    mkdir -p "$sub"
    echo "==> [$name @ $tag] downloading from $repo (pattern: $glob)"
    gh release download "$tag" --repo "$repo" --pattern "$glob" --dir "$sub"

    pkg_file="$(find "$sub" -maxdepth 1 -name '*.pkg' -type f | head -1)"
    if [[ -z "$pkg_file" || ! -f "$pkg_file" ]]; then
        echo "ERROR: no .pkg landed for $name in $sub" >&2
        exit 1
    fi

    # Each component's released .pkg is a productbuild distribution
    # with one or more component pkgs inside. pkgutil --expand turns
    # those into directory entries; --flatten gets us a re-usable .pkg
    # file we can hand to productbuild --package-path.
    #
    # IMPORTANT: pkgutil --expand / --flatten preserve ad-hoc signatures
    # on payload binaries — do NOT add install_name_tool or
    # codesign --remove-signature here. Regression of #279 (SIGKILL at
    # dlopen) is a real risk if signatures are stripped.
    expanded="$sub/expanded"
    pkgutil --expand "$pkg_file" "$expanded"

    case "$name" in
        runtime)
            extract_runtime "$expanded"
            ;;
        gauss_demo)
            extract_gauss_demo "$expanded"
            ;;
        modelviewer_demo)
            extract_modelviewer_demo "$expanded"
            ;;
        mediaplayer_demo)
            extract_mediaplayer_demo "$expanded"
            ;;
        avatar_demo)
            extract_avatar_demo "$expanded"
            ;;
        earthview_demo)
            extract_earthview_demo "$expanded"
            ;;
        tracking_open)
            extract_tracking_open "$expanded"
            ;;
        shell|leia_plugin|mcp_tools|conversion_open|leia_conversion)
            # Future: shell/leia-plugin/mcp/open-conversion/leia-conversion don't ship macOS .pkg today. When
            # they do, add extract_$name like extract_runtime — most
            # will look the same (one component .pkg inside, one
            # <choice>/<pkg-ref> pair).
            echo "WARN: $name has a macOS glob but no extraction rule yet — skipping"
            ;;
    esac
}

extract_runtime() {
    local expanded="$1"
    local comp_dir="$expanded/runtime.pkg"
    if [[ ! -d "$comp_dir" ]]; then
        echo "ERROR: runtime.pkg not found inside expanded runtime distribution" >&2
        echo "       (expected $comp_dir; check that the runtime release artifact is a productbuild distribution)" >&2
        exit 1
    fi
    local flat="$COMPONENTS_DIR/runtime.pkg"
    pkgutil --flatten "$comp_dir" "$flat"

    CHOICE_LINES+="        <line choice=\"runtime\"/>"$'\n'
    CHOICES+="    <choice id=\"runtime\" visible=\"true\" start_selected=\"true\" enabled=\"false\"
        title=\"DisplayXR Runtime\"
        description=\"OpenXR runtime with Vulkan compositor and MoltenVK. Installs to /Library/Application Support/DisplayXR/ and registers as the active OpenXR runtime.\">
        <pkg-ref id=\"com.displayxr.runtime\"/>
    </choice>
"
    PKG_REFS+="    <pkg-ref id=\"com.displayxr.runtime\" version=\"${RUNTIME_TAG#v}\" onConclusion=\"none\">runtime.pkg</pkg-ref>
"
}

# extract_gauss_demo: same shape as extract_runtime. The demo .pkg is a
# productbuild distribution with one component named gaussiansplat.pkg
# inside (identifier com.displayxr.gaussiansplat). The choice is
# user-toggleable (no enabled="false") because demos are opt-in unlike
# the runtime which is mandatory.
extract_gauss_demo() {
    local expanded="$1"
    local comp_dir="$expanded/gaussiansplat.pkg"
    if [[ ! -d "$comp_dir" ]]; then
        echo "ERROR: gaussiansplat.pkg not found inside expanded gauss_demo distribution" >&2
        echo "       (expected $comp_dir; check that the demo release artifact is a productbuild distribution)" >&2
        exit 1
    fi
    local flat="$COMPONENTS_DIR/gauss_demo.pkg"
    pkgutil --flatten "$comp_dir" "$flat"

    CHOICE_LINES+="        <line choice=\"gauss_demo\"/>"$'\n'
    CHOICES+="    <choice id=\"gauss_demo\" visible=\"true\" start_selected=\"true\"
        title=\"DXR Splat Viewer\"
        description=\"DisplayXR demo: real-time 3D Gaussian Splatting viewer for glasses-free 3D displays. Installs to /Applications. Optional.\">
        <pkg-ref id=\"com.displayxr.gaussiansplat\"/>
    </choice>
"
    PKG_REFS+="    <pkg-ref id=\"com.displayxr.gaussiansplat\" version=\"${GAUSS_TAG#v}\" onConclusion=\"none\">gauss_demo.pkg</pkg-ref>
"
}

# extract_modelviewer_demo: same shape as extract_gauss_demo. The demo .pkg
# is a productbuild distribution with one component named modelviewer.pkg
# inside (identifier com.displayxr.modelviewer). User-toggleable (opt-in demo).
extract_modelviewer_demo() {
    local expanded="$1"
    local comp_dir="$expanded/modelviewer.pkg"
    if [[ ! -d "$comp_dir" ]]; then
        echo "ERROR: modelviewer.pkg not found inside expanded modelviewer_demo distribution" >&2
        echo "       (expected $comp_dir; check that the demo release artifact is a productbuild distribution)" >&2
        exit 1
    fi
    local flat="$COMPONENTS_DIR/modelviewer_demo.pkg"
    pkgutil --flatten "$comp_dir" "$flat"

    CHOICE_LINES+="        <line choice=\"modelviewer_demo\"/>"$'\n'
    CHOICES+="    <choice id=\"modelviewer_demo\" visible=\"true\" start_selected=\"true\"
        title=\"DXR Model Viewer\"
        description=\"DisplayXR demo: glTF 2.0 PBR model viewer (.glb/.gltf) for glasses-free 3D displays. Installs to /Applications. Optional.\">
        <pkg-ref id=\"com.displayxr.modelviewer\"/>
    </choice>
"
    PKG_REFS+="    <pkg-ref id=\"com.displayxr.modelviewer\" version=\"${MODELVIEWER_TAG#v}\" onConclusion=\"none\">modelviewer_demo.pkg</pkg-ref>
"
}

# extract_mediaplayer_demo: same shape. Inner component is mediaplayer.pkg
# (identifier com.displayxr.mediaplayer). User-toggleable (opt-in demo).
extract_mediaplayer_demo() {
    local expanded="$1"
    local comp_dir="$expanded/mediaplayer.pkg"
    if [[ ! -d "$comp_dir" ]]; then
        echo "ERROR: mediaplayer.pkg not found inside expanded mediaplayer_demo distribution" >&2
        echo "       (expected $comp_dir; check that the demo release artifact is a productbuild distribution)" >&2
        exit 1
    fi
    local flat="$COMPONENTS_DIR/mediaplayer_demo.pkg"
    pkgutil --flatten "$comp_dir" "$flat"

    CHOICE_LINES+="        <line choice=\"mediaplayer_demo\"/>"$'\n'
    CHOICES+="    <choice id=\"mediaplayer_demo\" visible=\"true\" start_selected=\"true\"
        title=\"DXR Media Player\"
        description=\"DisplayXR demo: stereo 3D photo/video media player for glasses-free 3D displays. Installs to /Applications. Optional.\">
        <pkg-ref id=\"com.displayxr.mediaplayer\"/>
    </choice>
"
    PKG_REFS+="    <pkg-ref id=\"com.displayxr.mediaplayer\" version=\"${MEDIAPLAYER_TAG#v}\" onConclusion=\"none\">mediaplayer_demo.pkg</pkg-ref>
"
}

# extract_avatar_demo: same shape. Inner component is avatar.pkg
# (identifier com.displayxr.avatar). User-toggleable (opt-in demo).
# Unticked on a fresh install (David, 2026-11-30: Avatar and EarthView stay
# available but are not installed by default). start_selected is Installer
# JavaScript: ticked only when a receipt for the pkg-ref already exists
# (packageUpgradeAction is 'clean' when it does not), so a Mac that already has
# the demo keeps getting it updated by the bundle. A macOS installer never
# removes anything, so an unticked installed demo would just stay at its old
# version. productbuild cannot download, so the payload stays embedded here
# (Windows downloads it from the DisplayXR Catalog instead). Checked with
# `installer -showChoicesXML`: not installed -> 0, installed -> 1.
extract_avatar_demo() {
    local expanded="$1"
    local comp_dir="$expanded/avatar.pkg"
    if [[ ! -d "$comp_dir" ]]; then
        echo "ERROR: avatar.pkg not found inside expanded avatar_demo distribution" >&2
        echo "       (expected $comp_dir; check that the demo release artifact is a productbuild distribution)" >&2
        exit 1
    fi
    local flat="$COMPONENTS_DIR/avatar_demo.pkg"
    pkgutil --flatten "$comp_dir" "$flat"

    CHOICE_LINES+="        <line choice=\"avatar_demo\"/>"$'\n'
    CHOICES+="    <choice id=\"avatar_demo\" visible=\"true\" start_selected=\"my.choice.packageUpgradeAction != 'clean'\"
        title=\"DXR Avatar\"
        description=\"DisplayXR demo: see-through 3D avatar over the live screen for glasses-free 3D displays. Installs to /Applications. Optional, not installed by default.\">
        <pkg-ref id=\"com.displayxr.avatar\"/>
    </choice>
"
    PKG_REFS+="    <pkg-ref id=\"com.displayxr.avatar\" version=\"${AVATAR_TAG#v}\" onConclusion=\"none\">avatar_demo.pkg</pkg-ref>
"
}

# extract_earthview_demo: same shape. Inner component is earthview.pkg
# (identifier com.displayxr.earthview). User-toggleable (opt-in demo).
# Unticked unless already installed: see extract_avatar_demo.
extract_earthview_demo() {
    local expanded="$1"
    local comp_dir="$expanded/earthview.pkg"
    if [[ ! -d "$comp_dir" ]]; then
        echo "ERROR: earthview.pkg not found inside expanded earthview_demo distribution" >&2
        echo "       (expected $comp_dir; check that the demo release artifact is a productbuild distribution)" >&2
        exit 1
    fi
    local flat="$COMPONENTS_DIR/earthview_demo.pkg"
    pkgutil --flatten "$comp_dir" "$flat"

    CHOICE_LINES+="        <line choice=\"earthview_demo\"/>"$'\n'
    CHOICES+="    <choice id=\"earthview_demo\" visible=\"true\" start_selected=\"my.choice.packageUpgradeAction != 'clean'\"
        title=\"DXR EarthView\"
        description=\"DisplayXR demo: streaming 3D city viewer on Google Photorealistic 3D Tiles. Fly the world, or double-click a landmark to inspect and orbit it. Installs to /Applications. Needs a Google Map Tiles API key. Optional, not installed by default.\">
        <pkg-ref id=\"com.displayxr.earthview\"/>
    </choice>
"
    PKG_REFS+="    <pkg-ref id=\"com.displayxr.earthview\" version=\"${EARTHVIEW_TAG#v}\" onConclusion=\"none\">earthview_demo.pkg</pkg-ref>
"
}

# extract_tracking_open: DXR Open Tracking (displayxr-tracking-open), the open
# camera tracking provider. Inner component is open-tracking.pkg (identifier
# com.displayxr.tracking.open). It opens a camera, so it is OPT-IN: visible,
# user-toggleable and never ticked on a Mac that does not already have it.
#
# start_selected: ticked only when the provider is on disk now, so a Mac that
# has it keeps it in step with the runtime this bundle installs. The test is the
# provider's manifest (the runtime table's INSTALL_MARKER_MACOS), not the
# receipt as for Avatar / EarthView: a receipt outlives a removed component, and
# a camera component must not come back because of one.
#
# enabled: the component's preinstall refuses (exit 1) unless a receipt for a
# runtime >= its MIN already exists. In a product archive every preinstall runs
# before any payload lands and before any receipt is written, so on a Mac
# without that runtime the script would fail and take the WHOLE bundle install
# with it. The choice is therefore greyed out (and unticked) there; the runtime
# this bundle installs satisfies it on the next run. MIN is read from the
# component's own preinstall, so it cannot drift; a component without that line
# has no gate.
extract_tracking_open() {
    local expanded="$1"
    local comp_dir="$expanded/open-tracking.pkg"
    if [[ ! -d "$comp_dir" ]]; then
        echo "ERROR: open-tracking.pkg not found inside expanded tracking_open distribution" >&2
        echo "       (expected $comp_dir; check that the release artifact is a productbuild distribution)" >&2
        exit 1
    fi
    local flat="$COMPONENTS_DIR/tracking_open.pkg"
    pkgutil --flatten "$comp_dir" "$flat"

    local marker min_rt needs
    marker="$(component_field tracking_open INSTALL_MARKER_MACOS)"
    if [[ -z "$marker" || "$marker" == *"'"* || "$marker" == *"\\"* ]]; then
        echo "ERROR: tracking_open has no usable INSTALL_MARKER_MACOS in components.sh@$RUNTIME_TAG ('$marker')" >&2
        exit 1
    fi
    min_rt=""
    if [[ -f "$comp_dir/Scripts/preinstall" ]]; then
        min_rt="$(sed -n 's/^MIN="\([0-9][0-9.]*\)"[[:space:]]*$/\1/p' "$comp_dir/Scripts/preinstall" | head -1)"
        if [[ -z "$min_rt" ]]; then
            # A preinstall we cannot read a minimum from may still refuse, and a
            # refusal fails the whole bundle install: do not guess.
            echo "ERROR: open-tracking.pkg has a preinstall but no MIN=\"X.Y.Z\" line; cannot tell which runtime it needs" >&2
            exit 1
        fi
    fi
    if [[ -n "$min_rt" ]]; then
        needs=" Needs DisplayXR Runtime $min_rt or later already on this Mac: on a first install, run this installer again to add it."
    else
        needs=""
    fi
    echo "    tracking_open: marker '$marker', minimum installed runtime '${min_rt:-none}'"

    DIST_SCRIPT+="function dxrTrackingOpenAllowed() {
    var min = '${min_rt}';
    if (min == '') { return true; }
    var r = my.target.receiptForIdentifier('com.displayxr.runtime');
    if (!r || !r.version) { return false; }
    return system.compareVersions(String(r.version).split('-')[0], min) >= 0;
}
function dxrTrackingOpenPresent() {
    return system.files.fileExistsAtPath('${marker}');
}
"
    CHOICE_LINES+="        <line choice=\"tracking_open\"/>"$'\n'
    CHOICES+="    <choice id=\"tracking_open\" visible=\"true\"
        start_selected=\"dxrTrackingOpenAllowed() &amp;&amp; dxrTrackingOpenPresent()\"
        enabled=\"dxrTrackingOpenAllowed()\"
        title=\"DXR Open Tracking\"
        description=\"Viewer and hand tracking from a webcam, using open models. Uses the camera. Optional, not installed by default.${needs}\">
        <pkg-ref id=\"com.displayxr.tracking.open\"/>
    </choice>
"
    PKG_REFS+="    <pkg-ref id=\"com.displayxr.tracking.open\" version=\"${TRACKING_TAG#v}\" onConclusion=\"none\">tracking_open.pkg</pkg-ref>
"
}

process_component runtime     "$RUNTIME_TAG"
process_component shell       "$SHELL_TAG"
process_component leia_plugin "$LEIA_TAG"
process_component mcp_tools   "$MCP_TAG"
# Open-model conversion provider (ADR-053 P4): Windows .exe + Linux tarball
# today, no macOS .pkg, so this skips until the runtime table grows a
# PKG_MACOS glob for it.
process_component conversion_open "$OPENCONV_TAG"
# Leia conversion: chained from the first Leia SR plug-in release that no longer
# carries the conversion provider (scripts/lib/leia-conversion-gate.sh). It has
# no macOS build, so even then process_component skips it here; the call keeps
# the three platforms' component sets in step (check_bundle_coverage.ps1).
# shellcheck source=scripts/lib/leia-conversion-gate.sh
source "$REPO_ROOT/scripts/lib/leia-conversion-gate.sh"
gate_rc=0; leia_conversion_chained "$LEIA_TAG" || gate_rc=$?
case "$gate_rc" in
    0) process_component leia_conversion "$LEIACONV_TAG" ;;
    1) echo "==> [leia_conversion] not chained: leia_plugin $LEIA_TAG < v$LEIA_CONVERSION_MIN_PLUGIN still carries the conversion provider" ;;
    *) echo "ERROR: cannot decide whether to chain leia_conversion (see above)." >&2; exit 1 ;;
esac
# Open Tracking (opt-in, unticked: it opens a camera). The field `tracking_open`
# is not in versions.json until the component's first versions-bump lands, so no
# pin means "not chained" here, the same as setup-displayxr --with open-tracking.
if [[ -n "$TRACKING_TAG" ]]; then
    process_component tracking_open "$TRACKING_TAG"
else
    echo "==> [tracking_open] not chained: versions.json has no 'tracking_open' pin yet"
fi
# Demos go after core components in the install UI. All ship a macOS
# .pkg (gauss, model viewer, media player, avatar). process_component gracefully
# skips any whose runtime components.sh table has an empty PKG_MACOS glob,
# so calling it unconditionally is safe and keeps macOS in lockstep with
# the Windows bundle's demo set.
process_component gauss_demo       "$GAUSS_TAG"
process_component modelviewer_demo "$MODELVIEWER_TAG"
process_component mediaplayer_demo "$MEDIAPLAYER_TAG"
process_component avatar_demo      "$AVATAR_TAG"
process_component earthview_demo   "$EARTHVIEW_TAG"

if [[ -z "$CHOICE_LINES" ]]; then
    echo "ERROR: no components produced a macOS .pkg — nothing to bundle" >&2
    exit 1
fi

# 3. Emit Distribution.xml.
DIST_SCRIPT_BLOCK=""
if [[ -n "$DIST_SCRIPT" ]]; then
    DIST_SCRIPT_BLOCK="    <script><![CDATA[
${DIST_SCRIPT}]]></script>
"
fi
DIST="$STAGE/Distribution.xml"
cat > "$DIST" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<installer-gui-script minSpecVersion="2">
    <title>DisplayXR ${VERSION}</title>
    <organization>com.displayxr</organization>
    <os-version min="13.0"/>
    <license file="LICENSE"/>
    <welcome file="welcome.html"/>
    <background file="background.png" alignment="bottomleft" scaling="none"/>
    <background-darkAqua file="background-darkAqua.png" alignment="bottomleft" scaling="none"/>
    <choices-outline>
${CHOICE_LINES}    </choices-outline>
${CHOICES}${PKG_REFS}${DIST_SCRIPT_BLOCK}</installer-gui-script>
EOF

# 4. productbuild.
OUTPUT_PKG="$OUT_DIR/DisplayXRBundle-$VERSION.pkg"
echo "==> productbuild → $OUTPUT_PKG"
productbuild --distribution "$DIST" \
    --resources "$REPO_ROOT/installer/macos/resources" \
    --package-path "$COMPONENTS_DIR" \
    "$OUTPUT_PKG"

# 5. Sanity check: confirm the runtime payload survived the rewrap.
echo "==> payload verification"
PAYLOAD_FILES="$(pkgutil --payload-files "$OUTPUT_PKG" 2>/dev/null || true)"
if [[ -z "$PAYLOAD_FILES" ]]; then
    # productbuild distributions hide payload inside child pkgs; expand
    # to peek. This is just a regression guard, not a real install step.
    PEEK="$STAGE/verify"
    mkdir -p "$PEEK"
    pkgutil --expand "$OUTPUT_PKG" "$PEEK/bundle"
    PAYLOAD_FILES="$(pkgutil --payload-files "$PEEK/bundle/runtime.pkg" 2>/dev/null || true)"
fi
if ! echo "$PAYLOAD_FILES" | grep -q 'openxr_displayxr'; then
    echo "ERROR: runtime payload missing openxr_displayxr.dylib — bundle is broken" >&2
    exit 1
fi
if ! echo "$PAYLOAD_FILES" | grep -q '200-sim-display.json'; then
    echo "WARN: sim-display plug-in manifest not found in payload (may be a runtime-build regression)" >&2
fi

# 6. Clean up unless asked to keep.
if [[ "$KEEP_STAGE" -eq 0 ]]; then
    rm -rf "$STAGE"
fi

ls -lh "$OUTPUT_PKG"
echo "==> Done. Output: $OUTPUT_PKG"
