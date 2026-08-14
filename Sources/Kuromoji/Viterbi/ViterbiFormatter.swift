//
//  Swift port of Kuromoji (Java), Copyright © 2010-2018 Atilika Inc. and contributors.
//  Modified from the original -- see NOTICE.md for the statement of changes.
//  Licensed under the Apache License, Version 2.0. See LICENSE.md.
//

import Foundation

/// Renders a lattice as a Graphviz DOT graph, for inspecting how a piece of
/// text was analysed.
public final class ViterbiFormatter {

    private static let bosLabel = "BOS"
    private static let eosLabel = "EOS"
    private static let fontName = "Helvetica"

    private let costs: ConnectionCosts
    private var nodeIds = Set<ObjectIdentifier>()
    private var bestPathMap: [ObjectIdentifier: ObjectIdentifier] = [:]
    private var foundBOS = false

    public init(costs: ConnectionCosts) {
        self.costs = costs
    }

    public func format(_ lattice: ViterbiLattice, bestPath: [ViterbiNode]? = nil) -> String {
        initBestPathMap(bestPath)
        return formatHeader() + formatNodes(lattice) + "}"
    }

    private func initBestPathMap(_ bestPath: [ViterbiNode]?) {
        bestPathMap.removeAll()

        guard let bestPath, bestPath.count > 1 else { return }

        for i in 0..<(bestPath.count - 1) {
            bestPathMap[ObjectIdentifier(bestPath[i])] = ObjectIdentifier(bestPath[i + 1])
        }
    }

    private func formatNodes(_ lattice: ViterbiLattice) -> String {
        nodeIds.removeAll()
        foundBOS = false

        var builder = ""

        for i in 1..<lattice.endIndexArr.count {
            guard let ends = lattice.endIndexArr[i],
                  let starts = lattice.startIndexArr[i]
            else { continue }

            for from in ends {
                builder += formatNodeIfNew(from)
                for to in starts {
                    builder += formatNodeIfNew(to)
                    builder += formatEdge(from, to)
                }
            }
        }
        return builder
    }

    private func formatNodeIfNew(_ node: ViterbiNode) -> String {
        let id = ObjectIdentifier(node)
        guard !nodeIds.contains(id) else { return "" }
        nodeIds.insert(id)
        return formatNode(node)
    }

    private func formatHeader() -> String {
        """
        digraph viterbi {
        graph [ fontsize=30 labelloc="t" label="" splines=true overlap=false rankdir = "LR" ];
        # A2 paper size
        size = "34.4,16.5";
        # try to fill paper
        ratio = fill;
        edge [ fontname="\(Self.fontName)" fontcolor="red" color="#606060" ]
        node [ style="filled" fillcolor="#e8e8f0" shape="Mrecord" fontname="\(Self.fontName)" ]

        """
    }

    private func formatEdge(_ from: ViterbiNode, _ to: ViterbiNode) -> String {
        if bestPathMap[ObjectIdentifier(from)] == ObjectIdentifier(to) {
            return formatEdge(
                from,
                to,
                "color=\"#40e050\" fontcolor=\"#40a050\" penwidth=3 fontsize=20 "
            )
        }
        return formatEdge(from, to, "")
    }

    private func formatEdge(_ from: ViterbiNode, _ to: ViterbiNode, _ attributes: String) -> String {
        "\(nodeId(from)) -> \(nodeId(to)) [ label=\"\(cost(from, to))\" \(attributes)  ]\n"
    }

    private func formatNode(_ node: ViterbiNode) -> String {
        var builder = "\"\(nodeId(node))\" [ label=\(formatNodeLabel(node))"

        switch node.type {
        case .user:
            builder += " fillcolor=\"#e8f8e8\""
        case .unknown:
            builder += " fillcolor=\"#f8e8f8\""
        case .inserted:
            builder += " fillcolor=\"#ffe8e8\""
        case .known:
            break
        }

        return builder + " ]"
    }

    private func formatNodeLabel(_ node: ViterbiNode) -> String {
        """
        <<table border="0" cellborder="0">\
        <tr><td>\(nodeLabel(node))</td></tr>\
        <tr><td><font color="blue">\(node.wordCost)</font></td></tr>\
        </table>>
        """
    }

    private func nodeId(_ node: ViterbiNode) -> String {
        String(UInt(bitPattern: ObjectIdentifier(node).hashValue))
    }

    private func nodeLabel(_ node: ViterbiNode) -> String {
        guard node.type == .known, node.wordId == 0 else {
            return node.surface.stringValue
        }

        if foundBOS {
            return Self.eosLabel
        }
        foundBOS = true
        return Self.bosLabel
    }

    private func cost(_ from: ViterbiNode, _ to: ViterbiNode) -> Int {
        costs.get(from.leftId, to.rightId)
    }
}
