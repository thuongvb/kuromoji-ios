//
//  Swift port of Kuromoji (Java), Copyright © 2010-2018 Atilika Inc. and contributors.
//  Modified from the original -- see NOTICE.md for the statement of changes.
//  Licensed under the Apache License, Version 2.0. See LICENSE.md.
//

import Foundation

/// Sequential big-endian reader over a byte buffer, equivalent to
/// `java.io.DataInputStream` for the operations the dictionary format uses.
public final class DataInput {

    private let bytes: [UInt8]
    public private(set) var offset: Int

    public init(_ bytes: [UInt8]) {
        self.bytes = bytes
        self.offset = 0
    }

    public convenience init(_ data: Data) {
        self.init([UInt8](data))
    }

    public var remaining: Int { bytes.count - offset }

    public func readByte() throws -> UInt8 {
        guard offset < bytes.count else { throw KuromojiError.unexpectedEndOfData }
        defer { offset += 1 }
        return bytes[offset]
    }

    public func readShort() throws -> Int16 {
        Int16(bitPattern: try readUnsignedShort())
    }

    public func readUnsignedShort() throws -> UInt16 {
        guard offset + 2 <= bytes.count else { throw KuromojiError.unexpectedEndOfData }
        defer { offset += 2 }
        return UInt16(bytes[offset]) << 8 | UInt16(bytes[offset + 1])
    }

    public func readInt() throws -> Int {
        guard offset + 4 <= bytes.count else { throw KuromojiError.unexpectedEndOfData }
        defer { offset += 4 }
        let value = UInt32(bytes[offset]) << 24
            | UInt32(bytes[offset + 1]) << 16
            | UInt32(bytes[offset + 2]) << 8
            | UInt32(bytes[offset + 3])
        return Int(Int32(bitPattern: value))
    }

    public func readBytes(_ count: Int) throws -> [UInt8] {
        guard count >= 0, offset + count <= bytes.count else {
            throw KuromojiError.unexpectedEndOfData
        }
        defer { offset += count }
        return Array(bytes[offset..<(offset + count)])
    }

    /// `DataInputStream.readUTF()` -- a two-byte unsigned length followed by
    /// that many bytes of modified UTF-8.
    public func readUTF() throws -> String {
        let length = Int(try readUnsignedShort())
        let encoded = try readBytes(length)
        return try ModifiedUTF8.decode(encoded)
    }
}

/// Sequential big-endian writer, equivalent to `java.io.DataOutputStream`.
public final class DataOutput {

    public private(set) var bytes: [UInt8] = []

    public init() {}

    public func writeByte(_ value: UInt8) {
        bytes.append(value)
    }

    public func writeShort(_ value: Int) {
        bytes.append(UInt8(truncatingIfNeeded: value >> 8))
        bytes.append(UInt8(truncatingIfNeeded: value))
    }

    public func writeInt(_ value: Int) {
        let bits = UInt32(bitPattern: Int32(truncatingIfNeeded: value))
        bytes.append(UInt8(truncatingIfNeeded: bits >> 24))
        bytes.append(UInt8(truncatingIfNeeded: bits >> 16))
        bytes.append(UInt8(truncatingIfNeeded: bits >> 8))
        bytes.append(UInt8(truncatingIfNeeded: bits))
    }

    public func write(_ values: [UInt8]) {
        bytes.append(contentsOf: values)
    }

    /// `DataOutputStream.writeUTF(String)`.
    public func writeUTF(_ value: String) throws {
        let encoded = ModifiedUTF8.encode(value)
        guard encoded.count <= 0xFFFF else {
            throw KuromojiError.stringTooLongForUTF(encoded.count)
        }
        writeShort(encoded.count)
        write(encoded)
    }

    public var data: Data { Data(bytes) }
}

/// Java's "modified UTF-8" used by `DataInput.readUTF` / `DataOutput.writeUTF`.
///
/// It differs from standard UTF-8 in two ways: U+0000 is encoded as the
/// two-byte sequence `C0 80`, and characters outside the BMP are encoded as a
/// surrogate pair of three-byte sequences rather than a single four-byte one.
public enum ModifiedUTF8 {

    public static func encode(_ value: String) -> [UInt8] {
        var result: [UInt8] = []
        for unit in value.utf16 {
            switch unit {
            case 0x0001...0x007F:
                result.append(UInt8(unit))
            case 0x0000, 0x0080...0x07FF:
                result.append(UInt8(0xC0 | (unit >> 6)))
                result.append(UInt8(0x80 | (unit & 0x3F)))
            default:
                result.append(UInt8(0xE0 | (unit >> 12)))
                result.append(UInt8(0x80 | ((unit >> 6) & 0x3F)))
                result.append(UInt8(0x80 | (unit & 0x3F)))
            }
        }
        return result
    }

    public static func decode(_ bytes: [UInt8]) throws -> String {
        var units: [UInt16] = []
        units.reserveCapacity(bytes.count)

        var i = 0
        while i < bytes.count {
            let byte = bytes[i]
            switch byte >> 4 {
            case 0x0...0x7:
                units.append(UInt16(byte))
                i += 1
            case 0xC, 0xD:
                guard i + 1 < bytes.count else { throw KuromojiError.malformedUTF }
                let unit = (UInt16(byte & 0x1F) << 6) | UInt16(bytes[i + 1] & 0x3F)
                units.append(unit)
                i += 2
            case 0xE:
                guard i + 2 < bytes.count else { throw KuromojiError.malformedUTF }
                let unit = (UInt16(byte & 0x0F) << 12)
                    | (UInt16(bytes[i + 1] & 0x3F) << 6)
                    | UInt16(bytes[i + 2] & 0x3F)
                units.append(unit)
                i += 3
            default:
                throw KuromojiError.malformedUTF
            }
        }
        return String(decoding: units, as: UTF16.self)
    }
}
