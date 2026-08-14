//
//  Swift port of Kuromoji (Java), Copyright © 2010-2018 Atilika Inc. and contributors.
//  Modified from the original -- see NOTICE.md for the statement of changes.
//  Licensed under the Apache License, Version 2.0. See LICENSE.md.
//

import Foundation

/// Combines the per-sentence multi-search results of a split input back into
/// whole-text tokenizations, keeping the cheapest combinations.
public struct MultiSearchMerger {

    private let maxCount: Int
    private let costSlack: Int

    private var baseCost = 0
    private var suffixCostLowerBounds: [Int] = []

    public init(maxCount: Int, costSlack: Int) {
        self.maxCount = maxCount
        self.costSlack = costSlack
    }

    private struct MergeBuilder {
        var cost = 0
        var indices: [Int] = []

        mutating func add(_ index: Int, _ results: [MultiSearchResult]) {
            indices.append(index)
            cost += results[indices.count - 1].cost(index)
        }

        func buildList(_ results: [MultiSearchResult]) -> [ViterbiNode] {
            var result: [ViterbiNode] = []
            for (i, index) in indices.enumerated() {
                result.append(contentsOf: results[i].tokenizedResult(index))
            }
            return result
        }
    }

    private struct MergePair {
        let leftIndex: Int
        let rightIndex: Int
        let cost: Int
    }

    public mutating func merge(_ results: [MultiSearchResult]) -> MultiSearchResult {
        if results.isEmpty {
            return MultiSearchResult()
        }

        suffixCostLowerBounds = [Int](repeating: 0, count: results.count)
        suffixCostLowerBounds[results.count - 1] = results[results.count - 1].cost(0)
        for i in stride(from: results.count - 2, through: 0, by: -1) {
            suffixCostLowerBounds[i] = results[i].cost(0) + suffixCostLowerBounds[i + 1]
        }
        baseCost = suffixCostLowerBounds[0]

        var merged = MultiSearchResult()
        var builders: [MergeBuilder] = []

        for i in 0..<results[0].count {
            if costLowerBound(results[0].cost(i), 0) - baseCost > costSlack || i == maxCount {
                break
            }

            var newBuilder = MergeBuilder()
            newBuilder.add(i, results)
            builders.append(newBuilder)
        }

        for i in 1..<max(results.count, 1) {
            builders = mergeStep(builders, results, i)
        }

        for builder in builders {
            merged.add(builder.buildList(results), cost: builder.cost)
        }

        return merged
    }

    private func mergeStep(
        _ builders: [MergeBuilder],
        _ results: [MultiSearchResult],
        _ currentIndex: Int
    ) -> [MergeBuilder] {
        let nextResult = results[currentIndex]
        var pairHeap = PriorityQueue<MergePair> { $0.cost < $1.cost }
        var result: [MergeBuilder] = []

        if builders.isEmpty || nextResult.count == 0 {
            return result
        }

        pairHeap.add(
            MergePair(leftIndex: 0, rightIndex: 0, cost: builders[0].cost + nextResult.cost(0))
        )

        var visited = Set<Int>()

        while result.count < maxCount, !pairHeap.isEmpty {
            guard let top = pairHeap.poll() else { break }

            if costLowerBound(top.cost, currentIndex) - baseCost > costSlack {
                break
            }

            let i = top.leftIndex
            let j = top.rightIndex

            var nextBuilder = MergeBuilder()
            for index in builders[i].indices {
                nextBuilder.add(index, results)
            }
            nextBuilder.add(j, results)
            result.append(nextBuilder)

            if i + 1 < builders.count {
                let positionValue = self.positionValue(i + 1, j)
                if !visited.contains(positionValue) {
                    pairHeap.add(
                        MergePair(
                            leftIndex: i + 1,
                            rightIndex: j,
                            cost: builders[i + 1].cost + nextResult.cost(j)
                        )
                    )
                    visited.insert(positionValue)
                }
            }
            if j + 1 < nextResult.count {
                let positionValue = self.positionValue(i, j + 1)
                if !visited.contains(positionValue) {
                    pairHeap.add(
                        MergePair(
                            leftIndex: i,
                            rightIndex: j + 1,
                            cost: builders[i].cost + nextResult.cost(j + 1)
                        )
                    )
                    visited.insert(positionValue)
                }
            }
        }

        return result
    }

    private func positionValue(_ i: Int, _ j: Int) -> Int {
        (maxCount + 1) * i + j
    }

    private func costLowerBound(_ currentCost: Int, _ index: Int) -> Int {
        if index + 1 < suffixCostLowerBounds.count {
            return currentCost + suffixCostLowerBounds[index + 1]
        }
        return currentCost
    }
}
