//
//  Swift port of Kuromoji (Java), Copyright © 2010-2018 Atilika Inc. and contributors.
//  Modified from the original -- see NOTICE.md for the statement of changes.
//  Licensed under the Apache License, Version 2.0. See LICENSE.md.
//

import Foundation

/// A set of alternative tokenizations with their costs, cheapest first.
public struct MultiSearchResult {

    public private(set) var tokenizedResults: [[ViterbiNode]] = []
    public private(set) var costs: [Int] = []

    public init() {}

    public mutating func add(_ tokenizedResult: [ViterbiNode], cost: Int) {
        tokenizedResults.append(tokenizedResult)
        costs.append(cost)
    }

    public func tokenizedResult(_ index: Int) -> [ViterbiNode] {
        tokenizedResults[index]
    }

    public func cost(_ index: Int) -> Int {
        costs[index]
    }

    public var count: Int { costs.count }
}
