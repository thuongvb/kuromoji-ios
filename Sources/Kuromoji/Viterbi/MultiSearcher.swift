//
//  Swift port of Kuromoji (Java), Copyright © 2010-2018 Atilika Inc. and contributors.
//  Modified from the original -- see NOTICE.md for the statement of changes.
//  Licensed under the Apache License, Version 2.0. See LICENSE.md.
//

import Foundation

/// Extends the Viterbi search to enumerate several paths in ascending cost
/// order, using Eppstein's algorithm for k shortest paths.
///
/// The lattice must already have been costed by `ViterbiSearcher`, since node
/// path costs are the input to the sidetrack construction.
final class MultiSearcher {

    private final class SidetrackEdge {
        var cost: Int
        let tail: ViterbiNode
        let head: ViterbiNode
        var nextOption: SidetrackEdge?
        var parent: SidetrackEdge?

        init(cost: Int, tail: ViterbiNode, head: ViterbiNode) {
            self.cost = cost
            self.tail = tail
            self.head = head
        }

        func setParent(_ parent: SidetrackEdge) {
            self.parent = parent
            cost += parent.cost
        }
    }

    private let costs: ConnectionCosts
    private let mode: TokenizerMode
    private unowned let viterbiSearcher: ViterbiSearcher

    private var baseCost = 0
    private var pathCosts: [Int] = []
    private var sidetracks: [ObjectIdentifier: SidetrackEdge] = [:]

    init(costs: ConnectionCosts, mode: TokenizerMode, viterbiSearcher: ViterbiSearcher) {
        self.costs = costs
        self.mode = mode
        self.viterbiSearcher = viterbiSearcher
    }

    /// Up to `maxCount` shortest paths with cost at most `OPT + costSlack`.
    func shortestPaths(
        _ lattice: ViterbiLattice,
        maxCount: Int,
        costSlack: Int
    ) -> MultiSearchResult {
        pathCosts = []
        sidetracks = [:]

        var multiSearchResult = MultiSearchResult()
        buildSidetracks(lattice)

        guard let eos = lattice.endIndexArr[0]?.first else { return multiSearchResult }

        baseCost = eos.pathCost
        let paths = self.paths(eos, maxCount: maxCount, costSlack: costSlack)

        for (i, path) in paths.enumerated() {
            multiSearchResult.add(generatePath(eos, path), cost: pathCosts[i])
        }
        return multiSearchResult
    }

    private func generatePath(_ eos: ViterbiNode, _ sidetrackEdge: SidetrackEdge?) -> [ViterbiNode] {
        var result: [ViterbiNode] = []
        var node = eos
        var edge = sidetrackEdge
        result.append(node)

        while var leftNode = node.leftNode {
            if let current = edge, current.head === node {
                leftNode = current.tail
                edge = current.parent
            }
            node = leftNode
            result.insert(node, at: 0)
        }
        return result
    }

    private func paths(
        _ eos: ViterbiNode,
        maxCount: Int,
        costSlack: Int
    ) -> [SidetrackEdge?] {
        var result: [SidetrackEdge?] = [nil]
        pathCosts.append(baseCost)

        var sidetrackHeap = PriorityQueue<SidetrackEdge> { $0.cost < $1.cost }

        var sideTrackEdge = sidetracks[ObjectIdentifier(eos)]
        while let edge = sideTrackEdge {
            sidetrackHeap.add(edge)
            sideTrackEdge = edge.nextOption
        }

        var i = 1
        while i < maxCount {
            guard let edge = sidetrackHeap.poll() else { break }
            if edge.cost > costSlack { break }

            result.append(edge)
            pathCosts.append(baseCost + edge.cost)

            var nextSidetrack = sidetracks[ObjectIdentifier(edge.tail)]
            while let candidate = nextSidetrack {
                let next = SidetrackEdge(
                    cost: candidate.cost,
                    tail: candidate.tail,
                    head: candidate.head
                )
                next.setParent(edge)
                sidetrackHeap.add(next)
                nextSidetrack = candidate.nextOption
            }
            i += 1
        }
        return result
    }

    private func buildSidetracks(_ lattice: ViterbiLattice) {
        for i in 1..<lattice.startIndexArr.count {
            guard let startNodes = lattice.startIndexArr[i],
                  let endNodes = lattice.endIndexArr[i]
            else { continue }

            for node in startNodes {
                buildSidetracksForNode(endNodes, node)
            }
        }
    }

    private func buildSidetracksForNode(_ leftNodes: [ViterbiNode], _ node: ViterbiNode) {
        let backwardConnectionId = node.leftId
        let wordCost = node.wordCost

        var sidetrackEdges: [SidetrackEdge] = []
        let nextOption = node.leftNode.flatMap { sidetracks[ObjectIdentifier($0)] }

        for leftNode in leftNodes {
            // Ignore BOS
            if leftNode.type == .known && leftNode.wordId == -1 { continue }

            var sideTrackCost = leftNode.pathCost - node.pathCost
                + wordCost
                + costs.get(leftNode.rightId, backwardConnectionId)

            if mode == .search || mode == .extended {
                sideTrackCost += viterbiSearcher.penaltyCost(node)
            }

            if leftNode !== node.leftNode {
                sidetrackEdges.append(SidetrackEdge(cost: sideTrackCost, tail: leftNode, head: node))
            }
        }

        if sidetrackEdges.isEmpty {
            sidetracks[ObjectIdentifier(node)] = nextOption
        } else {
            for i in 0..<(sidetrackEdges.count - 1) {
                sidetrackEdges[i].nextOption = sidetrackEdges[i + 1]
            }
            sidetrackEdges[sidetrackEdges.count - 1].nextOption = nextOption
            sidetracks[ObjectIdentifier(node)] = sidetrackEdges[0]
        }
    }
}
