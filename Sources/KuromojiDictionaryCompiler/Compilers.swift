//
//  Swift port of Kuromoji (Java), Copyright © 2010-2018 Atilika Inc. and contributors.
//  Modified from the original -- see NOTICE.md for the statement of changes.
//  Licensed under the Apache License, Version 2.0. See LICENSE.md.
//

import Foundation
import Kuromoji

/// Assigns a stable id to each distinct feature string.
public struct FeatureInfoMap {

    private var featureMap: [String: Int] = [:]
    private var maxValue = 0

    public init() {}

    public var entryCount: Int { maxValue }

    @discardableResult
    public mutating func mapFeatures(_ features: [String]) -> [Int] {
        var ids: [Int] = []
        ids.reserveCapacity(features.count)

        for feature in features {
            if let id = featureMap[feature] {
                ids.append(id)
            } else {
                featureMap[feature] = maxValue
                ids.append(maxValue)
                maxValue += 1
            }
        }
        return ids
    }

    public func invert() -> [Int: String] {
        var features: [Int: String] = [:]
        for (key, value) in featureMap {
            features[value] = key
        }
        return features
    }
}

/// Builds `tokenInfoTargetMap.bin`, mapping FST outputs to word ids.
public struct WordIdMapCompiler {

    private var wordIds: [[Int32]?] = [nil]
    private var indices: [Int32] = []
    private var wordIdArray: [Int32] = []

    public init() {}

    public mutating func addMapping(_ sourceId: Int, _ wordId: Int) {
        if wordIds.count <= sourceId {
            wordIds.append(contentsOf: [[Int32]?](repeating: nil, count: sourceId + 1 - wordIds.count))
        }

        if wordIds[sourceId] == nil {
            wordIds[sourceId] = [Int32(wordId)]
        } else {
            wordIds[sourceId]!.append(Int32(wordId))
        }
    }

    public mutating func compile() {
        indices = [Int32](repeating: 0, count: wordIds.count)
        wordIdArray = []

        for i in 0..<wordIds.count {
            guard let inner = wordIds[i] else {
                indices[i] = -1
                continue
            }
            indices[i] = Int32(wordIdArray.count)
            wordIdArray.append(Int32(inner.count))
            wordIdArray.append(contentsOf: inner)
        }

        // The Java GrowableIntArray always reports one slot past the last
        // element written, so an empty map still serialises a single zero.
        if wordIdArray.isEmpty {
            wordIdArray = [0]
        }
    }

    public mutating func write(_ output: DataOutput) {
        compile()
        IntegerArrayIO.writeArray(output, indices)
        IntegerArrayIO.writeArray(output, wordIdArray)
    }
}

/// Builds `tokenInfoDictionary.bin`, the fixed-stride entry table.
public struct TokenInfoBufferCompiler {

    private static let integerBytes = 4
    private static let shortBytes = 2

    private let buffer: ByteBuffer

    public init(entries: [BufferEntry]) {
        let size = Self.calculateEntriesSize(entries) * 2

        var buffer = ByteBuffer(capacity: size + Self.integerBytes * 4)

        buffer.putInt(Int32(size))
        buffer.putInt(Int32(entries.count))

        let firstEntry = entries.first ?? BufferEntry()
        buffer.putInt(Int32(firstEntry.tokenInfos.count))
        buffer.putInt(Int32(firstEntry.posInfos.count))
        buffer.putInt(Int32(firstEntry.featureInfos.count))

        for entry in entries {
            for value in entry.tokenInfos {
                buffer.putShort(value)
            }
            for value in entry.posInfos {
                buffer.put(value)
            }
            for value in entry.featureInfos {
                buffer.putInt(value)
            }
        }

        self.buffer = buffer
    }

    private static func calculateEntriesSize(_ entries: [BufferEntry]) -> Int {
        guard let entry = entries.first else { return 0 }

        var size = entry.tokenInfos.count * shortBytes + shortBytes
        size += entry.posInfos.count
        size += entry.featureInfos.count * integerBytes
        return size * entries.count
    }

    public func compile(_ output: DataOutput) {
        ByteBufferIO.write(output, buffer)
    }
}

/// Builds `connectionCosts.bin` from MeCab's `matrix.def`.
public struct ConnectionCostsCompiler {

    private var cardinality = 0
    private var bufferSize = 0
    private var costs: [Int16] = []

    public init() {}

    public mutating func readCosts(_ text: String) throws {
        var lines = JavaText.lines(of: text).makeIterator()

        guard let header = lines.next() else {
            throw KuromojiError.malformedSourceDictionary("matrix.def is empty")
        }

        let cardinalities = JavaText.splitWhitespace(header)
        guard cardinalities.count == 2,
              let forwardSize = Int(cardinalities[0]),
              let backwardSize = Int(cardinalities[1]),
              forwardSize > 0, backwardSize > 0
        else {
            throw KuromojiError.malformedSourceDictionary("matrix.def header: \(header)")
        }

        cardinality = backwardSize
        bufferSize = forwardSize * backwardSize
        costs = [Int16](repeating: 0, count: bufferSize)

        while let line = lines.next() {
            if line.isEmpty { continue }

            let fields = JavaText.splitWhitespace(line)
            guard fields.count == 3,
                  let forwardId = Int(fields[0]),
                  let backwardId = Int(fields[1]),
                  let cost = Int(fields[2])
            else {
                throw KuromojiError.malformedSourceDictionary("matrix.def row: \(line)")
            }

            costs[backwardId + forwardId * cardinality] = Int16(truncatingIfNeeded: cost)
        }
    }

    public func compile(_ output: DataOutput) {
        output.writeInt(cardinality)
        output.writeInt(bufferSize * 2)

        for cost in costs {
            output.writeShort(Int(cost))
        }
    }
}
