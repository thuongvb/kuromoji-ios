//
//  Swift port of Kuromoji (Java), Copyright © 2010-2018 Atilika Inc. and contributors.
//  Modified from the original -- see NOTICE.md for the statement of changes.
//  Licensed under the Apache License, Version 2.0. See LICENSE.md.
//

import Foundation

/// Candidate nodes indexed by the position where they start and where they end.
public final class ViterbiLattice {

    static let bos = JString("BOS")
    static let eos = JString("EOS")

    public let dimension: Int

    /// `startIndexArr[i]` is nil when no node starts at `i`.
    public private(set) var startIndexArr: [[ViterbiNode]?]
    public private(set) var endIndexArr: [[ViterbiNode]?]

    public init(dimension: Int) {
        self.dimension = dimension
        self.startIndexArr = [[ViterbiNode]?](repeating: nil, count: dimension)
        self.endIndexArr = [[ViterbiNode]?](repeating: nil, count: dimension)
    }

    public func addBos() {
        let bosNode = ViterbiNode(
            wordId: -1,
            surface: Self.bos,
            leftId: 0,
            rightId: 0,
            wordCost: 0,
            startIndex: -1,
            type: .known
        )
        addNode(bosNode, 0, 1)
    }

    public func addEos() {
        let eosNode = ViterbiNode(
            wordId: -1,
            surface: Self.eos,
            leftId: 0,
            rightId: 0,
            wordCost: 0,
            startIndex: dimension - 1,
            type: .known
        )
        addNode(eosNode, dimension - 1, 0)
    }

    public func addNode(_ node: ViterbiNode, _ start: Int, _ end: Int) {
        if startIndexArr[start] == nil { startIndexArr[start] = [] }
        startIndexArr[start]!.append(node)

        if endIndexArr[end] == nil { endIndexArr[end] = [] }
        endIndexArr[end]!.append(node)
    }

    func tokenEndsWhereCurrentTokenStarts(_ startIndex: Int) -> Bool {
        endIndexArr[startIndex + 1] != nil
    }
}
