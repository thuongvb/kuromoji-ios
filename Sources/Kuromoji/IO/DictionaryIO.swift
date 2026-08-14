//
//  Swift port of Kuromoji (Java), Copyright © 2010-2018 Atilika Inc. and contributors.
//  Modified from the original -- see NOTICE.md for the statement of changes.
//  Licensed under the Apache License, Version 2.0. See LICENSE.md.
//
//  Binary layout of the compiled dictionary files. Byte-for-byte compatible
//  with com.atilika.kuromoji.io.{ByteBufferIO, IntegerArrayIO, StringArrayIO}
//  so that dictionaries compiled by either the Java or the Swift toolchain can
//  be read by either runtime.
//

import Foundation

public enum ByteBufferIO {

    /// Reads a length-prefixed byte block.
    public static func read(_ input: DataInput) throws -> ByteBuffer {
        let size = try input.readInt()
        return ByteBuffer(bytes: try input.readBytes(size))
    }

    public static func write(_ output: DataOutput, _ buffer: ByteBuffer) {
        output.writeInt(buffer.capacity)
        output.write(buffer.bytes)
    }
}

public enum IntegerArrayIO {

    public static func readArray(_ input: DataInput) throws -> [Int32] {
        let length = try input.readInt()
        guard length >= 0 else { throw KuromojiError.unexpectedEndOfData }

        var array = [Int32](repeating: 0, count: length)
        for i in 0..<length {
            array[i] = Int32(truncatingIfNeeded: try input.readInt())
        }
        return array
    }

    public static func readArrays(_ input: DataInput, count: Int) throws -> [[Int32]] {
        var arrays: [[Int32]] = []
        arrays.reserveCapacity(count)
        for _ in 0..<count {
            arrays.append(try readArray(input))
        }
        return arrays
    }

    public static func writeArray(_ output: DataOutput, _ array: [Int32]) {
        output.writeInt(array.count)
        for value in array {
            output.writeInt(Int(value))
        }
    }

    public static func readArray2D(_ input: DataInput) throws -> [[Int32]] {
        let count = try input.readInt()
        return try readArrays(input, count: count)
    }

    public static func writeArray2D(_ output: DataOutput, _ arrays: [[Int32]]) {
        output.writeInt(arrays.count)
        for array in arrays {
            writeArray(output, array)
        }
    }

    /// Sparse form: only non-nil rows are stored, each preceded by its index.
    /// A negative index terminates the sequence.
    public static func readSparseArray2D(_ input: DataInput) throws -> [[Int32]?] {
        let arrayCount = try input.readInt()
        guard arrayCount >= 0 else { throw KuromojiError.unexpectedEndOfData }

        var arrays = [[Int32]?](repeating: nil, count: arrayCount)
        while true {
            let index = try input.readInt()
            if index < 0 { break }
            arrays[index] = try readArray(input)
        }
        return arrays
    }

    public static func writeSparseArray2D(_ output: DataOutput, _ arrays: [[Int32]?]) {
        output.writeInt(arrays.count)
        for (index, array) in arrays.enumerated() {
            if let array {
                output.writeInt(index)
                writeArray(output, array)
            }
        }
        // This negative index serves as an end-of-array marker
        output.writeInt(-1)
    }
}

public enum StringArrayIO {

    public static func readArray(_ input: DataInput) throws -> [String] {
        let length = try input.readInt()
        guard length >= 0 else { throw KuromojiError.unexpectedEndOfData }

        var array: [String] = []
        array.reserveCapacity(length)
        for _ in 0..<length {
            array.append(try input.readUTF())
        }
        return array
    }

    public static func writeArray(_ output: DataOutput, _ array: [String]) throws {
        output.writeInt(array.count)
        for value in array {
            try output.writeUTF(value)
        }
    }

    public static func readArray2D(_ input: DataInput) throws -> [[String]] {
        let length = try input.readInt()
        guard length >= 0 else { throw KuromojiError.unexpectedEndOfData }

        var array: [[String]] = []
        array.reserveCapacity(length)
        for _ in 0..<length {
            array.append(try readArray(input))
        }
        return array
    }

    public static func writeArray2D(_ output: DataOutput, _ arrays: [[String]]) throws {
        output.writeInt(arrays.count)
        for array in arrays {
            try writeArray(output, array)
        }
    }
}
