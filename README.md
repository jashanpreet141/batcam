# batcam

A free, open-source manual camera for **iPhone X on iOS 16.7.x**, built with SwiftUI + AVFoundation.

batcam selects the **telephoto lens directly** (never the auto-switching virtual camera), gives you full manual exposure / focus / white balance, captures **DNG RAW + HEIC/JPEG**, and reports exactly what your iPhone X camera supports. No ads, accounts, analytics or network access.

> **Hardware reality:** iPhone X has fixed apertures (tele f/2.4, wide f/1.8), 8-bit 4:2:0 video, and no Apple Log / ProRes / 10-bit capture. batcam does not fake those. Aperture is shown and switched by changing lenses only.

## Download / install (free, no jailbreak)

The workflow in `.github/workflows/build.yml` builds an **unsigned IPA** on GitHub's macOS runner and publishes it to the [`latest` release](../../releases/tag/latest).

### One-time setup

1. On Windows, install [iTunes](https://apps.apple.com/app/itunes/id571042534) (or from Apple directly).
2. Install [iloader](https://iloader.app/) from the official release and connect your iPhone X by USB.
3. In iloader, sign in with your Apple ID and choose **Install SideStore (Stable)**.
4. On iPhone X: **Settings → General → VPN & Device Management** → trust your developer certificate.
5. On iPhone X: **Settings → Privacy & Security → Developer Mode** → on → restart and confirm.
6. Install **LocalDevVPN** from the App Store, open it and connect (allow the VPN configuration).
7. Open **SideStore**, sign in with the same Apple ID, go to **My Apps**, tap the **7 DAYS** counter beside SideStore, and complete the refresh.
8. In SideStore add this source URL:
   `https://raw.githubusercontent.com/jashanpreet141/batcam/main/source.json`
9. Install **batcam** from the source.

After that you do not need the computer. SideStore refreshes batcam in the background while on Wi-Fi with LocalDevVPN connected. If background refresh misses, SideStore warns you before the 7-day expiry: open SideStore → **Refresh All** (about 10 seconds).

Free Apple ID limits: 7-day signature, max 3 active sideloaded apps **including SideStore itself**, 10 new App IDs per 7 days.

### Direct IPA

Download [`batcam.ipa`](../../releases/latest/download/batcam.ipa) and install through SideStore/Sideloadly if you prefer.

## Current build

- **Tele-first camera** with wide / front lens chips (physical f/2.4 and f/1.8 readouts).
- **Manual exposure** (ISO + shutter sliders, live ranges from the active format) and auto exposure + EV bias.
- **Manual focus** (lens position 0–1), AF trigger and tap-to-focus on the preview.
- **Manual white balance** (Kelvin + tint presets, hardware gain clamping).
- **Digital zoom** for the active lens.
- **Still capture:** DNG RAW, HEIC, RAW+JPEG; saved to Photos and to **Files → On My iPhone → batcam → Shots**.
- **Capability probe:** enumerates every camera, format, frame-rate range, ISO/shutter range and RAW/photo capabilities into a shareable JSON report.
- **Design:** landscape pro HUD, no fake sharpening, no fake blur, no network code.

Video recording (4K/1080p, custom bitrate, BATLog-style flat profile, LUT preview, monitoring) and the BAT Engine processing lab are the next phases.

## Build from source

Requirements: macOS + Xcode 15+ + [XcodeGen](https://github.com/yonaskolb/XcodeGen), or just push to GitHub and let Actions build it.

```bash
xcodegen generate
open batcam.xcodeproj
```

Or build an unsigned IPA exactly like CI:

```bash
xcodegen generate
xcodebuild -project batcam.xcodeproj -scheme batcam -configuration Release \
  -sdk iphoneos -derivedDataPath build \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" \
  DEVELOPMENT_TEAM="" build
```

## License

MIT. No GPL or unlicensed third-party source is included. The capability-probe layout and AVFoundation patterns were informed by Apple's public documentation and open-source samples.
