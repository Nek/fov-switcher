import Foundation

public actor IOKitFoVTransport: FoVTransport {
    private let profile: BrioDeviceProfile
    private let verificationDelay: Duration

    public init(
        profile: BrioDeviceProfile = .brio4KStream,
        verificationDelay: Duration = .milliseconds(120)
    ) {
        self.profile = profile
        self.verificationDelay = verificationDelay
    }

    public func connectedDevice() async throws -> USBDeviceIdentity {
        try openVerifiedDevice().identity
    }

    public func readFoV() async throws -> BrioFoV {
        let device = try openVerifiedDevice()
        return try readFoV(from: device)
    }

    public func setFoV(_ fov: BrioFoV) async throws {
        let device = try openVerifiedDevice()
        let address = profile.fovControl
        let payload = try profile.payload(for: fov)

        try device.setCurrent(
            unitID: address.unitID,
            interfaceNumber: address.interfaceNumber,
            selector: address.selector,
            payload: payload
        )

        try await Task.sleep(for: verificationDelay)
        let actual = try? readFoV(from: device)
        guard actual == fov else {
            throw FoVControlError.verificationFailed(expected: fov, actual: actual)
        }
    }

    private func openVerifiedDevice() throws -> IOKitUVCDevice {
        let devices = try IOKitUVCDevice.matchingDevices(
            vendorID: profile.vendorID,
            productID: profile.productID
        )
        guard !devices.isEmpty else { throw FoVControlError.noDevice }
        guard devices.count == 1 else { throw FoVControlError.multipleDevices(devices.count) }

        let device = devices[0]
        guard profile.matches(device.identity) else {
            throw FoVControlError.unsupportedDevice(
                vendorID: device.identity.vendorID,
                productID: device.identity.productID
            )
        }
        guard device.extensionUnits.contains(where: {
            $0.interfaceNumber == profile.fovControl.interfaceNumber
                && $0.unitID == profile.fovControl.unitID
                && $0.guidBytes == profile.extensionUnitGUID
                && $0.advertisedSelectors.contains(profile.fovControl.selector)
        }) else {
            throw FoVControlError.unsupportedFirmware
        }
        return device
    }

    private func readFoV(from device: IOKitUVCDevice) throws -> BrioFoV {
        let address = profile.fovControl
        let bytes = try device.getCurrent(
            unitID: address.unitID,
            interfaceNumber: address.interfaceNumber,
            selector: address.selector,
            length: address.length
        )
        return try profile.fov(for: bytes)
    }
}
