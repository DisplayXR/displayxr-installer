#!/usr/bin/env python3
"""Regenerate the install-page component logos for the Windows bundle.

installer/windows/assets/logos/<key>.png  (source art, RGBA, 256 or 512 px)
  -> installer/windows/assets/logos/bmp/<key>.bmp  (LOGO_PX square, 24-bit)

The BMPs are committed, so a bundle build needs neither Python nor this script;
run it only after changing a source PNG (dev box, needs Pillow):

    python3 scripts/make_logo_bmps.py          # rewrite every BMP
    python3 scripts/make_logo_bmps.py --check  # exit 1 if a BMP is stale

Why pre-flattened 24-bit BMPs: a Win32 static control (what the .nsi draws the
logo in) shows a plain bitmap and ignores alpha, so the art is composited here
onto the page's background colour. Compositing BEFORE the downscale keeps the
anti-aliased rounded corners smooth, with no dark fringe or jagged edge.

LOGO_PX and PAGE_BG must match the .nsi (the 48x44 DLU logo box, and the page's
COLOR_BTNFACE, 240,240,240 on Windows 10 and 11).

Every source PNG is the component's own existing art (DisplayXR org repos, as of
2026-12-09); none was drawn for the bundle:

  displayxr.png            displayxr-runtime   assets/displayxr_app.ico (256 px)
                           -- the neutral logo, and the runtime's
  displayxr-shell.png      displayxr-shell-pvt src/assets/displayxr-shell.ico (256 px)
  mcp-tools.png            displayxr-mcp       assets/displayxr_app.ico (256 px)
  leia-sr.png              displayxr-leia-plugin
                           packaging/linux/hicolor/512x512/apps/displayxr-leia-plugin.png
  leia-conversion.png      displayxr-leia-conversion
                           packaging/linux/hicolor/512x512/apps/displayxr-leia-conversion.png
  open-conversion.png      displayxr-conversion-open
                           installer/assets/conversion/displayxr-conversion.ico (256 px)
  open-conversion-model-builder.png
                           displayxr-conversion-open
                           installer/assets/modelbuilder/modelbuilder.ico (256 px)
  splat-viewer.png         displayxr-demo-gaussiansplat windows/displayxr/gaussian_splatting_icon.png
  model-viewer.png         displayxr-demo-modelviewer   windows/displayxr/model_viewer_icon.png
  media-player.png         displayxr-demo-mediaplayer   displayxr/icon.png
  avatar.png               displayxr-demo-avatar        windows/displayxr/avatar_icon.png
  earthview.png            displayxr-demo-earthview     windows/displayxr/earthview_icon.png
  browser.png              displayxr-browser-pvt branding/icons/kit/product_logo_256.png
                           -- the brand art its installer icon and chrome.exe are built from
  hands.png                displayxr-ultraleap installer/assets/displayxr-hands.ico (256 px)
                           -- a generic hand glyph; no bundle row uses it yet

The demo PNGs are the 512 px 2D logos their displayxr.json manifests name.
File names are catalog ids where the component has one, because the .nsi's
CatalogDemoSection picks the logo by catalog id.
"""

import argparse
import io
import pathlib
import sys

from PIL import Image

LOGO_PX = 72
PAGE_BG = (240, 240, 240)

ROOT = pathlib.Path(__file__).resolve().parent.parent
SRC = ROOT / "installer" / "windows" / "assets" / "logos"
OUT = SRC / "bmp"


def render(png: pathlib.Path) -> bytes:
    art = Image.open(png).convert("RGBA")
    flat = Image.new("RGBA", art.size, PAGE_BG + (255,))
    flat.alpha_composite(art)
    small = flat.convert("RGB").resize((LOGO_PX, LOGO_PX), Image.Resampling.LANCZOS)
    buf = io.BytesIO()
    small.save(buf, format="BMP")  # 24-bit, no timestamp: byte-stable
    return buf.getvalue()


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--check", action="store_true", help="report stale BMPs, write nothing")
    args = ap.parse_args()

    OUT.mkdir(exist_ok=True)
    pngs = sorted(SRC.glob("*.png"))
    stale = []
    for png in pngs:
        bmp = OUT / (png.stem + ".bmp")
        data = render(png)
        if bmp.exists() and bmp.read_bytes() == data:
            continue
        stale.append(bmp.name)
        if not args.check:
            bmp.write_bytes(data)
    orphans = sorted(p.name for p in OUT.glob("*.bmp") if not (SRC / (p.stem + ".png")).exists())
    if args.check:
        for name in stale:
            print(f"stale: {name}")
        for name in orphans:
            print(f"no source PNG: {name}")
        return 1 if stale or orphans else 0
    for name in stale:
        print(f"wrote {name}")
    for name in orphans:
        print(f"WARNING: {name} has no source PNG")
    print(f"{len(pngs)} logos, {LOGO_PX}x{LOGO_PX}, on {PAGE_BG}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
