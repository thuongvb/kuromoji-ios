//
//  Swift port of Kuromoji (Java), Copyright © 2010-2018 Atilika Inc. and contributors.
//  Modified from the original -- see NOTICE.md for the statement of changes.
//  Licensed under the Apache License, Version 2.0. See LICENSE.md.
//

import Foundation

/// Compact id-to-string map backed by a single byte buffer.
///
/// Layout: a 4-byte entry count, then one 4-byte offset per key, then the
/// values. Each value is a 2-byte length followed by its bytes. The top bit of
/// the length marks a katakana-only value, which is stored one byte per
/// character as an offset from U+3000 instead of as UTF-16.
public final class StringValueMapBuffer: @unchecked Sendable {

    private static let integerBytes = 4
    private static let shortBytes = 2
    private static let katakanaFlag = 0x8000
    private static let katakanaLengthMask = 0x7FFF
    private static let katakanaBase: UInt16 = 0x3000

    private let buffer: ByteBuffer
    private let size: Int

    public init(input: DataInput) throws {
        var buffer = try ByteBufferIO.read(input)
        self.size = Int(buffer.readInt())
        self.buffer = buffer
    }

    /// Builds the buffer from an id-ordered feature map. Used by the compiler.
    public init(features: [Int: String]) {
        let ordered = features.keys.sorted().map { features[$0]! }
        let bufferSize = Self.calculateSize(ordered)

        var buffer = ByteBuffer(capacity: bufferSize)
        buffer.putInt(0, Int32(ordered.count))

        var keyIndex = Self.integerBytes // First key index is past size
        var entryIndex = keyIndex + ordered.count * Self.integerBytes

        for value in ordered {
            buffer.putInt(keyIndex, Int32(entryIndex))
            entryIndex = Self.put(&buffer, entryIndex, value)
            keyIndex += Self.integerBytes
        }

        self.buffer = buffer
        self.size = ordered.count
    }

    public var count: Int { size }

    public func get(_ key: Int) -> String {
        precondition(key >= 0 && key < size, "Feature id \(key) out of range 0..<\(size)")

        let keyIndex = (key + 1) * Self.integerBytes
        let valueIndex = Int(buffer.getInt(keyIndex))
        let rawLength = Int(buffer.getChar(valueIndex))

        if rawLength & Self.katakanaFlag != 0 {
            return katakanaString(
                at: valueIndex + Self.shortBytes,
                length: rawLength & Self.katakanaLengthMask
            )
        }
        return string(at: valueIndex + Self.shortBytes, byteCount: rawLength)
    }

    private func katakanaString(at valueIndex: Int, length: Int) -> String {
        var units = [UInt16](repeating: 0, count: length)
        for i in 0..<length {
            units[i] = Self.katakanaBase &+ UInt16(buffer.bytes[valueIndex + i])
        }
        return String(decoding: units, as: UTF16.self)
    }

    /// Decodes bytes written by Java's `String.getBytes(StandardCharsets.UTF_16)`,
    /// which emits a byte-order mark followed by big-endian code units.
    private func string(at valueIndex: Int, byteCount: Int) -> String {
        var start = valueIndex
        var end = valueIndex + byteCount
        var bigEndian = true

        if byteCount >= 2 {
            let first = buffer.bytes[start]
            let second = buffer.bytes[start + 1]
            if first == 0xFE && second == 0xFF {
                start += 2
            } else if first == 0xFF && second == 0xFE {
                bigEndian = false
                start += 2
            }
        }

        if (end - start) % 2 != 0 { end -= 1 }

        var units: [UInt16] = []
        units.reserveCapacity((end - start) / 2)
        var index = start
        while index + 2 <= end {
            let high = UInt16(buffer.bytes[index])
            let low = UInt16(buffer.bytes[index + 1])
            units.append(bigEndian ? (high << 8 | low) : (low << 8 | high))
            index += 2
        }
        return String(decoding: units, as: UTF16.self)
    }

    public func write(_ output: DataOutput) {
        ByteBufferIO.write(output, buffer)
    }

    // MARK: - Compilation

    private static func calculateSize(_ values: [String]) -> Int {
        var size = integerBytes + values.count * integerBytes
        for value in values {
            size += shortBytes + byteSize(value)
        }
        return size
    }

    private static func byteSize(_ string: String) -> Int {
        if ScriptUtils.isKatakana(string) {
            return string.utf16.count
        }
        return utf16Bytes(string).count
    }

    private static func put(_ buffer: inout ByteBuffer, _ index: Int, _ value: String) -> Int {
        let katakana = ScriptUtils.isKatakana(value)
        let bytes: [UInt8]
        let length: Int

        if katakana {
            bytes = katakanaBytes(value)
            length = bytes.count | katakanaFlag
        } else {
            bytes = utf16Bytes(value)
            length = bytes.count
        }

        precondition(bytes.count < 0x7FFF, "Feature value too long: \(value)")

        buffer.position = index
        buffer.putShort(Int16(bitPattern: UInt16(length)))
        buffer.put(bytes)

        return index + shortBytes + bytes.count
    }

    private static func katakanaBytes(_ string: String) -> [UInt8] {
        string.utf16.map { UInt8(truncatingIfNeeded: $0 &- katakanaBase) }
    }

    /// Mirrors `String.getBytes(StandardCharsets.UTF_16)`: BOM then big-endian.
    private static func utf16Bytes(_ string: String) -> [UInt8] {
        var bytes: [UInt8] = [0xFE, 0xFF]
        for unit in string.utf16 {
            bytes.append(UInt8(truncatingIfNeeded: unit >> 8))
            bytes.append(UInt8(truncatingIfNeeded: unit))
        }
        return bytes
    }
}
