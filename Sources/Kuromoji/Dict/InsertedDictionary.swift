//
//  Swift port of Kuromoji (Java), Copyright © 2010-2018 Atilika Inc. and contributors.
//  Modified from the original -- see NOTICE.md for the statement of changes.
//  Licensed under the Apache License, Version 2.0. See LICENSE.md.
//

import Foundation

/// Features for the filler nodes inserted to repair a lattice broken by a user
/// dictionary entry. Every feature is `*`.
public final class InsertedDictionary: MorphologicalDictionary, @unchecked Sendable {

    private static let defaultFeature = "*"
    private static let featureSeparator = ","

    private let featuresArray: [String]
    private let featuresString: String

    public init(features: Int) {
        self.featuresArray = [String](repeating: Self.defaultFeature, count: features)
        self.featuresString = StringUtils.join(featuresArray, Self.featureSeparator)
    }

    public func leftId(_ wordId: Int) -> Int { 0 }

    public func rightId(_ wordId: Int) -> Int { 0 }

    public func wordCost(_ wordId: Int) -> Int { 0 }

    public func allFeatures(_ wordId: Int) -> String { featuresString }

    public func allFeaturesArray(_ wordId: Int) -> [String] { featuresArray }

    public func feature(_ wordId: Int, _ fields: [Int]) -> String {
        StringUtils.join(
            [String](repeating: Self.defaultFeature, count: fields.count),
            Self.featureSeparator
        )
    }
}
