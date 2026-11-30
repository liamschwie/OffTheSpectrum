<p align="center">
  <img src="icon.png" width="128" alt="OffTheSpectrum icon">
</p>

<h1 align="center">OffTheSpectrum</h1>

<p align="center">A jailbreak tweak that lets Spectrum TV run on iOS devices where local VPN, proxy, or jailbreak checks would otherwise block the app.</p>

<p align="center">
  <a href="https://github.com/liamschwie/OffTheSpectrum/releases"><img src="https://img.shields.io/github/v/release/liamschwie/OffTheSpectrum?include_prereleases&label=release&color=7c3aed" alt="Latest release"></a>
  <img src="https://img.shields.io/badge/iOS-15.0%2B-7c3aed" alt="iOS 15.0+">
  <img src="https://img.shields.io/badge/jailbreak-rootful%20%7C%20rootless%20%7C%20roothide-7c3aed" alt="Rootful, rootless and RootHide">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-GPLv3-7c3aed" alt="GPLv3"></a>
</p>

## How It Works

Spectrum TV checks the device and its network configuration before opening some parts of the app. OffTheSpectrum adjusts the results of those local compatibility checks inside the app. Spectrum's servers still enforce location, market, and home-network rules.

## Compatible Versions

OffTheSpectrum was verified with Spectrum TV **9.78 (build 307725513)** on arm64 devices running iOS 15 or later. Other versions of Spectrum TV may change how the app performs its checks and have not been verified.

## Installation

### From a .deb (Releases)

1. Download the package for your jailbreak from [Releases](https://github.com/liamschwie/OffTheSpectrum/releases):

   | Jailbreak | Package ends in |
   | --- | --- |
   | Rootless (Dopamine, palera1n) | `_iphoneos-arm64.deb` |
   | RootHide (Dopamine RootHide, Relaxin) | `_iphoneos-arm64e.deb` |
   | Rootful (unc0ver, checkra1n, palera1n rootful) | `_iphoneos-arm.deb` |

2. Install it with Sileo, Zebra, or Filza.
3. Fully close and reopen Spectrum TV.

Each release also includes `OffTheSpectrum.dylib` for sideloaded (non-jailbroken) installs: inject it into the Spectrum TV IPA and re-sign.

### Building from source

Requires [Theos](https://theos.dev/docs/installation). RootHide packages also need [RootHide Theos](https://github.com/roothide/theos).

```bash
git clone https://github.com/liamschwie/OffTheSpectrum.git
cd OffTheSpectrum
make package FINALPACKAGE=1    # rootless package in packages/
./scripts/build-release.sh     # rootful, rootless and RootHide packages in packages/
```

To build the standalone sideload dylib instead, run `./build.sh` (Xcode with the iPhoneOS SDK). It writes `OffTheSpectrum.dylib` beside the script.

## Technical Details

- The injection filter targets Spectrum TV (`com.timewarnercable.simulcast`).
- The dylib uses vendored fishhook for in-process symbol rebinding. On jailbroken devices, the tweak loader injects the dylib. The same dylib also supports sideloaded copies of the app.
- The tweak applies to VPN, proxy, jailbreak, and runtime checks handled locally by the app.

## Troubleshooting

Look for `[OffTheSpectrum]` in the device console when Spectrum TV launches. The startup log shows whether the dylib loaded and which checks it found. If the dylib loads with no matching checks after an app update, compare your version with the verified build above.

## Requirements

- Jailbroken iOS 15.0 or later (rootful, rootless, or RootHide)
- A tweak injection platform such as ElleKit, Substitute, or Substrate
- A compatible version of Spectrum TV

## License

This project is made available under the [GNU GPLv3](LICENSE). The vendored [fishhook](https://github.com/facebook/fishhook) source retains its BSD license notice.

<sub>Made by [liamschwie](https://github.com/liamschwie) · [More tweaks](https://github.com/search?q=user%3Aliamschwie+topic%3Ajailbreak-tweak&type=repositories)</sub>
