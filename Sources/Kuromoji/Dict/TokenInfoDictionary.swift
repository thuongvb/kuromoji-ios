//
//  Swift port of Kuromoji (Java), Copyright © 2010-2018 Atilika Inc. and contributors.
//  Modified from the original -- see NOTICE.md for the statement of changes.
//  Licensed under the Apache License, Version 2.0. See LICENSE.md.
//

import Foundation

/// The main dictionary: every known word, its costs and its features.
public final class TokenInfoDictionary: MorphologicalDictionary, @unchecked Sendable {

    public static let tokenInfoDictionaryFileName = "tokenInfoDictionary.bin"
    public static let featureMapFileName = "tokenInfoFeaturesMap.bin"
    public static let posMapFileName = "tokenInfoPartOfSpeechMap.bin"
    public static let targetMapFileName = "tokenInfoTargetMap.bin"

    private static let leftIdField = 0
    private static let rightIdField = 1
    private static let wordCostField = 2
    private static let tokenInfoOffset = 3

    private static let featureSeparator = ","

    private let tokenInfoBuffer: TokenInfoBuffer
    private let posValues: StringValueMapBuffer
    private let stringValues: StringValueMapBuffer
    private let wordIdMap: WordIdMap

    public init(
        tokenInfoBuffer: TokenInfoBuffer,
        posValues: StringValueMapBuffer,
        stringValues: StringValueMapBuffer,
        wordIdMap: WordIdMap
    ) {
        self.tokenInfoBuffer = tokenInfoBuffer
        self.posValues = posValues
        self.stringValues = stringValues
        self.wordIdMap = wordIdMap
    }

    public static func newInstance(resolver: ResourceResolver) throws -> TokenInfoDictionary {
        TokenInfoDictionary(
            tokenInfoBuffer: try TokenInfoBuffer(
                input: DataInput(try resolver.resolve(tokenInfoDictionaryFileName))
            ),
            posValues: try StringValueMapBuffer(
                input: DataInput(try resolver.resolve(posMapFileName))
            ),
            stringValues: try StringValueMapBuffer(
                input: DataInput(try resolver.resolve(featureMapFileName))
            ),
            wordIdMap: try WordIdMap(
                input: DataInput(try resolver.resolve(targetMapFileName))
            )
        )
    }

    /// Word ids sharing the surface form that produced `sourceId`.
    public func lookupWordIds(_ sourceId: Int) -> ArraySlice<Int32> {
        wordIdMap.lookUp(sourceId)
    }

    // MARK: - MorphologicalDictionary

    public func leftId(_ wordId: Int) -> Int {
        tokenInfoBuffer.lookupTokenInfo(wordId, Self.leftIdField)
    }

    public func rightId(_ wordId: Int) -> Int {
        tokenInfoBuffer.lookupTokenInfo(wordId, Self.rightIdField)
    }

    public func wordCost(_ wordId: Int) -> Int {
        tokenInfoBuffer.lookupTokenInfo(wordId, Self.wordCostField)
    }

    public func allFeaturesArray(_ wordId: Int) -> [String] {
        let bufferEntry = tokenInfoBuffer.lookupEntry(wordId)

        var posLength = bufferEntry.posInfos.count
        let featureLength = bufferEntry.featureInfos.count

        // When a dictionary has more than 255 distinct part-of-speech values
        // they no longer fit in a byte each and are stored as shorts alongside
        // the costs instead.
        var partOfSpeechAsShorts = false
        if posLength == 0 {
            posLength = bufferEntry.tokenInfos.count - Self.tokenInfoOffset
            partOfSpeechAsShorts = true
        }

        var result = [String](repeating: "", count: posLength + featureLength)

        if partOfSpeechAsShorts {
            for i in 0..<posLength {
                let feature = Int(bufferEntry.tokenInfos[i + Self.tokenInfoOffset])
                result[i] = posValues.get(feature)
            }
        } else {
            for i in 0..<posLength {
                let feature = Int(bufferEntry.posInfos[i])
                result[i] = posValues.get(feature)
            }
        }

        for i in 0..<featureLength {
            result[i + posLength] = stringValues.get(Int(bufferEntry.featureInfos[i]))
        }

        return result
    }

    public func allFeatures(_ wordId: Int) -> String {
        let features = allFeaturesArray(wordId).map(DictionaryEntryLineParser.escape)
        return StringUtils.join(features, Self.featureSeparator)
    }

    public func feature(_ wordId: Int, _ fields: [Int]) -> String {
        if fields.count == 1 {
            return extractSingleFeature(wordId, fields[0])
        }
        return extractMultipleFeatures(wordId, fields)
    }

    private func extractSingleFeature(_ wordId: Int, _ field: Int) -> String {
        if tokenInfoBuffer.isPartOfSpeechFeature(field) {
            return posValues.get(tokenInfoBuffer.lookupPartOfSpeechFeature(wordId, field))
        }
        return stringValues.get(tokenInfoBuffer.lookupFeature(wordId, field))
    }

    private func extractMultipleFeatures(_ wordId: Int, _ fields: [Int]) -> String {
        if fields.isEmpty {
            return allFeatures(wordId)
        }
        if fields.count == 1 {
            return extractSingleFeature(wordId, fields[0])
        }

        let all = allFeaturesArray(wordId)
        let features = fields.map { DictionaryEntryLineParser.escape(all[$0]) }
        return StringUtils.join(features, Self.featureSeparator)
    }
}
