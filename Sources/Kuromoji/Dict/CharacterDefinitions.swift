//
//  Swift port of Kuromoji (Java), Copyright © 2010-2018 Atilika Inc. and contributors.
//  Modified from the original -- see NOTICE.md for the statement of changes.
//  Licensed under the Apache License, Version 2.0. See LICENSE.md.
//

import Foundation

/// Character category table driving unknown-word handling, compiled from
/// MeCab's `char.def`.
public final class CharacterDefinitions: @unchecked Sendable {

    public static let fileName = "characterDefinitions.bin"

    public static let invoke = 0
    public static let group = 1

    private static let defaultCategoryName = "DEFAULT"

    private let categoryDefinitions: [[Int32]?]
    private var codepointMappings: [[Int32]?]
    private let categorySymbols: [String]
    private var defaultCategory: [Int32]

    public init(
        categoryDefinitions: [[Int32]?],
        codepointMappings: [[Int32]?],
        categorySymbols: [String]
    ) throws {
        self.categoryDefinitions = categoryDefinitions
        self.codepointMappings = codepointMappings
        self.categorySymbols = categorySymbols
        self.defaultCategory = []
        self.defaultCategory = try lookupCategories([Self.defaultCategoryName])
    }

    /// Categories a code unit belongs to, falling back to `DEFAULT`.
    public func lookupCategories(_ c: UInt16) -> [Int32] {
        guard let mappings = codepointMappings[Int(c)] else {
            return defaultCategory
        }
        return mappings
    }

    /// `[invoke, group, length]` for a category id.
    public func lookupDefinition(_ category: Int) -> [Int32] {
        categoryDefinitions[category] ?? []
    }

    public static func newInstance(resolver: ResourceResolver) throws -> CharacterDefinitions {
        let input = DataInput(try resolver.resolve(fileName))

        let definitions = try IntegerArrayIO.readSparseArray2D(input)
        let mappings = try IntegerArrayIO.readSparseArray2D(input)
        let symbols = try StringArrayIO.readArray(input)

        return try CharacterDefinitions(
            categoryDefinitions: definitions,
            codepointMappings: mappings,
            categorySymbols: symbols
        )
    }

    /// Overrides the categories of a single character. Used by the nakaguro
    /// split option.
    public func setCategories(_ c: UInt16, _ categoryNames: [String]) throws {
        codepointMappings[Int(c)] = try lookupCategories(categoryNames)
    }

    private func lookupCategories(_ categoryNames: [String]) throws -> [Int32] {
        var categories = [Int32](repeating: 0, count: categoryNames.count)

        for (i, category) in categoryNames.enumerated() {
            var categoryIndex = -1

            for (j, symbol) in categorySymbols.enumerated() where category == symbol {
                categoryIndex = j
            }

            guard categoryIndex >= 0 else {
                throw KuromojiError.unknownCharacterCategory(category)
            }

            categories[i] = Int32(categoryIndex)
        }

        return categories
    }
}
