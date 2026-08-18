# Verified BRIO FoV control

This document records the hardware boundary implemented by FoV Switcher. It is intentionally limited to the Logitech BRIO 4K Stream Edition with USB ID `046d:086b`.

## Mapping

| Item | Verified value |
| --- | --- |
| USB vendor / product | `046d:086b` |
| UVC control interface | `0` |
| Extension unit ID | `10` |
| Extension unit GUID bytes | `15 02 E4 49 34 F4 FE 47 B1 58 0E 88 50 23 E5 1B` |
| Selector | `5` |
| Payload length | 1 byte |
| `90°` | `00` |
| `78°` | `01` |
| `65°` | `02` |

The transport uses UVC `GET_CUR` (`bRequest=0x81`, `bmRequestType=0xA1`) and `SET_CUR` (`bRequest=0x01`, `bmRequestType=0x21`) class requests. `wValue` is selector 5 in the high byte and `wIndex` is extension-unit ID 10 in the high byte plus control-interface 0 in the low byte.

## Discovery evidence

On 2026-08-18, the diagnostic probe enumerated the camera's UVC extension descriptors and took read-only snapshots while Logi Tune performed `90° → 78° → 65° → 90°`. The only stable one-byte value matching every position was unit 10, selector 5:

```text
90°  00
78°  01
65°  02
90°  00
```

Continuous vendor telemetry was excluded from the comparison. The app checks the USB ID, extension-unit ID, GUID, advertised selector, and payload length before using the mapping.

## Independent release-gate evidence

Logi Tune was terminated and its auto-restarting `LogiTuneAgent` launch item was temporarily unloaded. With neither runtime present, `fov-switcher-probe` independently performed and read back:

```text
Set and verified 78°
Set and verified 65°
Set and verified 90°
```

The agent launch item was restored after the test. A subsequent six-transition hardware cycle also passed:

```text
90 → 78 → 65 → 90 → 65 → 78 → 90
```

Standard UVC zoom was `100` before and after that cycle. FoV is therefore not implemented as ordinary UVC zoom.

The packaged app was also verified against live camera state: an external `SET_CUR` from the probe changed the open app's selected segment from 90° to 65° on its next poll.

With CameraController open and OBS actively previewing the BRIO, a 90° to 65° transition preserved the live stream and visibly narrowed its framing; returning to 90° restored the wide framing. The temporary OBS source was removed after the test.

Finally, 90° to 78° to 90° succeeded inside a process-local macOS sandbox profile with all network access denied.

No Tune IPC, Logitech service, binary, asset, or source code is used by the app.
