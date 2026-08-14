//
//  Swift port of Kuromoji (Java), Copyright © 2010-2018 Atilika Inc. and contributors.
//  Modified from the original -- see NOTICE.md for the statement of changes.
//  Licensed under the Apache License, Version 2.0. See LICENSE.md.
//

import Foundation

/// One decoded dictionary row.
public struct BufferEntry {
    /// left id, right id, word cost -- and part-of-speech ids when there are
    /// too many of them to fit in a byte each
    public var tokenInfos: [Int16] = []
    /// references into the feature string map
    public var featureInfos: [Int32] = []
    /// part-of-speech tag ids
    public var posInfos: [UInt8] = []

    public init() {}
}

/// Fixed-stride record buffer holding every entry of the token info dictionary.
public final class TokenInfoBuffer: @unchecked Sendable {

    private static let integerBytes = 4
    private static let shortBytes = 2

    private let buffer: ByteBuffer

    public let tokenInfoCount: Int
    public let posInfoCount: Int
    public let featureCount: Int

    private let entrySize: Int

    public init(input: DataInput) throws {
        let buffer = try ByteBufferIO.read(input)
        self.buffer = buffer

        // Header: [total size][entry count][tokenInfoCount][posInfoCount][featureCount]
        self.tokenInfoCount = Int(buffer.getInt(Self.integerBytes * 2))
        self.posInfoCount = Int(buffer.getInt(Self.integerBytes * 3))
        self.featureCount = Int(buffer.getInt(Self.integerBytes * 4))
        self.entrySize = tokenInfoCount * Self.shortBytes
            + posInfoCount
            + featureCount * Self.integerBytes
    }

    public func lookupEntry(_ offset: Int) -> BufferEntry {
        var entry = BufferEntry()
        entry.tokenInfos = [Int16](repeating: 0, count: tokenInfoCount)
        entry.posInfos = [UInt8](repeating: 0, count: posInfoCount)
        entry.featureInfos = [Int32](repeating: 0, count: featureCount)

        let position = position(offset)

        // Left id, right id and word cost
        for i in 0..<tokenInfoCount {
            entry.tokenInfos[i] = buffer.getShort(position + i * Self.shortBytes)
        }

        // Part-of-speech tag ids (not strings yet)
        for i in 0..<posInfoCount {
            entry.posInfos[i] = buffer.bytes[position + tokenInfoCount * Self.shortBytes + i]
        }

        // String feature references
        for i in 0..<featureCount {
            entry.featureInfos[i] = buffer.getInt(
                position + tokenInfoCount * Self.shortBytes + posInfoCount + i * Self.integerBytes
            )
        }

        return entry
    }

    public func lookupTokenInfo(_ offset: Int, _ i: Int) -> Int {
        Int(buffer.getShort(position(offset) + i * Self.shortBytes))
    }

    public func lookupPartOfSpeechFeature(_ offset: Int, _ i: Int) -> Int {
        Int(buffer.bytes[position(offset) + tokenInfoCount * Self.shortBytes + i])
    }

    public func lookupFeature(_ offset: Int, _ i: Int) -> Int {
        Int(buffer.getInt(
            position(offset)
                + tokenInfoCount * Self.shortBytes
                + posInfoCount
                + (i - posInfoCount) * Self.integerBytes
        ))
    }

    public func isPartOfSpeechFeature(_ i: Int) -> Bool {
        i < posInfoCount
    }

    @inline(__always)
    private func position(_ offset: Int) -> Int {
        offset * entrySize + Self.integerBytes * 5
    }
}
