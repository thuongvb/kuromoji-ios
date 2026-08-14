//
//  Swift port of Kuromoji (Java), Copyright © 2010-2018 Atilika Inc. and contributors.
//  Modified from the original -- see NOTICE.md for the statement of changes.
//  Licensed under the Apache License, Version 2.0. See LICENSE.md.
//

import Foundation

/// Maps an FST output value to the word ids sharing that surface form.
///
/// `indices[sourceId]` points at a run in `wordIds` whose first element is the
/// run length; -1 means the source id has no entries.
public final class WordIdMap: @unchecked Sendable {

    private let indices: [Int32]
    private let wordIds: [Int32]

    public init(input: DataInput) throws {
        let arrays = try IntegerArrayIO.readArrays(input, count: 2)
        self.indices = arrays[0]
        self.wordIds = arrays[1]
    }

    public func lookUp(_ sourceId: Int) -> ArraySlice<Int32> {
        guard sourceId >= 0, sourceId < indices.count else { return [] }

        let index = Int(indices[sourceId])
        if index == -1 { return [] }

        let count = Int(wordIds[index])
        return wordIds[(index + 1)..<(index + 1 + count)]
    }
}
