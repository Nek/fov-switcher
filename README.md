# Brio FoV

Brio FoV is a tiny native SwiftUI macOS utility with exactly three camera controls: `90°`, `78°`, and `65°`.

It supports the Logitech Brio 4K Stream Edition at USB ID `046d:086b`. The older `046d:085e` BRIO is deliberately not treated as protocol-compatible.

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
dist/Brio FoV.app
```

The diagnostic executable is built with the package:

```sh
swift run brio-fov-probe list
swift run brio-fov-probe snapshot
swift run brio-fov-probe get
swift run brio-fov-probe set 78
swift run brio-fov-probe zoom
```

## Design

- `BrioFoV` is the closed value set.
- `BrioDeviceProfile` contains the verified USB and extension-unit mapping.
- `FoVTransport` is the discovery/read/write boundary.
- `IOKitFoVTransport` talks directly to only the UVC control interface and verifies writes by reading the camera.
- `FoVController` owns UI state and is unit-tested with a fake transport.

The app polls the small control interface once per second while its window is open so reconnects are reflected without installing a background component.
