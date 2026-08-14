//
//  Swift port of Kuromoji (Java), Copyright © 2010-2018 Atilika Inc. and contributors.
//  Modified from the original -- see NOTICE.md for the statement of changes.
//  Licensed under the Apache License, Version 2.0. See LICENSE.md.
//

import Foundation
import Kuromoji

/// Builds `characterDefinitions.bin` from MeCab's `char.def`.
public struct CharacterDefinitionsCompiler {

    private var categoryDefinitions: [String: [Int32]] = [:]
    private var codepointCategories = [Set<String>?](repeating: nil, count: 65536)

    public init() {}

    public mutating func readCharacterDefinition(_ text: String) throws {
        for rawLine in JavaText.lines(of: text) {
            // Strip comments
            let line = JavaText.stripCommentAndPrecedingSpace(rawLine)

            // Skip empty and comment lines
            if line.isEmpty { continue }

            if isCategoryEntry(line) {
                try parseCategory(line)
            } else {
                try parseMapping(line)
            }
        }
    }

    private func isCategoryEntry(_ line: String) -> Bool {
        !line.hasPrefix("0x")
    }

    private mutating func parseCategory(_ line: String) throws {
        let values = JavaText.splitWhitespace(line)

        guard values.count >= 4,
              let invoke = Int32(values[1]),
              let group = Int32(values[2]),
              let length = Int32(values[3])
        else {
            throw KuromojiError.malformedSourceDictionary("char.def category: \(line)")
        }

        categoryDefinitions[values[0]] = [invoke, group, length]
    }

    private mutating func parseMapping(_ line: String) throws {
        let values = JavaText.splitWhitespace(line)

        guard values.count >= 2 else {
            throw KuromojiError.malformedSourceDictionary("char.def mapping: \(line)")
        }

        let codepointString = values[0]
        let categories = Array(values[1...])

        if codepointString.contains("..") {
            let bounds = codepointString.components(separatedBy: "..")
            guard bounds.count == 2,
                  let lower = JavaText.decodeInteger(bounds[0]),
                  let upper = JavaText.decodeInteger(bounds[1])
            else {
                throw KuromojiError.malformedSourceDictionary("char.def range: \(line)")
            }

            for codepoint in lower...max(lower, upper) {
                addMapping(codepoint, categories)
            }
        } else {
            guard let codepoint = JavaText.decodeInteger(codepointString) else {
                throw KuromojiError.malformedSourceDictionary("char.def codepoint: \(line)")
            }
            addMapping(codepoint, categories)
        }
    }

    private mutating func addMapping(_ codepoint: Int, _ categories: [String]) {
        guard codepoint >= 0, codepoint < codepointCategories.count else { return }

        if codepointCategories[codepoint] == nil {
            codepointCategories[codepoint] = []
        }
        codepointCategories[codepoint]!.formUnion(categories)
    }

    /// Category name to id, ordered by name so that ids are stable.
    public func makeCharacterCategoryMap() -> [String: Int] {
        var mapping: [String: Int] = [:]
        for (index, category) in sortedCategoryNames().enumerated() {
            mapping[category] = index
        }
        return mapping
    }

    private func sortedCategoryNames() -> [String] {
        categoryDefinitions.keys.sorted { $0.javaCompare(to: $1) < 0 }
    }

    private func makeCharacterDefinitions() -> [[Int32]?] {
        let categoryMap = makeCharacterCategoryMap()
        var array = [[Int32]?](repeating: nil, count: categoryMap.count)

        for (category, values) in categoryDefinitions {
            array[categoryMap[category]!] = values
        }
        return array
    }

    private func makeCharacterMappings() -> [[Int32]?] {
        let categoryMap = makeCharacterCategoryMap()
        var array = [[Int32]?](repeating: nil, count: codepointCategories.count)

        for i in 0..<codepointCategories.count {
            guard let categories = codepointCategories[i] else { continue }
            array[i] = categories
                .sorted { $0.javaCompare(to: $1) < 0 }
                .map { Int32(categoryMap[$0]!) }
        }
        return array
    }

    private func makeCharacterCategorySymbols() -> [String] {
        sortedCategoryNames()
    }

    public func compile(_ output: DataOutput) throws {
        IntegerArrayIO.writeSparseArray2D(output, makeCharacterDefinitions())
        IntegerArrayIO.writeSparseArray2D(output, makeCharacterMappings())
        try StringArrayIO.writeArray(output, makeCharacterCategorySymbols())
    }
}

/// Builds `unknownDictionary.bin` from MeCab's `unk.def`.
public struct UnknownDictionaryCompiler {

    private let categoryMap: [String: Int]
    private var dictionaryEntries: [GenericDictionaryEntry] = []

    public init(categoryMap: [String: Int]) {
        self.categoryMap = categoryMap
    }

    public mutating func readUnknownDefinition(_ text: String) throws {
        for line in JavaText.lines(of: text) {
            dictionaryEntries.append(try UnknownDictionaryEntryParser.parse(line))
        }
    }

    public func makeCosts() -> [[Int32]] {
        dictionaryEntries.map {
            [Int32($0.leftId), Int32($0.rightId), Int32($0.wordCost)]
        }
    }

    public func makeFeatures() -> [[String]] {
        dictionaryEntries.map { $0.partOfSpeechFeatures + $0.otherFeatures }
    }

    public func makeCategoryReferences() -> [[Int32]] {
        var entries = [[Int32]](repeating: [], count: categoryMap.count)
        for (category, categoryId) in categoryMap {
            entries[categoryId] = entryIndices(category)
        }
        return entries
    }

    private func entryIndices(_ surface: String) -> [Int32] {
        dictionaryEntries.enumerated()
            .filter { $0.element.surface == surface }
            .map { Int32($0.offset) }
    }

    public func compile(_ output: DataOutput) throws {
        IntegerArrayIO.writeArray2D(output, makeCosts())
        IntegerArrayIO.writeArray2D(output, makeCategoryReferences())
        try StringArrayIO.writeArray2D(output, makeFeatures())
    }
}

/// Parses an `unk.def` row.
public enum UnknownDictionaryEntryParser {

    /// The layout matches the IPADIC entry parser, which is correct for every
    /// dictionary supported so far.
    public static func parse(_ entry: String) throws -> GenericDictionaryEntry {
        let fields = try DictionaryEntryLineParser.parseLine(entry)

        guard fields.count >= 10,
              let leftId = Int16(fields[1]),
              let rightId = Int16(fields[2]),
              let wordCost = Int(fields[3])
        else {
            throw KuromojiError.malformedSourceDictionary("unk.def row: \(entry)")
        }

        return GenericDictionaryEntry(
            surface: fields[0],
            leftId: leftId,
            rightId: rightId,
            wordCost: wordCost,
            partOfSpeechFeatures: Array(fields[4..<10]),
            otherFeatures: Array(fields[10...])
        )
    }
}
