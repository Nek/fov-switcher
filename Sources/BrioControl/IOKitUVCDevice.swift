@preconcurrency import Foundation
@preconcurrency import IOKit
@preconcurrency import IOKit.usb

private let usbDeviceUserClientTypeID = CFUUIDGetConstantUUIDWithBytes(
    kCFAllocatorDefault,
    0x9D, 0xC7, 0xB7, 0x80, 0x9E, 0xC0, 0x11, 0xD4,
    0xA5, 0x4F, 0x00, 0x0A, 0x27, 0x05, 0x28, 0x61
)!

private let usbDeviceInterfaceID = CFUUIDGetConstantUUIDWithBytes(
    kCFAllocatorDefault,
    0x5C, 0x81, 0x87, 0xD0, 0x9E, 0xF3, 0x11, 0xD4,
    0x8B, 0x45, 0x00, 0x0A, 0x27, 0x05, 0x28, 0x61
)!

private let usbInterfaceInterfaceID = CFUUIDGetConstantUUIDWithBytes(
    kCFAllocatorDefault,
    0x73, 0xC9, 0x7A, 0xE8, 0x9E, 0xF3, 0x11, 0xD4,
    0xB1, 0xD0, 0x00, 0x0A, 0x27, 0x05, 0x28, 0x61
)!

private let cfPlugInInterfaceID = CFUUIDGetConstantUUIDWithBytes(
    kCFAllocatorDefault,
    0xC2, 0x44, 0xE8, 0x58, 0x10, 0x9C, 0x11, 0xD4,
    0x91, 0xD4, 0x00, 0x50, 0xE4, 0xC6, 0x42, 0x6F
)!

private let usbInterfaceUserClientTypeID = CFUUIDGetConstantUUIDWithBytes(
    kCFAllocatorDefault,
    0x2D, 0x97, 0x86, 0xC6, 0x9E, 0xF3, 0x11, 0xD4,
    0xAD, 0x51, 0x00, 0x0A, 0x27, 0x05, 0x28, 0x61
)!

private typealias DeviceInterfacePointer = UnsafeMutablePointer<UnsafeMutablePointer<IOUSBDeviceInterface>>
private typealias ControlInterfacePointer = UnsafeMutablePointer<UnsafeMutablePointer<IOUSBInterfaceInterface190>>
private typealias PlugInInterfacePointer = UnsafeMutablePointer<UnsafeMutablePointer<IOCFPlugInInterface>>

public struct UVCControlSnapshot: Equatable, Sendable {
    public let unit: UVCExtensionUnit
    public let selector: UInt8
    public let info: UInt8?
    public let length: Int?
    public let currentValue: [UInt8]?
    public let errorCode: Int32?
}

public final class IOKitUVCDevice: @unchecked Sendable {
    public static let logitechVendorID: UInt16 = 0x046D
    public static let brio4KStreamProductID: UInt16 = 0x086B

    public let identity: USBDeviceIdentity
    public let cameraTerminals: [UVCCameraTerminal]
    public let extensionUnits: [UVCExtensionUnit]

    private let interface: ControlInterfacePointer
    private let requestLock = NSLock()

    private init(
        identity: USBDeviceIdentity,
        interface: ControlInterfacePointer,
        cameraTerminals: [UVCCameraTerminal],
        extensionUnits: [UVCExtensionUnit]
    ) {
        self.identity = identity
        self.interface = interface
        self.cameraTerminals = cameraTerminals
        self.extensionUnits = extensionUnits
    }

    deinit {
        _ = interface.pointee.pointee.Release(interface)
    }

    public static func matchingDevices(
        vendorID: UInt16 = logitechVendorID,
        productID: UInt16 = brio4KStreamProductID
    ) throws -> [IOKitUVCDevice] {
        guard let matching = IOServiceMatching("IOUSBDevice") as NSMutableDictionary? else {
            throw FoVControlError.openFailed(stage: "matching dictionary", code: kIOReturnNotFound)
        }
        matching["idVendor"] = NSNumber(value: vendorID)
        matching["idProduct"] = NSNumber(value: productID)

        var iterator: io_iterator_t = 0
        let matchStatus = IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator)
        guard matchStatus == kIOReturnSuccess else {
            throw FoVControlError.openFailed(stage: "device matching", code: matchStatus)
        }
        defer { IOObjectRelease(iterator) }

        var devices: [IOKitUVCDevice] = []
        while true {
            let service = IOIteratorNext(iterator)
            guard service != 0 else { break }
            defer { IOObjectRelease(service) }

            do {
                devices.append(try open(service: service, vendorID: vendorID, productID: productID))
            } catch {
                if case FoVControlError.openFailed = error {
                    throw error
                }
            }
        }
        return devices
    }

    public func getCurrent(unitID: UInt8, interfaceNumber: UInt8, selector: UInt8, length: Int) throws -> [UInt8] {
        try request(
            directionIn: true,
            requestCode: 0x81,
            unitID: unitID,
            interfaceNumber: interfaceNumber,
            selector: selector,
            payload: Array(repeating: 0, count: length)
        )
    }

    public func setCurrent(
        unitID: UInt8,
        interfaceNumber: UInt8,
        selector: UInt8,
        payload: [UInt8]
    ) throws {
        _ = try request(
            directionIn: false,
            requestCode: 0x01,
            unitID: unitID,
            interfaceNumber: interfaceNumber,
            selector: selector,
            payload: payload
        )
    }

    public func extensionControlSnapshots() -> [UVCControlSnapshot] {
        extensionUnits.flatMap { unit in
            unit.advertisedSelectors.map { selector in
                do {
                    let infoBytes = try request(
                        directionIn: true,
                        requestCode: 0x86,
                        unitID: unit.unitID,
                        interfaceNumber: unit.interfaceNumber,
                        selector: selector,
                        payload: [0]
                    )
                    let lengthBytes = try request(
                        directionIn: true,
                        requestCode: 0x85,
                        unitID: unit.unitID,
                        interfaceNumber: unit.interfaceNumber,
                        selector: selector,
                        payload: [0, 0]
                    )
                    guard lengthBytes.count >= 2 else {
                        return UVCControlSnapshot(
                            unit: unit,
                            selector: selector,
                            info: infoBytes.first,
                            length: nil,
                            currentValue: nil,
                            errorCode: kIOReturnUnderrun
                        )
                    }
                    let length = Int(lengthBytes[0]) | Int(lengthBytes[1]) << 8
                    let current = try getCurrent(
                        unitID: unit.unitID,
                        interfaceNumber: unit.interfaceNumber,
                        selector: selector,
                        length: length
                    )
                    return UVCControlSnapshot(
                        unit: unit,
                        selector: selector,
                        info: infoBytes.first,
                        length: length,
                        currentValue: current,
                        errorCode: nil
                    )
                } catch let FoVControlError.requestFailed(code, _, _) {
                    return UVCControlSnapshot(
                        unit: unit,
                        selector: selector,
                        info: nil,
                        length: nil,
                        currentValue: nil,
                        errorCode: code
                    )
                } catch {
                    return UVCControlSnapshot(
                        unit: unit,
                        selector: selector,
                        info: nil,
                        length: nil,
                        currentValue: nil,
                        errorCode: kIOReturnError
                    )
                }
            }
        }
    }

    private func request(
        directionIn: Bool,
        requestCode: UInt8,
        unitID: UInt8,
        interfaceNumber: UInt8,
        selector: UInt8,
        payload: [UInt8]
    ) throws -> [UInt8] {
        requestLock.lock()
        defer { requestLock.unlock() }

        var bytes = payload
        let requestedLength = bytes.count
        var completedLength: UInt32 = 0
        let status: IOReturn = bytes.withUnsafeMutableBytes { rawBuffer in
            var request = IOUSBDevRequest(
                bmRequestType: directionIn ? 0xA1 : 0x21,
                bRequest: requestCode,
                wValue: UInt16(selector) << 8,
                wIndex: UInt16(unitID) << 8 | UInt16(interfaceNumber),
                wLength: UInt16(requestedLength),
                pData: rawBuffer.baseAddress,
                wLenDone: 0
            )
            let result = interface.pointee.pointee.ControlRequest(interface, 0, &request)
            completedLength = request.wLenDone
            return result
        }

        guard status == kIOReturnSuccess else {
            throw FoVControlError.requestFailed(code: status, request: requestCode, selector: selector)
        }
        return directionIn ? Array(bytes.prefix(Int(completedLength))) : []
    }

    private static func open(
        service: io_service_t,
        vendorID: UInt16,
        productID: UInt16
    ) throws -> IOKitUVCDevice {
        let properties = serviceProperties(service)
        let identity = USBDeviceIdentity(
            vendorID: vendorID,
            productID: productID,
            name: properties["USB Product Name"] as? String ?? "Logi 4K Stream Edition",
            serialNumber: properties["USB Serial Number"] as? String
                ?? properties["kUSBSerialNumberString"] as? String,
            locationID: (properties["locationID"] as? NSNumber)?.uint32Value
        )

        var controlInterface: ControlInterfacePointer?
        var configurationBytes: [UInt8] = []

        try withPlugIn(service: service, typeID: usbDeviceUserClientTypeID) { plugIn in
            let deviceInterface: DeviceInterfacePointer = try queryInterface(plugIn, uuid: usbDeviceInterfaceID)
            defer { _ = deviceInterface.pointee.pointee.Release(deviceInterface) }

            var configurationCount: UInt8 = 0
            let countStatus = deviceInterface.pointee.pointee.GetNumberOfConfigurations(
                deviceInterface,
                &configurationCount
            )
            guard countStatus == kIOReturnSuccess, configurationCount > 0 else {
                throw FoVControlError.openFailed(stage: "configuration count", code: countStatus)
            }

            var descriptor: IOUSBConfigurationDescriptorPtr?
            let descriptorStatus = deviceInterface.pointee.pointee.GetConfigurationDescriptorPtr(
                deviceInterface,
                0,
                &descriptor
            )
            guard descriptorStatus == kIOReturnSuccess, let descriptor else {
                throw FoVControlError.openFailed(stage: "configuration descriptor", code: descriptorStatus)
            }
            let totalLength = Int(UInt16(littleEndian: descriptor.pointee.wTotalLength))
            configurationBytes = Array(
                UnsafeRawBufferPointer(start: UnsafeRawPointer(descriptor), count: totalLength)
            )

            var interfaceRequest = IOUSBFindInterfaceRequest(
                bInterfaceClass: 0x0E,
                bInterfaceSubClass: 0x01,
                bInterfaceProtocol: UInt16(kIOUSBFindInterfaceDontCare),
                bAlternateSetting: UInt16(kIOUSBFindInterfaceDontCare)
            )
            var interfaceIterator: io_iterator_t = 0
            let iteratorStatus = deviceInterface.pointee.pointee.CreateInterfaceIterator(
                deviceInterface,
                &interfaceRequest,
                &interfaceIterator
            )
            guard iteratorStatus == kIOReturnSuccess else {
                throw FoVControlError.openFailed(stage: "interface iterator", code: iteratorStatus)
            }
            defer { IOObjectRelease(interfaceIterator) }

            let interfaceService = IOIteratorNext(interfaceIterator)
            guard interfaceService != 0 else {
                throw FoVControlError.openFailed(stage: "video-control interface", code: kIOReturnNotFound)
            }
            defer { IOObjectRelease(interfaceService) }

            try withPlugIn(service: interfaceService, typeID: usbInterfaceUserClientTypeID) { interfacePlugIn in
                controlInterface = try queryInterface(interfacePlugIn, uuid: usbInterfaceInterfaceID)
            }
        }

        guard let controlInterface else {
            throw FoVControlError.openFailed(stage: "interface query", code: kIOReturnNotOpen)
        }

        return IOKitUVCDevice(
            identity: identity,
            interface: controlInterface,
            cameraTerminals: UVCDescriptorParser.cameraTerminals(from: configurationBytes),
            extensionUnits: UVCDescriptorParser.extensionUnits(from: configurationBytes)
        )
    }

    private static func serviceProperties(_ service: io_service_t) -> NSDictionary {
        var unmanaged: Unmanaged<CFMutableDictionary>?
        guard IORegistryEntryCreateCFProperties(service, &unmanaged, kCFAllocatorDefault, 0) == kIOReturnSuccess,
              let dictionary = unmanaged?.takeRetainedValue() else {
            return [:]
        }
        return dictionary
    }

    private static func withPlugIn(
        service: io_service_t,
        typeID: CFUUID,
        body: (PlugInInterfacePointer) throws -> Void
    ) throws {
        var rawPlugIn: UnsafeMutablePointer<UnsafeMutablePointer<IOCFPlugInInterface>?>?
        var score: Int32 = 0
        let status = IOCreatePlugInInterfaceForService(
            service,
            typeID,
            cfPlugInInterfaceID,
            &rawPlugIn,
            &score
        )
        guard status == kIOReturnSuccess, let rawPlugIn else {
            throw FoVControlError.openFailed(stage: "plugin creation", code: status)
        }
        defer { _ = rawPlugIn.pointee?.pointee.Release(rawPlugIn) }

        try rawPlugIn.withMemoryRebound(
            to: UnsafeMutablePointer<IOCFPlugInInterface>.self,
            capacity: 1,
            body
        )
    }

    private static func queryInterface<T>(_ plugIn: PlugInInterfacePointer, uuid: CFUUID) throws -> UnsafeMutablePointer<T> {
        var rawInterface: LPVOID?
        let status = plugIn.pointee.pointee.QueryInterface(
            plugIn,
            CFUUIDGetUUIDBytes(uuid),
            &rawInterface
        )
        guard status == kIOReturnSuccess, let rawInterface else {
            throw FoVControlError.openFailed(stage: "QueryInterface", code: status)
        }
        return rawInterface.assumingMemoryBound(to: T.self)
    }
}
