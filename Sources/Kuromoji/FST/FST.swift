//
//  Swift port of Kuromoji (Java), Copyright © 2010-2018 Atilika Inc. and contributors.
//  Modified from the original -- see NOTICE.md for the statement of changes.
//  Licensed under the Apache License, Version 2.0. See LICENSE.md.
//

import Foundation

/// Little-endian-free bit accessors over the compiled FST byte array.
///
/// The FST is evaluated backwards, so every accessor takes the address of the
/// *last* byte of the value and reads towards lower addresses.
public enum Bits {

    @inlinable
    public static func getByte(_ array: [UInt8], _ index: Int) -> UInt8 {
        array[index]
    }

    @inlinable
    public static func getShort(_ bytes: [UInt8], _ index: Int) -> Int {
        Int(bytes[index - 1]) << 8 | Int(bytes[index])
    }

    @inlinable
    public static func getInt(_ bytes: [UInt8], _ index: Int, _ intBytes: Int) -> Int {
        switch intBytes {
        case 0:
            return 0
        case 1:
            return Int(bytes[index])
        case 2:
            return Int(bytes[index - 1]) << 8 | Int(bytes[index])
        case 3:
            return Int(bytes[index - 2]) << 16 | Int(bytes[index - 1]) << 8 | Int(bytes[index])
        default:
            return Int(bytes[index - 3]) << 24
                | Int(bytes[index - 2]) << 16
                | Int(bytes[index - 1]) << 8
                | Int(bytes[index])
        }
    }
}

/// A minimal acyclic finite state transducer mapping dictionary surface forms
/// to word ids.
///
/// State layout, evaluated from the end of the buffer backwards:
/// ```
/// 1 byte   bit 7: accept state (1) or match state (0)
///          bits 3-4: number of bytes in the output value (m)
///          bits 0-1: number of bytes in the jump address minus one (n)
/// 2 bytes  number of outgoing arcs
/// [ 2 bytes label | n bytes jump address | m bytes output ] * arcs
/// ```
public final class FST: @unchecked Sendable {

    public static let fileName = "fst.bin"

    public static let stateTypeMatch: UInt8 = 0x00
    public static let stateTypeAccept: UInt8 = 0x80

    private let fst: [UInt8]

    /// Root arcs are hot, so they are resolved once at load time and looked up
    /// by code unit instead of binary searched on every call.
    private var jumpCache = [Int](repeating: -1, count: 65536)
    private var outputCache = [Int](repeating: -1, count: 65536)

    public init(compiled: [UInt8]) {
        self.fst = compiled
        initCache()
    }

    public convenience init(input: DataInput) throws {
        self.init(compiled: try ByteBufferIO.read(input).bytes)
    }

    public static func newInstance(resolver: ResourceResolver) throws -> FST {
        try FST(input: DataInput(try resolver.resolve(fileName)))
    }

    private func initCache() {
        guard !fst.isEmpty else { return }

        var address = fst.count - 1

        let stateType = Bits.getByte(fst, address)
        address -= 1

        let jumpBytes = Int(stateType & 0x03) + 1
        let outputBytes = (Int(stateType) & 0x18) >> 3

        let arcs = Bits.getShort(fst, address)
        address -= 2

        for _ in 0..<arcs {
            let output = Bits.getInt(fst, address, outputBytes)
            address -= outputBytes

            let jump = Bits.getInt(fst, address, jumpBytes)
            address -= jumpBytes

            let label = Int(Bits.getShort(fst, address))
            address -= 2

            jumpCache[label] = jump
            outputCache[label] = output
        }
    }

    /// Looks up `input`, returning its word id.
    ///
    /// Returns a value greater than zero on a full match, zero when `input` is
    /// a prefix of at least one entry, and a negative value when no entry
    /// starts with `input`. The caller uses the three cases to decide whether
    /// to keep extending the candidate.
    public func lookup(_ input: JString) -> Int {
        lookup(units: input.units, from: 0, count: input.length)
    }

    public func lookup(units: [UInt16], from: Int, count: Int) -> Int {
        guard !fst.isEmpty else { return -1 }

        var address = fst.count - 1
        var accumulator = 0
        var index = 0

        while true {
            let stateTypeByte = Bits.getByte(fst, address)

            // The number of bytes in the target address (always larger than zero)
            let jumpBytes = Int(stateTypeByte & 0x03) + 1

            // The number of bytes in the output value
            let outputBytes = (Int(stateTypeByte) & 0x18) >> 3

            let arcSize = 2 + jumpBytes + outputBytes

            let isAcceptState = (stateTypeByte & 0x80) != 0
            address -= 1

            if index == count {
                if !isAcceptState {
                    accumulator = 0 // Prefix match
                }
                return accumulator
            }

            var matched = false
            let c = units[from + index]

            if index == 0 {
                // Cached root arcs -- transition directly to the next state on a match
                let jump = jumpCache[Int(c)]

                if jump == -1 {
                    return -1
                }

                accumulator += outputCache[Int(c)]
                address = jump
                matched = true
            } else {
                // Transition to the next state by binary searching the output arcs
                let numberOfArcs = Bits.getShort(fst, address)
                address -= 2

                if numberOfArcs == 0 {
                    return -1
                }

                var high = numberOfArcs - 1
                var low = 0

                while low <= high {
                    let middle = low + (high - low) / 2
                    let arcAddress = address - middle * arcSize

                    let label = arcLabel(arcAddress, outputBytes, jumpBytes)

                    if label == c {
                        matched = true
                        address = arcJump(arcAddress, outputBytes, jumpBytes)
                        accumulator += arcOutput(arcAddress, outputBytes, jumpBytes)
                        break
                    } else if label > c {
                        // Arcs are stored in descending label order
                        low = middle + 1
                    } else {
                        high = middle - 1
                    }
                }
            }

            if !matched {
                return -1
            }

            index += 1
        }
    }

    @inline(__always)
    private func arcLabel(_ arcAddress: Int, _ outputBytes: Int, _ jumpBytes: Int) -> UInt16 {
        UInt16(truncatingIfNeeded: Bits.getShort(fst, arcAddress - (outputBytes + jumpBytes)))
    }

    @inline(__always)
    private func arcJump(_ arcAddress: Int, _ outputBytes: Int, _ jumpBytes: Int) -> Int {
        Bits.getInt(fst, arcAddress - outputBytes, jumpBytes)
    }

    @inline(__always)
    private func arcOutput(_ arcAddress: Int, _ outputBytes: Int, _ jumpBytes: Int) -> Int {
        Bits.getInt(fst, arcAddress, outputBytes)
    }
}
