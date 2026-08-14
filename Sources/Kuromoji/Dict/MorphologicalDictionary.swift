//
//  Swift port of Kuromoji (Java), Copyright © 2010-2018 Atilika Inc. and contributors.
//  Modified from the original -- see NOTICE.md for the statement of changes.
//  Licensed under the Apache License, Version 2.0. See LICENSE.md.
//

import Foundation

/// A source of per-word costs and features.
///
/// Named `MorphologicalDictionary` rather than `Dictionary` to avoid shadowing
/// the standard library type; this is `com.atilika.kuromoji.dict.Dictionary`.
public protocol MorphologicalDictionary: AnyObject, Sendable {

    /// Left context id of the specified word.
    func leftId(_ wordId: Int) -> Int

    /// Right context id of the specified word.
    func rightId(_ wordId: Int) -> Int

    /// Cost of the specified word.
    func wordCost(_ wordId: Int) -> Int

    /// All features of the specified word as one comma-separated string.
    func allFeatures(_ wordId: Int) -> String

    /// All features of the specified word.
    func allFeaturesArray(_ wordId: Int) -> [String]

    /// One or more specific features, joined by commas. Expert API.
    func feature(_ wordId: Int, _ fields: [Int]) -> String
}

extension MorphologicalDictionary {
    public func feature(_ wordId: Int, _ field: Int) -> String {
        feature(wordId, [field])
    }
}

public enum DictionaryField {
    public static let surface = 0
    public static let leftId = 1
    public static let rightId = 2
    public static let wordCost = 3
}

/// A dictionary row as read from a MeCab CSV source file.
public struct GenericDictionaryEntry {

    public let surface: String
    public let leftId: Int16
    public let rightId: Int16
    public let wordCost: Int16
    public let partOfSpeechFeatures: [String]
    public let otherFeatures: [String]

    public init(
        surface: String,
        leftId: Int16,
        rightId: Int16,
        wordCost: Int,
        partOfSpeechFeatures: [String],
        otherFeatures: [String]
    ) {
        self.surface = surface
        self.leftId = leftId
        self.rightId = rightId
        // Work-around carried over from the Java version, for UniDic NEologd
        // costs that fall outside the short range
        if wordCost < Int(Int16.min) {
            self.wordCost = Int16.min
        } else if wordCost > Int(Int16.max) {
            self.wordCost = Int16.max
        } else {
            self.wordCost = Int16(wordCost)
        }
        self.partOfSpeechFeatures = partOfSpeechFeatures
        self.otherFeatures = otherFeatures
    }
}
