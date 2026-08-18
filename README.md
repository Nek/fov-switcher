# FoV Switcher

FoV Switcher is a tiny native SwiftUI macOS utility with exactly three camera controls: `90°`, `78°`, and `65°`.

It works with the Logitech BRIO 4K Stream Edition at USB ID `046d:086b`. The older `046d:085e` BRIO is deliberately not treated as protocol-compatible.

FoV Switcher is an unofficial utility and is not affiliated with or endorsed by Logitech.

## What it does

- Reads the camera's current true FoV value.
- Writes the verified Logitech UVC extension-unit value.
- Reads it back before changing the selected UI state.
- Detects connection and disconnection while open.
- Refuses to guess when more than one supported camera is connected.
- Quits completely when its only window closes.

It does not open or claim the video-stream interface. It has no preview, resolution setting, continuous zoom, image controls, camera permission request, App Sandbox entitlement, network code, telemetry, updater, login item, helper, or daemon. Logi Tune is not required.

The reverse-engineering evidence and exact mapping are recorded in [PROTOCOL.md](PROTOCOL.md).

## Build and test

Requires macOS 14 or later and the Swift 6.2 toolchain used by the current Xcode installation.

```sh
swift test
./scripts/build-app.sh
```

The reproducible packaging script creates an ad-hoc-signed local app at:

```text
dist/FoV Switcher.app
```

The original icon artwork lives at `Resources/FoVSwitcher.svg`. Its background is an opaque, full-bleed square; macOS applies the final icon mask. During packaging, the build script uses macOS Quick Look to render a 1024-pixel master, creates the standard icon sizes with `sips`, packages them with Apple's `iconutil`, and bundles the resulting `FoVSwitcher.icns`. Local and automated release builds use the same Apple icon pipeline.

The app's release version comes from `CFBundleShortVersionString` in `Resources/Info.plist`. It uses Apple's canonical `Major.Minor.Patch` format without leading zeros. Local builds use the source plist's build number; optional `APP_VERSION` and `APP_BUILD_NUMBER` environment variables replace the corresponding values in the packaged app without modifying the source plist:

```sh
APP_VERSION=1.0.0 APP_BUILD_NUMBER=1 ./scripts/build-app.sh
```

## Releases

The first push of this repository's `main` branch to GitHub automatically builds and publishes the current version. For version `1.0.0`, the workflow creates tag `v1.0.0` and a matching GitHub Release. Later pushes do nothing when that release already exists.

To publish a subsequent release, update `CFBundleShortVersionString` in `Resources/Info.plist` to the next `Major.Minor.Patch` value, commit it, and push `main`. Do not create the tag manually. GitHub's monotonically increasing workflow run number is used as the release build's internal `CFBundleVersion`.

```sh
git push -u origin main
```

The release workflow is pinned to the Apple-silicon `macos-15` runner. Before publishing, it runs the tests, builds the app and icon, verifies the version, build number, bundle identifier, ARM64 architecture, ad-hoc signature, ZIP, and SHA-256 checksum. It attaches both the ZIP and checksum to the GitHub Release. The workflow can also be started manually from GitHub's **Actions** tab.

Because the app is ad-hoc signed rather than Developer ID signed and notarized, macOS may require users to approve its first launch in **System Settings → Privacy & Security**.

The diagnostic executable is built with the package:

```sh
swift run fov-switcher-probe list
swift run fov-switcher-probe snapshot
swift run fov-switcher-probe get
swift run fov-switcher-probe set 78
swift run fov-switcher-probe zoom
```

## Design

- `BrioFoV` is the closed hardware value set.
- `BrioDeviceProfile` contains the verified USB and extension-unit mapping.
- `FoVTransport` is the discovery/read/write boundary.
- `IOKitFoVTransport` talks directly to only the UVC control interface and verifies writes by reading the camera.
- `FoVController` owns UI state and is unit-tested with a fake transport.

The app polls the small control interface once per second while its window is open so reconnects are reflected without installing a background component.

Logitech and BRIO are trademarks or registered trademarks of Logitech Europe S.A. and/or its affiliates in the United States and other countries.
