import Foundation

public enum BrioFoV: Int, CaseIterable, Codable, Hashable, Sendable {
    case wide = 90
    case medium = 78
    case narrow = 65

    public var label: String { "\(rawValue)°" }
}

public struct USBDeviceIdentity: Equatable, Sendable {
    public let vendorID: UInt16
    public let productID: UInt16
    public let name: String
    public let serialNumber: String?
    public let locationID: UInt32?

    public init(
        vendorID: UInt16,
        productID: UInt16,
        name: String,
        serialNumber: String?,
        locationID: UInt32?
    ) {
        self.vendorID = vendorID
        self.productID = productID
        self.name = name
        self.serialNumber = serialNumber
        self.locationID = locationID
    }
}

public struct UVCControlAddress: Equatable, Sendable {
    public let interfaceNumber: UInt8
    public let unitID: UInt8
    public let selector: UInt8
    public let length: Int

    public init(interfaceNumber: UInt8, unitID: UInt8, selector: UInt8, length: Int) {
        self.interfaceNumber = interfaceNumber
        self.unitID = unitID
        self.selector = selector
        self.length = length
    }
}

public struct BrioDeviceProfile: Equatable, Sendable {
    public let vendorID: UInt16
    public let productID: UInt16
    public let extensionUnitGUID: [UInt8]
    public let fovControl: UVCControlAddress
    public let payloads: [BrioFoV: [UInt8]]

    public init(
        vendorID: UInt16,
        productID: UInt16,
        extensionUnitGUID: [UInt8],
        fovControl: UVCControlAddress,
        payloads: [BrioFoV: [UInt8]]
    ) {
        self.vendorID = vendorID
        self.productID = productID
        self.extensionUnitGUID = extensionUnitGUID
        self.fovControl = fovControl
        self.payloads = payloads
    }

    public static let brio4KStream = BrioDeviceProfile(
        vendorID: 0x046D,
        productID: 0x086B,
        extensionUnitGUID: [
            0x15, 0x02, 0xE4, 0x49, 0x34, 0xF4, 0xFE, 0x47,
            0xB1, 0x58, 0x0E, 0x88, 0x50, 0x23, 0xE5, 0x1B,
        ],
        fovControl: UVCControlAddress(interfaceNumber: 0, unitID: 10, selector: 5, length: 1),
        payloads: [
            .wide: [0x00],
            .medium: [0x01],
            .narrow: [0x02],
        ]
    )

    public func matches(_ identity: USBDeviceIdentity) -> Bool {
        identity.vendorID == vendorID && identity.productID == productID
    }

    public func payload(for fov: BrioFoV) throws -> [UInt8] {
        guard let payload = payloads[fov], payload.count == fovControl.length else {
            throw FoVControlError.unsupportedFirmware
        }
        return payload
    }

    public func fov(for payload: [UInt8]) throws -> BrioFoV {
        guard let match = payloads.first(where: { $0.value == payload })?.key else {
            throw FoVControlError.invalidResponse(payload)
        }
        return match
    }
}

public enum FoVControlError: Error, Equatable, LocalizedError, Sendable {
    case noDevice
    case multipleDevices(Int)
    case unsupportedDevice(vendorID: UInt16, productID: UInt16)
    case unsupportedFirmware
    case openFailed(stage: String, code: Int32)
    case requestFailed(code: Int32, request: UInt8, selector: UInt8)
    case invalidResponse([UInt8])
    case verificationFailed(expected: BrioFoV, actual: BrioFoV?)

    public var errorDescription: String? {
        switch self {
        case .noDevice:
            "Connect a supported Logitech BRIO camera."
        case let .multipleDevices(count):
            "Found \(count) supported cameras. Leave only one connected."
        case let .unsupportedDevice(vendorID, productID):
            String(format: "Unsupported camera %04X:%04X.", vendorID, productID)
        case .unsupportedFirmware:
            "This camera does not expose the verified FoV control."
        case let .openFailed(stage, code):
            String(format: "Could not open the camera control interface at %@ (0x%08X).", stage, code)
        case let .requestFailed(code, request, selector):
            String(
                format: "Camera control request 0x%02X/0x%02X failed (0x%08X).",
                request,
                selector,
                code
            )
        case let .invalidResponse(bytes):
            "The camera returned an unknown FoV value: \(bytes.hexString)."
        case let .verificationFailed(expected, actual):
            "The camera did not confirm \(expected.label); current value is \(actual?.label ?? "unknown")."
        }
    }
}

public protocol FoVTransport: Sendable {
    func connectedDevice() async throws -> USBDeviceIdentity
    func readFoV() async throws -> BrioFoV
    func setFoV(_ fov: BrioFoV) async throws
}

extension Collection where Element == UInt8 {
    public var hexString: String {
        map { String(format: "%02X", $0) }.joined(separator: " ")
    }
}
