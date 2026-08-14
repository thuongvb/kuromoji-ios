//
//  Swift port of Kuromoji (Java), Copyright © 2010-2018 Atilika Inc. and contributors.
//  Modified from the original -- see NOTICE.md for the statement of changes.
//  Licensed under the Apache License, Version 2.0. See LICENSE.md.
//

import Foundation

/// Finds the lowest-cost path (or paths) through a lattice.
public final class ViterbiSearcher: @unchecked Sendable {

    private static let defaultCost = Int(Int32.max)

    private let costs: ConnectionCosts
    private let unknownDictionary: UnknownDictionary

    private let kanjiPenaltyLengthThreshold: Int
    private let otherPenaltyLengthThreshold: Int
    private let kanjiPenalty: Int
    private let otherPenalty: Int

    private let mode: TokenizerMode

    public init(
        mode: TokenizerMode,
        costs: ConnectionCosts,
        unknownDictionary: UnknownDictionary,
        penalties: [Int]
    ) {
        if penalties.count >= 4 {
            self.kanjiPenaltyLengthThreshold = penalties[0]
            self.kanjiPenalty = penalties[1]
            self.otherPenaltyLengthThreshold = penalties[2]
            self.otherPenalty = penalties[3]
        } else {
            self.kanjiPenaltyLengthThreshold = 0
            self.kanjiPenalty = 0
            self.otherPenaltyLengthThreshold = 0
            self.otherPenalty = 0
        }

        self.mode = mode
        self.costs = costs
        self.unknownDictionary = unknownDictionary
    }

    /// The best path through the lattice, from BOS to EOS inclusive.
    public func search(_ lattice: ViterbiLattice) -> [ViterbiNode] {
        calculatePathCosts(lattice)
        guard let eos = lattice.endIndexArr[0]?.first else { return [] }
        return backtrackBestPath(eos)
    }

    /// Up to `maxCount` paths whose cost is at most `OPT + costSlack`, in
    /// ascending cost order.
    public func searchMultiple(
        _ lattice: ViterbiLattice,
        maxCount: Int,
        costSlack: Int
    ) -> MultiSearchResult {
        calculatePathCosts(lattice)
        // A MultiSearcher carries per-search mutable state, so it is created
        // per call rather than held on the searcher. That is what makes
        // multiTokenize safe to call concurrently.
        let multiSearcher = MultiSearcher(costs: costs, mode: mode, viterbiSearcher: self)
        return multiSearcher.shortestPaths(lattice, maxCount: maxCount, costSlack: costSlack)
    }

    private func calculatePathCosts(_ lattice: ViterbiLattice) {
        for i in 1..<lattice.startIndexArr.count {
            // Skip indices with no candidate nodes, or with no previous node
            guard let startNodes = lattice.startIndexArr[i],
                  let endNodes = lattice.endIndexArr[i]
            else { continue }

            for node in startNodes {
                updateNode(endNodes, node)
            }
        }
    }

    private func updateNode(_ viterbiNodes: [ViterbiNode], _ node: ViterbiNode) {
        let backwardConnectionId = node.leftId
        let wordCost = node.wordCost
        var leastPathCost = Self.defaultCost

        for leftNode in viterbiNodes {
            // cost = [total cost from BOS to previous node]
            //      + [connection cost between previous node and current node]
            //      + [word cost]
            var pathCost = leftNode.pathCost
                + costs.get(leftNode.rightId, backwardConnectionId)
                + wordCost

            // Extra cost for long nodes in search mode
            if mode == .search || mode == .extended {
                pathCost += penaltyCost(node)
            }

            if pathCost < leastPathCost {
                leastPathCost = pathCost
                node.pathCost = leastPathCost
                node.leftNode = leftNode
            }
        }
    }

    func penaltyCost(_ node: ViterbiNode) -> Int {
        var pathCost = 0
        let surface = node.surface
        let length = surface.length

        if length > kanjiPenaltyLengthThreshold {
            if isKanjiOnly(surface) {
                pathCost += (length - kanjiPenaltyLengthThreshold) * kanjiPenalty
            } else if length > otherPenaltyLengthThreshold {
                pathCost += (length - otherPenaltyLengthThreshold) * otherPenalty
            }
        }
        return pathCost
    }

    private func isKanjiOnly(_ surface: JString) -> Bool {
        for i in 0..<surface.length
        where !UnicodeBlocks.isCJKUnifiedIdeograph(surface.charAt(i)) {
            return false
        }
        return true
    }

    private func backtrackBestPath(_ eos: ViterbiNode) -> [ViterbiNode] {
        var node = eos
        var result: [ViterbiNode] = [node]

        while let leftNode = node.leftNode {
            if mode == .extended && leftNode.type == .unknown {
                // Extended mode converts an unknown word into unigram nodes.
                // Upstream appends them at the end of the list rather than
                // splicing them in place; kept identical so that both runtimes
                // produce the same output.
                result.append(contentsOf: convertUnknownWordToUnigramNodes(leftNode))
            } else {
                result.insert(leftNode, at: 0)
            }
            node = leftNode
        }
        return result
    }

    private func convertUnknownWordToUnigramNodes(_ node: ViterbiNode) -> [ViterbiNode] {
        var uniGramNodes: [ViterbiNode] = []
        let unigramWordId = 0
        let surface = node.surface

        var i = surface.length
        while i > 0 {
            let word = surface.substring(i - 1, i)
            let startIndex = node.startIndex + i - 1

            uniGramNodes.insert(
                ViterbiNode(
                    wordId: unigramWordId,
                    surface: word,
                    dictionary: unknownDictionary,
                    startIndex: startIndex,
                    type: .unknown
                ),
                at: 0
            )
            i -= 1
        }

        return uniGramNodes
    }
}
