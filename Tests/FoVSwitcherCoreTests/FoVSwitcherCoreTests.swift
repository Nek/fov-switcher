@testable import FoVSwitcherCore
import Foundation
import Testing

private actor FakeFoVTransport: FoVTransport {
    let identity = USBDeviceIdentity(
        vendorID: 0x046D,
        productID: 0x086B,
        name: "Test BRIO",
        serialNumber: "TEST",
        locationID: 1
    )

    var current: BrioFoV
    var discoveryError: FoVControlError?
    var shouldApplyWrites = true
    var writes: [BrioFoV] = []

    init(current: BrioFoV = .wide) {
        self.current = current
    }

    func connectedDevice() async throws -> USBDeviceIdentity {
        if let discoveryError { throw discoveryError }
        return identity
    }

    func readFoV() async throws -> BrioFoV {
        if let discoveryError { throw discoveryError }
        return current
    }

    func setFoV(_ fov: BrioFoV) async throws {
        writes.append(fov)
        if shouldApplyWrites { current = fov }
    }

    func configure(
        current: BrioFoV? = nil,
        discoveryError: FoVControlError? = nil,
        shouldApplyWrites: Bool? = nil
    ) {
        if let current { self.current = current }
        self.discoveryError = discoveryError
        if let shouldApplyWrites { self.shouldApplyWrites = shouldApplyWrites }
    }

    func recordedWrites() -> [BrioFoV] { writes }
}

@Test
func fovIsAClosedThreeValueSet() {
    #expect(BrioFoV.allCases == [.wide, .medium, .narrow])
    #expect(BrioFoV(rawValue: 90) == .wide)
    #expect(BrioFoV(rawValue: 78) == .medium)
    #expect(BrioFoV(rawValue: 65) == .narrow)
    #expect(BrioFoV(rawValue: 80) == nil)
}

@Test
func verifiedProfileMatchesOnlyTheSupportedDeviceAndPayloads() throws {
    let profile = BrioDeviceProfile.brio4KStream
    let supported = USBDeviceIdentity(
        vendorID: 0x046D,
        productID: 0x086B,
        name: "BRIO",
        serialNumber: nil,
        locationID: nil
    )
    let olderBrio = USBDeviceIdentity(
        vendorID: 0x046D,
        productID: 0x085E,
        name: "BRIO",
        serialNumber: nil,
        locationID: nil
    )

    #expect(profile.matches(supported))
    #expect(!profile.matches(olderBrio))
    #expect(try profile.payload(for: .wide) == [0x00])
    #expect(try profile.payload(for: .medium) == [0x01])
    #expect(try profile.payload(for: .narrow) == [0x02])
    #expect(try profile.fov(for: [0x02]) == .narrow)
    #expect(throws: FoVControlError.invalidResponse([0x03])) {
        try profile.fov(for: [0x03])
    }
}

@MainActor
@Test
func refreshUsesTheCamerasCurrentValue() async {
    let transport = FakeFoVTransport(current: .medium)
    let controller = FoVController(transport: transport)

    await controller.refresh()

    #expect(controller.device?.name == "Test BRIO")
    #expect(controller.selectedFoV == .medium)
    #expect(controller.status == .connected)
    #expect(controller.controlsEnabled)
}

@MainActor
@Test
func selectionChangesOnlyAfterSuccessfulReadBack() async {
    let transport = FakeFoVTransport(current: .wide)
    let controller = FoVController(transport: transport)
    await controller.refresh()
    await transport.configure(shouldApplyWrites: false)

    await controller.apply(.narrow)

    #expect(controller.selectedFoV == .wide)
    #expect(controller.status == .failed(
        FoVControlError.verificationFailed(expected: .narrow, actual: .wide).localizedDescription
    ))
    #expect(await transport.recordedWrites() == [.narrow])
}

@MainActor
@Test
func successfulWriteIsReadBackAndPresented() async {
    let transport = FakeFoVTransport(current: .wide)
    let controller = FoVController(transport: transport)
    await controller.refresh()

    await controller.apply(.medium)

    #expect(controller.selectedFoV == .medium)
    #expect(controller.status == .connected)
    #expect(await transport.recordedWrites() == [.medium])
}

@MainActor
@Test
func disconnectAndReconnectRecoverDeviceAndFoV() async {
    let transport = FakeFoVTransport(current: .wide)
    let controller = FoVController(transport: transport)
    await controller.refresh()

    await transport.configure(discoveryError: .noDevice)
    await controller.refresh()
    #expect(controller.device == nil)
    #expect(controller.selectedFoV == nil)
    #expect(controller.status == .disconnected)

    await transport.configure(current: .narrow, discoveryError: nil)
    await controller.refresh()
    #expect(controller.device != nil)
    #expect(controller.selectedFoV == .narrow)
    #expect(controller.status == .connected)
}

@MainActor
@Test
func multipleDeviceErrorIsConciseAndDisablesControls() async {
    let transport = FakeFoVTransport()
    await transport.configure(discoveryError: .multipleDevices(2))
    let controller = FoVController(transport: transport)

    await controller.refresh()

    #expect(controller.status == .failed("Found 2 supported cameras. Leave only one connected."))
    #expect(!controller.controlsEnabled)
}
