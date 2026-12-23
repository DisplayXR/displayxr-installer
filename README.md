# displayxr-installer

End-user meta-installer for [DisplayXR](https://github.com/DisplayXR/displayxr-runtime) — a single `.exe` / `.pkg` bundle that chains the OpenXR runtime, Shell, Leia SR plug-in (and, once the plug-in no longer carries it, the Leia conversion component), MCP Tools, and the open-model conversion provider into one guided install.

Tracks issue [`DisplayXR/displayxr-runtime#284`](https://github.com/DisplayXR/displayxr-runtime/issues/284).

## Download

| Platform | Download |
|---|---|
| macOS 13+ | [latest `.pkg`](https://github.com/DisplayXR/displayxr-installer/releases/latest) |
| Windows 10/11 | [latest `.exe`](https://github.com/DisplayXR/displayxr-installer/releases/latest) |
| Linux (Debian/Ubuntu amd64) | [latest `.tar.gz`](https://github.com/DisplayXR/displayxr-installer/releases/latest) — unpack, then `sudo ./install.sh` |
| Android 3D tablet (Lume Pad 2, Nubia Pad 3D, Lume Phone) | [latest `DisplayXR-Installer-<ver>.apk`](https://github.com/DisplayXR/displayxr-installer/releases/latest) — step by step: [Install DisplayXR on a Leia tablet](android-installer/README.md#install-displayxr-on-a-leia-tablet-lume-pad-2--nubia-pad-3d--lume-phone) |
| Android tablet bundle (offline, sideload/adb — testers) | [`displayxr-tablet-bundle.zip`](https://github.com/DisplayXR/displayxr-installer/releases/download/android-bundle-latest/displayxr-tablet-bundle.zip) — always the newest published bundle ([release page](https://github.com/DisplayXR/displayxr-installer/releases/tag/android-bundle-latest)) |

## One-time install warning (unsigned)

Version 1 of the bundle ships unsigned. SmartScreen / Gatekeeper show a one-time prompt on the bundle itself, then everything inside installs silently.

- **macOS:** right-click the downloaded `.pkg` → **Open** → click **Open** in the dialog. Apple requires this for unsigned installers — notarization is tracked in [`DisplayXR/displayxr-runtime#280`](https://github.com/DisplayXR/displayxr-runtime/issues/280).
- **Windows:** if SmartScreen shows "Windows protected your PC", click **More info** → **Run anyway**. Authenticode signing is tracked in [`DisplayXR/displayxr-runtime#281`](https://github.com/DisplayXR/displayxr-runtime/issues/281).

## What gets installed

| Component | macOS | Windows | Linux |
|---|---|---|---|
| DisplayXR Runtime | ✅ | ✅ | ✅ |
| DisplayXR Shell | ✅ (Apple silicon, macOS 15+) | ✅ | — |
| Leia SR Plug-in | ✅ (Apple silicon; greyed out while an installed runtime is older than the plug-in's floor) | ✅ | ✅ |
| Leia conversion (2D→3D conversion from the display maker) | — (no macOS build) | ⏳ from the first bundle whose Leia SR plug-in is ≥ 2.24.0 | ⏳ same rule |
| MCP Tools | ✅ (offered on the macOS versions its binary supports: 26+ for v0.6.1) | ✅ | — |
| Open Conversion provider (open-model 2D→3D) | — (no macOS build today) | ✅ | ⏳ ships a per-user tarball, not a `.deb` |
| Demos: DXR Splat Viewer, DXR Model Viewer, DXR Media Player | ✅ | ✅ | ✅ |
| Optional demos: DXR Avatar, DXR EarthView — offered **unticked** (ticked when already installed, so an install keeps updating) | ✅ embedded, unticked | ✅ **downloaded when ticked** (not embedded) | — not in the tarball; the README says where to get the `.deb`s |
| DXR Marble (marble maze game) — offered **unticked** | — (no macOS build) | ✅ **downloaded when ticked** (not embedded) | — (no Linux build) |
| DXR Play (shows the games on a PC in 3D) — offered **unticked**; the row appears once DXR Play has its first release | — (Windows app) | ✅ **downloaded when ticked** (not embedded) | — (Windows app) |
| DXR Model Builder (research preview, non-commercial) — **ticked by default**; skipped when current, skipped without an error when offline | — (no macOS build) | ✅ **downloaded when ticked** (not embedded) | — not in the tarball |

On macOS the Shell, the Leia SR plug-in and MCP Tools are ticked by default, as on Windows; a component whose binaries cannot run on the Mac is shown greyed out. Other components join the macOS bundle as they publish `.pkg` artifacts.

The exact version pins for each release live in [`versions.json`](versions.json) at the tagged commit.

### Optional demos: DXR Avatar and DXR EarthView

Available, not installed by default. On **Windows** the bundle does not carry them: ticking one makes
the bundle run the installed runtime's `dxr-get install avatar|earthview` after the runtime, which
downloads the signed installer from the demo's GitHub release through the signed DisplayXR Catalog,
checks its hash and Authenticode signer, and runs it silently — the same engine the runtime
installer's component page, the DisplayXR Dashboard (*Apps*) and `displayxr-cli catalog install` use.
Without a connection the bundle says so and finishes; the demo can be added later from any of those.
An already-installed copy shows ticked and is updated (to the catalog's version, never downgraded)
only when it is older than the bundle's pin; unticking it removes it, as for every component.
On **macOS** productbuild cannot download, so both stay embedded but start unticked unless already
installed. The **Linux** tarball leaves them out (`setup-displayxr --with-demos` still installs
them). The **Android** installer app lists them as boxes that start unticked; the adb tablet
bundle still carries them.

**DXR Marble** is a Windows row of the same kind (`dxr-get install marble`). It has no macOS or Linux
build; on Android it is installed by default.

**DXR Play** is a Windows row of the same kind (`dxr-get install dxr-play`), with one difference:
unticking it, or uninstalling the bundle, leaves an installed copy in place. Remove it from Windows'
installed apps.

**Uninstalling the Windows bundle** also deletes the component installers it downloaded
(`C:\ProgramData\DisplayXR\Downloads`, about 1 GB). It keeps the record of accepted licenses
(`C:\ProgramData\DisplayXR\Catalog` and `HKLM\SOFTWARE\DisplayXR\Catalog`), so a later install does not
ask for them again.

**DXR Model Builder (research preview)** is a third Windows row of the same kind, in the
*Conversion providers* group: ticked by default (skipped when current; skipped without an error when
the PC is offline), downloaded with
`dxr-get install open-conversion-model-builder`. It is a research item in the catalog, so nothing
installs it unless it is named — ticking the row names it. It builds research-only (non-commercial)
2D→3D models on the PC from their official files when asked, and builds nothing by itself. There is
no macOS build, and the Linux tarball does not carry it.

### Leia conversion: chained with the plug-in that stops carrying it

Up to its 2.23.x line the Leia SR plug-in installs the display maker's 2D→3D conversion provider itself. From plug-in 2.24.0 it does not, and the provider ships only as the separate **Leia conversion** component ([`displayxr-leia-conversion`](https://github.com/DisplayXR/displayxr-leia-conversion), pinned as `leia_conversion`). The bundle switches with the plug-in pin, in one step:

| `leia_plugin` pin | Bundle | Why |
|---|---|---|
| < v2.24.0 | does **not** chain `leia_conversion` (a build that tries fails) | that plug-in still writes the provider registration and would take it back from the component (Windows); the two `.deb`s conflict (Linux) |
| ≥ v2.24.0 | chains `leia_conversion`, and **requires** it | without it a display that had conversion loses it on upgrade |

On Windows it is the **DXR Leia Conversion** row under *Vendor plug-ins*: a sub-choice of *DXR Leia SR Plug-in* (unticking the plug-in unticks it), installed right after the plug-in. On Linux its `.deb` is installed in the same `apt-get` transaction as the plug-in's. It needs the Leia conversion runtime, which the display maker ships with its own installer. The bundle does not embed it. On Windows, when a Leia SR display is connected and the runtime is missing, the bundle asks the DisplayXR Catalog for it (`dxr-get ensure-for leia-conversion`: downloaded from the display maker's official release, hash and signature checked, installed under its own licence); an installed runtime, any build, is left alone, and nothing is downloaded on a PC without a Leia display. On Linux it is still installed separately. The rule lives in `scripts/leia_conversion_gate.ps1` / `scripts/lib/leia-conversion-gate.sh`; `scripts/check_bundle_coverage.ps1` holds the bundle to it in both states.

## Linux bundle

The Linux bundle is a `.tar.gz` containing the component `.deb`s + an `install.sh`:

```bash
tar -xzf DisplayXRBundle-*-linux-amd64.tar.gz
cd DisplayXRBundle-*-linux-amd64
sudo ./install.sh          # sudo ./uninstall.sh to remove
```

To verify a download first, grab `SHA256SUMS` from the same release page into the same folder and run:

```bash
sha256sum -c SHA256SUMS --ignore-missing   # checks only the assets you downloaded
```

`SHA256SUMS` covers every bundle asset (`.exe`, `.pkg`, `.tar.gz`, `.apk`); the `.exe` line matches the **signed** installer.

It installs the DisplayXR runtime + Leia SR display-processor plug-in (+ the Leia conversion component, [when the plug-in no longer carries it](#leia-conversion-chained-with-the-plug-in-that-stops-carrying-it)) with **zero environment variables** — the runtime registers the OpenXR ActiveRuntime and searches `/usr/lib/displayxr/plugins` by default. Without the **Leia SR runtime** (the commercial `leiasr-runtime` package, shipped separately by Leia — **not** in this bundle) apps run on the built-in sim-display fallback; install it and the Leia display processor claims the display automatically. `install.sh` detects it and guides you.

Demos are **not** included on Linux yet — they ship Windows `.exe` / macOS `.pkg` today but no Linux `.deb`. `build-bundle-linux.sh` already loops over them and will pull each one in automatically once its repo publishes a `*_amd64.deb` release asset (and `components.sh` gains its `DEB_LINUX` glob). Tracks [`DisplayXR/displayxr-runtime#781`](https://github.com/DisplayXR/displayxr-runtime/issues/781).

## Android installer APK

Android has no NSIS equivalent — an App Bundle or a set of split APKs describes exactly one app —
so the "one tappable artifact" job is done by an app. `DisplayXR-Installer-<ver>.apk` reads the same
`versions.json` pin matrix, downloads each pinned component from its GitHub release, installs them
in dependency order — on a 3D tablet, starting with the pinned vendor display services, which it
downloads from `updates.displayxr.org` and verifies against the vendor certificate it carries (on the
factory services DisplayXR runs but 3D does not work) — and then performs the post-install steps that
installing APKs does not do:
opening the runtime once (without which every OpenXR app dies at instance creation with
`XR_ERROR_RUNTIME_UNAVAILABLE`), and deep-linking to the runtime's "Display over other apps" switch
(without which see-through apps render on black while 3D keeps working).

The browser is **included by default** (untick its box to leave it out) and is refused unless the
runtime actually on the tablet is the pinned one — the mismatched pair renders all 3D content in the
browser black with no error on screen.

It is **not silent**: Android confirms each package separately unless the installer is a device owner
or a privileged system app. Full scope, the steps it cannot automate, and the failure states:
[`android-installer/README.md`](android-installer/README.md). Tracks
[#62](https://github.com/DisplayXR/displayxr-installer/issues/62).

## Developer install

Building DisplayXR from source or running a dev box? Use the runtime repo's orchestrator instead:

```bash
# macOS / Linux
git clone https://github.com/DisplayXR/displayxr-runtime
cd displayxr-runtime
./scripts/setup-displayxr.sh
```

```cmd
:: Windows (elevated)
git clone https://github.com/DisplayXR/displayxr-runtime
cd displayxr-runtime
scripts\setup-displayxr.bat
```

The end-user bundle in this repo is a thin wrapper that chains the same per-component installers via NSIS / `productbuild`.

## Building the bundle locally

```bash
# macOS
./scripts/build-bundle.sh --version v0.1.0-rc1
# → _out/DisplayXRBundle-0.1.0-rc1.pkg

# Windows
scripts\build-bundle.bat --version v0.1.0-rc1
:: → _out\DisplayXRBundle-0.1.0-rc1.exe
```

Both scripts read `versions.json`, fetch the per-component asset table from the runtime repo at the pinned `runtime` tag, download each component's installer from its GitHub Release, and assemble the bundle.

## Release flow

Releases are cut by manual `workflow_dispatch` on `.github/workflows/publish-bundle.yml`:

1. Bump `versions.json` in a PR (pinning each component to a specific tag).
2. Merge.
3. Run **Publish bundle** → enter the bundle tag (e.g. `v0.1.0`) → workflow builds both platforms in parallel and attaches `.exe` + `.pkg` to a new GitHub Release.

Not auto-triggered on component releases — that would be brittle (e.g., a runtime patch release shouldn't republish a bundle that wasn't compat-tested against the latest Shell).

## License

[Apache-2.0](LICENSE).
