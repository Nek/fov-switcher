#!/usr/bin/env swift

import Foundation

private struct IconChunk {
    let type: String
    let fileName: String
}

private let chunks = [
    IconChunk(type: "icp4", fileName: "icon_16x16.png"),
    IconChunk(type: "ic11", fileName: "icon_16x16@2x.png"),
    IconChunk(type: "icp5", fileName: "icon_32x32.png"),
    IconChunk(type: "ic12", fileName: "icon_32x32@2x.png"),
    IconChunk(type: "ic07", fileName: "icon_128x128.png"),
    IconChunk(type: "ic13", fileName: "icon_128x128@2x.png"),
    IconChunk(type: "ic08", fileName: "icon_256x256.png"),
    IconChunk(type: "ic14", fileName: "icon_256x256@2x.png"),
    IconChunk(type: "ic09", fileName: "icon_512x512.png"),
    IconChunk(type: "ic10", fileName: "icon_512x512@2x.png"),
]

private func appendFourCC(_ value: String, to data: inout Data) throws {
    guard let bytes = value.data(using: .ascii), bytes.count == 4 else {
        throw CocoaError(.fileWriteInvalidFileName)
    }
    data.append(bytes)
}

private func appendBigEndian(_ value: UInt32, to data: inout Data) {
    var encoded = value.bigEndian
    withUnsafeBytes(of: &encoded) { data.append(contentsOf: $0) }
}

guard CommandLine.arguments.count == 3 else {
    fputs("Usage: make-icns.swift ICONSET_DIR OUTPUT.icns\n", stderr)
    exit(64)
}

let iconsetURL = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let outputURL = URL(fileURLWithPath: CommandLine.arguments[2])

do {
    var payload = Data()
    for chunk in chunks {
        let png = try Data(contentsOf: iconsetURL.appendingPathComponent(chunk.fileName))
        guard png.starts(with: [0x89, 0x50, 0x4E, 0x47]) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        try appendFourCC(chunk.type, to: &payload)
        appendBigEndian(UInt32(png.count + 8), to: &payload)
        payload.append(png)
    }

    var icns = Data()
    try appendFourCC("icns", to: &icns)
    appendBigEndian(UInt32(payload.count + 8), to: &icns)
    icns.append(payload)
    try icns.write(to: outputURL, options: .atomic)
} catch {
    fputs("make-icns: \(error.localizedDescription)\n", stderr)
    exit(1)
}
