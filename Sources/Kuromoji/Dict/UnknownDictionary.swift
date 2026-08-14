//
//  Swift port of Kuromoji (Java), Copyright © 2010-2018 Atilika Inc. and contributors.
//  Modified from the original -- see NOTICE.md for the statement of changes.
//  Licensed under the Apache License, Version 2.0. See LICENSE.md.
//

import Foundation

/// Costs and features for words absent from the main dictionary, keyed by
/// character category (MeCab's `unk.def`).
public final class UnknownDictionary: MorphologicalDictionary, @unchecked Sendable {

    public static let fileName = "unknownDictionary.bin"

    private static let defaultFeature = "*"
    private static let featureSeparator = ","

    private let entries: [[Int32]]
    private let costs: [[Int32]]
    private let features: [[String]]
    private let totalFeatures: Int

    public let characterDefinition: CharacterDefinitions

    public init(
        characterDefinition: CharacterDefinitions,
        entries: [[Int32]],
        costs: [[Int32]],
        features: [[String]],
        totalFeatures: Int
    ) {
        self.characterDefinition = characterDefinition
        self.entries = entries
        self.costs = costs
        self.features = features
        self.totalFeatures = totalFeatures
    }

    public convenience init(
        characterDefinition: CharacterDefinitions,
        entries: [[Int32]],
        costs: [[Int32]],
        features: [[String]]
    ) {
        self.init(
            characterDefinition: characterDefinition,
            entries: entries,
            costs: costs,
            features: features,
            totalFeatures: features.count
        )
    }

    public static func newInstance(
        resolver: ResourceResolver,
        characterDefinitions: CharacterDefinitions,
        totalFeatures: Int
    ) throws -> UnknownDictionary {
        let input = DataInput(try resolver.resolve(fileName))

        let costs = try IntegerArrayIO.readArray2D(input)
        let references = try IntegerArrayIO.readArray2D(input)
        let features = try StringArrayIO.readArray2D(input)

        return UnknownDictionary(
            characterDefinition: characterDefinitions,
            entries: references,
            costs: costs,
            features: features,
            totalFeatures: totalFeatures
        )
    }

    /// Word ids registered for a character category.
    public func lookupWordIds(_ categoryId: Int) -> [Int32] {
        entries[categoryId]
    }

    // MARK: - MorphologicalDictionary

    public func leftId(_ wordId: Int) -> Int { Int(costs[wordId][0]) }

    public func rightId(_ wordId: Int) -> Int { Int(costs[wordId][1]) }

    public func wordCost(_ wordId: Int) -> Int { Int(costs[wordId][2]) }

    public func allFeatures(_ wordId: Int) -> String {
        StringUtils.join(allFeaturesArray(wordId), Self.featureSeparator)
    }

    public func allFeaturesArray(_ wordId: Int) -> [String] {
        if totalFeatures == features.count {
            return features[wordId]
        }

        var allFeatures = [String](repeating: Self.defaultFeature, count: totalFeatures)
        let basicFeatures = features[wordId]

        for i in 0..<min(basicFeatures.count, totalFeatures) {
            allFeatures[i] = basicFeatures[i]
        }

        return allFeatures
    }

    public func feature(_ wordId: Int, _ fields: [Int]) -> String {
        let all = allFeaturesArray(wordId)
        return StringUtils.join(fields.map { all[$0] }, Self.featureSeparator)
    }
}
