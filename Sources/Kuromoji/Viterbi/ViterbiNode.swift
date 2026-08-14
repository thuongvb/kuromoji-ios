//
//  Swift port of Kuromoji (Java), Copyright © 2010-2018 Atilika Inc. and contributors.
//  Modified from the original -- see NOTICE.md for the statement of changes.
//  Licensed under the Apache License, Version 2.0. See LICENSE.md.
//

import Foundation

public final class ViterbiNode {

    public enum NodeType: Int, CaseIterable, Sendable {
        case known
        case unknown
        case user
        case inserted
    }

    public let wordId: Int
    public let surface: JString
    public let leftId: Int
    public let rightId: Int

    /// Word cost for this node.
    public let wordCost: Int

    /// Minimum path cost found so far.
    public var pathCost: Int = 0

    public var leftNode: ViterbiNode?

    public let type: NodeType
    public let startIndex: Int

    public init(
        wordId: Int,
        surface: JString,
        leftId: Int,
        rightId: Int,
        wordCost: Int,
        startIndex: Int,
        type: NodeType
    ) {
        self.wordId = wordId
        self.surface = surface
        self.leftId = leftId
        self.rightId = rightId
        self.wordCost = wordCost
        self.startIndex = startIndex
        self.type = type
    }

    public convenience init(
        wordId: Int,
        surface: JString,
        dictionary: MorphologicalDictionary,
        startIndex: Int,
        type: NodeType
    ) {
        self.init(
            wordId: wordId,
            surface: surface,
            leftId: dictionary.leftId(wordId),
            rightId: dictionary.rightId(wordId),
            wordCost: dictionary.wordCost(wordId),
            startIndex: startIndex,
            type: type
        )
    }
}
