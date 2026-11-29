# OffTheSpectrum

A jailbreak tweak that lets Spectrum TV run on iOS devices where local VPN, proxy, or jailbreak checks would otherwise block the app.

## How It Works

Spectrum TV checks the device and its network configuration before opening some parts of the app. OffTheSpectrum adjusts the results of those local compatibility checks inside the app. Spectrum's servers still enforce location, market, and home-network rules.

## Compatible Versions

OffTheSpectrum was verified with Spectrum TV **9.78 (build 307725513)**. The dylib targets **arm64** and **iOS 15 or later**. Other versions of Spectrum TV may change how the app performs its checks and have not been verified.

## Installation

### From a .deb (Releases)

1. Download the latest `.deb` from [Releases](https://github.com/liamschwie/OffTheSpectrum/releases). Rootless packages end in `-rootless.deb` (Dopamine, palera1n rootless). Rootful packages end in `_iphoneos-arm64.deb` (older jailbreaks).
2. Transfer the package to your device and install it with Filza or your package manager.
3. Fully close and reopen Spectrum TV.

### Building from source

Requires Xcode with the iPhoneOS SDK.

```sh
./build.sh
./package-deb.sh
```

The build writes `OffTheSpectrum.dylib` beside the scripts. Packaging writes both the rootless and rootful `.deb` files to `dist/`.

## Technical Details

- The injection filter targets Spectrum TV (`com.timewarnercable.simulcast`).
- The dylib uses vendored fishhook for in-process symbol rebinding. On jailbroken devices, the tweak loader injects the dylib. The same dylib also supports sideloaded copies of the app.
- The tweak applies to VPN, proxy, jailbreak, and runtime checks handled locally by the app.

## Requirements

- An arm64 device running iOS 15 or later
- A compatible version of Spectrum TV
- A tweak loader that provides `mobilesubstrate` when installing the `.deb`

## Troubleshooting

Look for `[OffTheSpectrum]` in the device console when Spectrum TV launches. The startup log shows whether the dylib loaded and which checks it found. If the dylib loads with no matching checks after an app update, compare your version with the verified build above.

## License

This project is made available under the [GNU GPLv3](LICENSE). The vendored [fishhook](https://github.com/facebook/fishhook) source retains its BSD license notice.
