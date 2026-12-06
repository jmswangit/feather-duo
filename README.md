# Feather Duo

A custom standalone edition of [Feather](https://github.com/claration/Feather) engineered natively for **Apple's iPhone Duo** (5.4″ outer display & 7.6″ unfolded inner display), built against the **iOS 27.2 SDK**.

## What's New in v1.1.0

- **Built-in Duo SDK 27.1 Patcher (On-Device)**
  - Unlocks edge-to-edge native Duo layout on older IPAs built before iOS 27.1 directly during signing — no Mac, server, or injected dylib required.
  - Upgrades `arm64` Mach-O slices (`LC_BUILD_VERSION` / `LC_VERSION_MIN_IPHONEOS`, single-arch & fat) below 27.1 to `27.1.0` (`0x001B0100`), deduplicates repeated `LC_RPATH` entries while preserving offsets, rejects encrypted binaries, and verifies every edit post-patch.
  - Toggle per-app in Signing, enable by default in *Settings → Duo Display & Style*, or use **1-Tap "Export Duo-Patched IPA (27.1)"** right from Library.
- **Pre-Flight Duo Readiness Scorecard**
  - Displays declared SDK version, `UIApplicationSceneManifest` status, orientation support, and duplicate `LC_RPATH` count in Library Inspector, App Info, and Signing.
- **Duo Orientation & Full-Screen Unlocker**
  - Optional signing toggle that patches `Info.plist` (`UIRequiresFullScreen = false` + Portrait/Landscape orientations) for smooth resizing on the 7.6″ inner screen.
- **Fast Tweak (`.dylib` / `.deb`) Injection & Persistent Tweak Vault**
  - Inline **Tweaks & Dylibs** section directly on the main Signing screen (no digging into *Modify → Tweaks*).
  - **Recent Tweaks Vault:** Saves imported/dropped `.dylib` and `.deb` files on-device as 1-tap toggle pills for instant reuse across apps.
  - **1-Tap "Sign with Tweak…"** right from the Library context menu and unfolded Duo Inspector.
- **Full-Screen Split View Drag & Drop (Large IPA Hardened)**
  - Drag `.ipa`, `.tipa`, `.dylib`, or `.deb` files from Files or other Split View apps and drop anywhere on Feather Duo — hardened for >100 MB IPAs with in-place file loading and throttled unzip progress.
- **Batch Sign / Re-Sign Studio & Certificate Health Banner**
  - Select multiple apps in Edit mode (*Select All Signed / Imported*) and sign or re-sign in one queue.
  - Automatic Library warning banner when your active certificate is revoked or expires within 7 days, with a **1-Tap Re-Sign All** button.
- **1-Tap Signing Presets & Live Signing Console**
  - Built-in profiles (**Duo Max**, **Duo SDK Only**, **Clean Stock**) plus custom saved presets.
  - Real-time step-by-step Signing Console logging SDK patching, `LC_RPATH` cleanup, plist changes, and signing, with copy/share.
- **1-Tap Auto-Remember Files Picker**
  - Single-tap selection by default so tapping an `.ipa` or `.dylib` imports immediately and iOS automatically remembers your last visited folder (with an optional *Multi-Select in Files Picker* toggle in Duo Settings).

## Core Features Over Upstream Feather

- **Native iPhone Duo & iOS 27.2 SDK Support**
  - Compiled against **iOS 27.2 SDK** for full edge-to-edge rendering on both the 5.4″ outer screen and 7.6″ unfolded inner display.
  - Unlocked all iPhone orientations (`Portrait`, `LandscapeLeft`, `LandscapeRight`) and enabled multi-scene Split View multitasking (`UIApplicationSupportsMultipleScenes`, `UIRequiresFullScreen = false`).
  - Native iOS 27.1+ vertical toolbar & tab bar ergonomics (`.toolbarVerticalBehavior`, configurable `.toolbarVerticalCompressionBehavior`, and icon + title bar items).
  - Live fold & posture detection using iOS 27.1 `onHingeChange` (`DeviceHinge.Status` & angle) with hinge-aware center gutters.
  - Liquid Glass & Concentric corner surfaces (`ConcentricRectangle`, `.glassEffect()`), floating Liquid Glass download pill, and optional Liquid Glass app icons.
- **Adaptive Dual-Screen Studios (5.4″ Outer ↔ 7.6″ Unfolded)**
  - **Library Split View + Live App Inspector** with quick Sign/Re-sign, Sign + Tweak, Install, Export IPA, Duo IPA (27.1), Open in Files, certificate status, and package details.
  - **Two-Pane Signing Studio** with a floating Liquid Glass **Start Signing** bar.
  - **Split Sources & Settings** plus a **Duo Display & Style** screen with live hardware telemetry.
- **Reliability & Quality-of-Life**
  - **Fixed iPhone Duo File Picker blank-screen / crash bug** via direct native modal presenter (`DuoDocumentPickerPresenter`).
  - **Fixed localhost install & home-bar return UI glitch** via direct native modal `DuoSafariPresenter` and `.navigationBarDrawer(displayMode: .always)` search placement.
  - **Configurable Launch Page** (defaults to **Library**; switchable in Settings).
  - **Standalone Edition:** Bundle ID `thewonderofyou.Feather` (same as the Duo app already in AltStore, so it replaces it in place; it cannot be installed alongside stock Feather on one device) and custom dual-blade Liquid Glass app icon.

## Building from Source

Requires **Xcode 27.2+** (iOS 27.2 SDK) and `jq`:

```bash
git clone --recurse-submodules https://github.com/haithamismaell/FeatherDuo.git
cd FeatherDuo
make iphoneos
```

The unsigned/ad-hoc sideloadable IPA is output to `packages/FeatherDuo.ipa`.

## Credits & License

- **Feather Duo Edition:** [Haitham Ismael](https://haithamismael.com)
- **Original Feather:** [claration/Feather](https://github.com/claration/Feather) (claration, Nyasami, llsc12)

Licensed under the **GNU General Public License v3.0** — see [LICENSE](LICENSE).
