import FoVSwitcherCore
import Foundation

private func printUsage() {
    print("""
    Usage:
      fov-switcher-probe list
      fov-switcher-probe snapshot
      fov-switcher-probe watch [seconds]
      fov-switcher-probe get
      fov-switcher-probe set 90|78|65
      fov-switcher-probe zoom
    """)
}

private func openSingleDevice() throws -> IOKitUVCDevice {
    let devices = try IOKitUVCDevice.matchingDevices()
    guard !devices.isEmpty else { throw FoVControlError.noDevice }
    guard devices.count == 1 else { throw FoVControlError.multipleDevices(devices.count) }
    return devices[0]
}

private func key(_ snapshot: UVCControlSnapshot) -> String {
    "unit=\(snapshot.unit.unitID) selector=\(snapshot.selector)"
}

private func printSnapshot(_ snapshot: UVCControlSnapshot) {
    let prefix = key(snapshot)
    if let value = snapshot.currentValue {
        print("\(prefix) info=\(snapshot.info.map(String.init) ?? "?") length=\(snapshot.length ?? 0) value=[\(value.hexString)]")
    } else {
        print("\(prefix) unavailable error=\(snapshot.errorCode.map(String.init) ?? "unknown")")
    }
}

do {
    let command = CommandLine.arguments.dropFirst().first ?? "list"

    switch command {
    case "list":
        let device = try openSingleDevice()
        let serial = device.identity.serialNumber.map { " serial=\($0)" } ?? ""
        print(
            String(
                format: "%@ %04X:%04X%@",
                device.identity.name,
                device.identity.vendorID,
                device.identity.productID,
                serial
            )
        )
        if device.extensionUnits.isEmpty {
            print("No UVC extension units found.")
        }
        for unit in device.extensionUnits {
            print(
                "interface=\(unit.interfaceNumber) unit=\(unit.unitID) guid=\(unit.guid) "
                    + "controls=\(unit.numberOfControls) bitmap=[\(unit.controlBitmap.hexString)] "
                    + "selectors=\(unit.advertisedSelectors.map(String.init).joined(separator: ","))"
            )
        }

    case "snapshot":
        let device = try openSingleDevice()
        device.extensionControlSnapshots().forEach(printSnapshot)

    case "watch":
        let device = try openSingleDevice()
        let duration = CommandLine.arguments.count > 2 ? Double(CommandLine.arguments[2]) ?? 30 : 30
        var previous = Dictionary(
            uniqueKeysWithValues: device.extensionControlSnapshots().compactMap { snapshot in
                snapshot.currentValue.map { (key(snapshot), $0) }
            }
        )
        print("Watching \(previous.count) readable extension controls for \(duration) seconds…")
        let deadline = Date().addingTimeInterval(duration)
        while Date() < deadline {
            try await Task.sleep(for: .milliseconds(150))
            for snapshot in device.extensionControlSnapshots() {
                guard let current = snapshot.currentValue else { continue }
                let snapshotKey = key(snapshot)
                if let old = previous[snapshotKey], old != current {
                    print("\(snapshotKey) [\(old.hexString)] -> [\(current.hexString)]")
                    fflush(stdout)
                }
                previous[snapshotKey] = current
            }
        }

    case "get":
        let transport = IOKitFoVTransport()
        let identity = try await transport.connectedDevice()
        let fov = try await transport.readFoV()
        print("\(identity.name): \(fov.label)")

    case "set":
        guard CommandLine.arguments.count > 2,
              let rawValue = Int(CommandLine.arguments[2]),
              let fov = BrioFoV(rawValue: rawValue) else {
            printUsage()
            exit(64)
        }
        let transport = IOKitFoVTransport()
        try await transport.setFoV(fov)
        let verified = try await transport.readFoV()
        print("Set and verified \(verified.label)")

    case "zoom":
        let device = try openSingleDevice()
        guard device.cameraTerminals.count == 1 else {
            throw FoVControlError.unsupportedFirmware
        }
        let terminal = device.cameraTerminals[0]
        let bytes = try device.getCurrent(
            unitID: terminal.unitID,
            interfaceNumber: terminal.interfaceNumber,
            selector: 0x0B,
            length: 2
        )
        guard bytes.count == 2 else { throw FoVControlError.invalidResponse(bytes) }
        let zoom = UInt16(bytes[0]) | UInt16(bytes[1]) << 8
        print("Standard UVC zoom: \(zoom)")

    default:
        printUsage()
        exit(64)
    }
} catch {
    fputs("fov-switcher-probe: \(error.localizedDescription)\n", stderr)
    exit(1)
}
