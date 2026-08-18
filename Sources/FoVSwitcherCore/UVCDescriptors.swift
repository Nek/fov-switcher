import Foundation

public struct UVCCameraTerminal: Equatable, Sendable {
    public let interfaceNumber: UInt8
    public let unitID: UInt8
}

public struct UVCExtensionUnit: Equatable, Sendable {
    public let interfaceNumber: UInt8
    public let unitID: UInt8
    public let guidBytes: [UInt8]
    public let numberOfControls: UInt8
    public let controlBitmap: [UInt8]

    public var guid: String {
        guidBytes.enumerated().map { index, byte in
            let separator: String
            switch index {
            case 4, 6, 8, 10: separator = "-"
            default: separator = ""
            }
            return separator + String(format: "%02X", byte)
        }.joined()
    }

    public var advertisedSelectors: [UInt8] {
        guard !controlBitmap.isEmpty else { return [] }
        return (1...controlBitmap.count * 8).compactMap { rawSelector in
            guard rawSelector <= Int(numberOfControls) else { return nil }
            let bitIndex = rawSelector - 1
            let byte = controlBitmap[bitIndex / 8]
            let mask = UInt8(1 << (bitIndex % 8))
            return byte & mask == 0 ? nil : UInt8(rawSelector)
        }
    }
}

enum UVCDescriptorParser {
    static func cameraTerminals(from bytes: [UInt8]) -> [UVCCameraTerminal] {
        var result: [UVCCameraTerminal] = []
        var offset = 0
        var videoControlInterface: UInt8?

        while offset + 2 <= bytes.count {
            let length = Int(bytes[offset])
            guard length >= 2, offset + length <= bytes.count else { break }

            let descriptorType = bytes[offset + 1]
            if descriptorType == 0x04, length >= 9 {
                let interfaceClass = bytes[offset + 5]
                let interfaceSubclass = bytes[offset + 6]
                videoControlInterface = interfaceClass == 0x0E && interfaceSubclass == 0x01
                    ? bytes[offset + 2]
                    : nil
            } else if descriptorType == 0x24,
                      length >= 8,
                      bytes[offset + 2] == 0x02,
                      let interfaceNumber = videoControlInterface {
                let terminalType = UInt16(bytes[offset + 4]) | UInt16(bytes[offset + 5]) << 8
                if terminalType == 0x0201 {
                    result.append(
                        UVCCameraTerminal(
                            interfaceNumber: interfaceNumber,
                            unitID: bytes[offset + 3]
                        )
                    )
                }
            }

            offset += length
        }
        return result
    }

    static func extensionUnits(from bytes: [UInt8]) -> [UVCExtensionUnit] {
        var result: [UVCExtensionUnit] = []
        var offset = 0
        var videoControlInterface: UInt8?

        while offset + 2 <= bytes.count {
            let length = Int(bytes[offset])
            guard length >= 2, offset + length <= bytes.count else { break }

            let descriptorType = bytes[offset + 1]
            if descriptorType == 0x04, length >= 9 {
                let interfaceClass = bytes[offset + 5]
                let interfaceSubclass = bytes[offset + 6]
                videoControlInterface = interfaceClass == 0x0E && interfaceSubclass == 0x01
                    ? bytes[offset + 2]
                    : nil
            } else if descriptorType == 0x24,
                      length >= 24,
                      bytes[offset + 2] == 0x06,
                      let interfaceNumber = videoControlInterface {
                let unitID = bytes[offset + 3]
                let guid = Array(bytes[(offset + 4)..<(offset + 20)])
                let numberOfControls = bytes[offset + 20]
                let pinCount = Int(bytes[offset + 21])
                let controlSizeIndex = offset + 22 + pinCount

                if controlSizeIndex < offset + length {
                    let controlSize = Int(bytes[controlSizeIndex])
                    let bitmapStart = controlSizeIndex + 1
                    let bitmapEnd = bitmapStart + controlSize
                    if bitmapEnd <= offset + length {
                        result.append(
                            UVCExtensionUnit(
                                interfaceNumber: interfaceNumber,
                                unitID: unitID,
                                guidBytes: guid,
                                numberOfControls: numberOfControls,
                                controlBitmap: Array(bytes[bitmapStart..<bitmapEnd])
                            )
                        )
                    }
                }
            }

            offset += length
        }

        return result
    }
}
