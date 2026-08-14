//
//  Swift port of Kuromoji (Java), Copyright © 2010-2018 Atilika Inc. and contributors.
//  Modified from the original -- see NOTICE.md for the statement of changes.
//  Licensed under the Apache License, Version 2.0. See LICENSE.md.
//

import Foundation
import Kuromoji

/// Turns a dictionary's CSV rows into the entry table, the two feature string
/// maps and the word id map.
///
/// Subclass and override ``parse(_:)`` to support a dictionary with a
/// different column layout.
open class TokenInfoDictionaryCompilerBase {

    public private(set) var bufferEntries: [BufferEntry] = []
    public private(set) var surfaces: [String] = []

    var posInfo = FeatureInfoMap()
    var otherInfo = FeatureInfoMap()
    var wordIdsCompiler = WordIdMapCompiler()

    public init() {}

    /// Converts one CSV row into its part-of-speech and other features.
    open func parse(_ line: String) throws -> GenericDictionaryEntry {
        fatalError("Subclasses must override parse(_:)")
    }

    /// First pass: collects every distinct part-of-speech value so that the
    /// second pass knows whether the ids fit in a byte.
    public func analyzeTokenInfo(_ lines: [String]) throws {
        for line in lines where !line.isEmpty {
            posInfo.mapFeatures(try parse(line).partOfSpeechFeatures)
        }
    }

    /// Second pass: builds the entry table.
    public func readTokenInfo(_ lines: [String]) throws {
        let entryCount = posInfo.entryCount

        for line in lines where !line.isEmpty {
            let entry = try parse(line)

            let posFeatureIds = posInfo.mapFeatures(entry.partOfSpeechFeatures)
            let otherFeatureIds = otherInfo.mapFeatures(entry.otherFeatures)

            var bufferEntry = BufferEntry()
            bufferEntry.tokenInfos = [entry.leftId, entry.rightId, entry.wordCost]

            if entryCount <= 0xFF {
                bufferEntry.posInfos = posFeatureIds.map { UInt8(truncatingIfNeeded: $0) }
            } else {
                bufferEntry.tokenInfos.append(
                    contentsOf: posFeatureIds.map { Int16(truncatingIfNeeded: $0) }
                )
            }

            bufferEntry.featureInfos = otherFeatureIds.map { Int32($0) }

            bufferEntries.append(bufferEntry)
            surfaces.append(entry.surface)
        }
    }

    public func addMapping(_ sourceId: Int, _ wordId: Int) {
        wordIdsCompiler.addMapping(sourceId, wordId)
    }

    /// Writes the four token info files into `directory`.
    public func write(to directory: URL) throws {
        try writeDictionary(directory.appendingPathComponent(
            TokenInfoDictionary.tokenInfoDictionaryFileName
        ))
        try writeMap(
            directory.appendingPathComponent(TokenInfoDictionary.posMapFileName),
            posInfo
        )
        try writeMap(
            directory.appendingPathComponent(TokenInfoDictionary.featureMapFileName),
            otherInfo
        )
        try writeWordIds(directory.appendingPathComponent(
            TokenInfoDictionary.targetMapFileName
        ))
    }

    private func writeMap(_ url: URL, _ map: FeatureInfoMap) throws {
        let output = DataOutput()
        StringValueMapBuffer(features: map.invert()).write(output)
        try output.data.write(to: url)
    }

    private func writeDictionary(_ url: URL) throws {
        let output = DataOutput()
        TokenInfoBufferCompiler(entries: bufferEntries).compile(output)
        try output.data.write(to: url)
    }

    private func writeWordIds(_ url: URL) throws {
        let output = DataOutput()
        wordIdsCompiler.write(output)
        try output.data.write(to: url)
    }
}

/// IPADIC column layout.
public final class IPADICTokenInfoDictionaryCompiler: TokenInfoDictionaryCompilerBase {

    private enum Field {
        static let partOfSpeechLevel1 = 4
        static let partOfSpeechLevel2 = 5
        static let partOfSpeechLevel3 = 6
        static let partOfSpeechLevel4 = 7
        static let conjugationType = 8
        static let conjugationForm = 9
        static let baseForm = 10
        static let reading = 11
        static let pronunciation = 12
    }

    public override func parse(_ line: String) throws -> GenericDictionaryEntry {
        let fields = try DictionaryEntryLineParser.parseLine(line)

        guard fields.count > Field.pronunciation,
              let leftId = Int16(fields[DictionaryField.leftId]),
              let rightId = Int16(fields[DictionaryField.rightId]),
              let wordCost = Int(fields[DictionaryField.wordCost])
        else {
            throw KuromojiError.malformedSourceDictionary("IPADIC row: \(line)")
        }

        return GenericDictionaryEntry(
            surface: fields[DictionaryField.surface],
            leftId: leftId,
            rightId: rightId,
            wordCost: wordCost,
            partOfSpeechFeatures: [
                fields[Field.partOfSpeechLevel1],
                fields[Field.partOfSpeechLevel2],
                fields[Field.partOfSpeechLevel3],
                fields[Field.partOfSpeechLevel4],
                fields[Field.conjugationType],
                fields[Field.conjugationForm]
            ],
            otherFeatures: [
                fields[Field.baseForm],
                fields[Field.reading],
                fields[Field.pronunciation]
            ]
        )
    }
}
