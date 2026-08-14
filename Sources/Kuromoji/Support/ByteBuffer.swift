//
//  Swift port of Kuromoji (Java), Copyright © 2010-2018 Atilika Inc. and contributors.
//  Modified from the original -- see NOTICE.md for the statement of changes.
//  Licensed under the Apache License, Version 2.0. See LICENSE.md.
//

import Foundation

/// Big-endian random-access view over a byte array, mirroring the subset of
/// `java.nio.ByteBuffer` the dictionaries rely on.
///
/// Java's `ByteBuffer` defaults to big-endian; the compiled dictionary files
/// are written that way, so all accessors here are big-endian regardless of
/// host byte order.
public struct ByteBuffer {

    public private(set) var bytes: [UInt8]

    /// Sequential cursor used by the relative `put`/`get` operations.
    public var position: Int = 0

    public init(bytes: [UInt8]) {
        self.bytes = bytes
    }

    public init(capacity: Int) {
        self.bytes = [UInt8](repeating: 0, count: capacity)
    }

    public var capacity: Int { bytes.count }

    // MARK: - Absolute reads

    @inlinable
    public func get(_ index: Int) -> Int8 {
        Int8(bitPattern: bytes[index])
    }

    @inlinable
    public func getUnsigned(_ index: Int) -> Int {
        Int(bytes[index])
    }

    @inlinable
    public func getShort(_ index: Int) -> Int16 {
        let value = UInt16(bytes[index]) << 8 | UInt16(bytes[index + 1])
        return Int16(bitPattern: value)
    }

    @inlinable
    public func getChar(_ index: Int) -> UInt16 {
        UInt16(bytes[index]) << 8 | UInt16(bytes[index + 1])
    }

    @inlinable
    public func getInt(_ index: Int) -> Int32 {
        let value = UInt32(bytes[index]) << 24
            | UInt32(bytes[index + 1]) << 16
            | UInt32(bytes[index + 2]) << 8
            | UInt32(bytes[index + 3])
        return Int32(bitPattern: value)
    }

    // MARK: - Relative reads

    public mutating func readInt() -> Int32 {
        let value = getInt(position)
        position += 4
        return value
    }

    // MARK: - Absolute writes

    public mutating func putInt(_ index: Int, _ value: Int32) {
        let bits = UInt32(bitPattern: value)
        bytes[index] = UInt8(truncatingIfNeeded: bits >> 24)
        bytes[index + 1] = UInt8(truncatingIfNeeded: bits >> 16)
        bytes[index + 2] = UInt8(truncatingIfNeeded: bits >> 8)
        bytes[index + 3] = UInt8(truncatingIfNeeded: bits)
    }

    public mutating func putShort(_ index: Int, _ value: Int16) {
        let bits = UInt16(bitPattern: value)
        bytes[index] = UInt8(truncatingIfNeeded: bits >> 8)
        bytes[index + 1] = UInt8(truncatingIfNeeded: bits)
    }

    // MARK: - Relative writes

    public mutating func putInt(_ value: Int32) {
        putInt(position, value)
        position += 4
    }

    public mutating func putShort(_ value: Int16) {
        putShort(position, value)
        position += 2
    }

    public mutating func put(_ value: UInt8) {
        bytes[position] = value
        position += 1
    }

    public mutating func put(_ values: [UInt8]) {
        for value in values {
            bytes[position] = value
            position += 1
        }
    }

    public var data: Data { Data(bytes) }
}
