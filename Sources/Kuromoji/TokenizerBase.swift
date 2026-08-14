//
//  Swift port of Kuromoji (Java), Copyright © 2010-2018 Atilika Inc. and contributors.
//  Modified from the original -- see NOTICE.md for the statement of changes.
//  Licensed under the Apache License, Version 2.0. See LICENSE.md.
//

import Foundation

/// How aggressively compound words are segmented.
public enum TokenizerMode: Sendable {
    /// The default mode.
    case normal
    /// Uses a heuristic to segment compound nouns (複合名詞) into their parts.
    case search
    /// As `search`, but emits unigram tokens for unknown terms.
    case extended
}

/// The set of binary dictionaries a tokenizer runs on.
public struct DictionarySet: Sendable {

    public let fst: FST
    public let connectionCosts: ConnectionCosts
    public let tokenInfoDictionary: TokenInfoDictionary
    public let characterDefinitions: CharacterDefinitions
    public let unknownDictionary: UnknownDictionary
    public let insertedDictionary: InsertedDictionary

    public init(
        fst: FST,
        connectionCosts: ConnectionCosts,
        tokenInfoDictionary: TokenInfoDictionary,
        characterDefinitions: CharacterDefinitions,
        unknownDictionary: UnknownDictionary,
        insertedDictionary: InsertedDictionary
    ) {
        self.fst = fst
        self.connectionCosts = connectionCosts
        self.tokenInfoDictionary = tokenInfoDictionary
        self.characterDefinitions = characterDefinitions
        self.unknownDictionary = unknownDictionary
        self.insertedDictionary = insertedDictionary
    }

    /// Loads every dictionary file through `resolver`.
    ///
    /// - Parameters:
    ///   - totalFeatures: number of features the dictionary's `Token` exposes.
    ///   - nakaguroSplit: treat U+30FB KATAKANA MIDDLE DOT as a symbol, which
    ///     splits unknown words on it.
    public static func load(
        resolver: ResourceResolver,
        totalFeatures: Int,
        nakaguroSplit: Bool = false
    ) throws -> DictionarySet {
        let fst = try FST.newInstance(resolver: resolver)
        let connectionCosts = try ConnectionCosts.newInstance(resolver: resolver)
        let tokenInfoDictionary = try TokenInfoDictionary.newInstance(resolver: resolver)
        let characterDefinitions = try CharacterDefinitions.newInstance(resolver: resolver)

        if nakaguroSplit {
            try characterDefinitions.setCategories(0x30FB, ["SYMBOL"]) // ・
        }

        let unknownDictionary = try UnknownDictionary.newInstance(
            resolver: resolver,
            characterDefinitions: characterDefinitions,
            totalFeatures: totalFeatures
        )

        return DictionarySet(
            fst: fst,
            connectionCosts: connectionCosts,
            tokenInfoDictionary: tokenInfoDictionary,
            characterDefinitions: characterDefinitions,
            unknownDictionary: unknownDictionary,
            insertedDictionary: InsertedDictionary(features: totalFeatures)
        )
    }
}

/// Base class for the per-dictionary tokenizers.
///
/// Instances are immutable once constructed, so a single tokenizer can be
/// shared across threads.
open class TokenizerBase<Token: TokenBase>: @unchecked Sendable {

    /// Builds the dictionary-specific token type.
    public typealias TokenFactory = (
        _ wordId: Int,
        _ surface: JString,
        _ type: ViterbiNode.NodeType,
        _ position: Int,
        _ dictionary: MorphologicalDictionary
    ) -> Token

    private static var maxInt: Int { Int(Int32.max) }

    private let viterbiBuilder: ViterbiBuilder
    private let viterbiSearcher: ViterbiSearcher
    private let connectionCosts: ConnectionCosts
    private let split: Bool
    private let tokenFactory: TokenFactory
    private let dictionaryMap: [ViterbiNode.NodeType: MorphologicalDictionary]

    public init(
        dictionaries: DictionarySet,
        userDictionary: UserDictionary? = nil,
        mode: TokenizerMode = .normal,
        split: Bool = true,
        penalties: [Int] = [],
        tokenFactory: @escaping TokenFactory
    ) {
        self.viterbiBuilder = ViterbiBuilder(
            fst: dictionaries.fst,
            dictionary: dictionaries.tokenInfoDictionary,
            unknownDictionary: dictionaries.unknownDictionary,
            userDictionary: userDictionary,
            mode: mode
        )
        self.viterbiSearcher = ViterbiSearcher(
            mode: mode,
            costs: dictionaries.connectionCosts,
            unknownDictionary: dictionaries.unknownDictionary,
            penalties: penalties
        )
        self.connectionCosts = dictionaries.connectionCosts
        self.split = split
        self.tokenFactory = tokenFactory

        var dictionaryMap: [ViterbiNode.NodeType: MorphologicalDictionary] = [
            .known: dictionaries.tokenInfoDictionary,
            .unknown: dictionaries.unknownDictionary,
            .inserted: dictionaries.insertedDictionary
        ]
        if let userDictionary {
            dictionaryMap[.user] = userDictionary
        }
        self.dictionaryMap = dictionaryMap
    }

    /// Tokenizes `text` and returns its tokens with their features.
    open func tokenize(_ text: String) -> [Token] {
        createTokenList(JString(text))
    }

    /// Returns up to `maxCount` alternative tokenizations, each with a cost of
    /// at most `OPT + costSlack` where `OPT` is the optimal cost.
    open func multiTokenize(_ text: String, maxCount: Int, costSlack: Int) -> [[Token]] {
        createMultiTokenList(JString(text), maxCount: maxCount, costSlack: costSlack)
    }

    /// The `n` cheapest tokenizations.
    open func multiTokenizeNBest(_ text: String, n: Int) -> [[Token]] {
        multiTokenize(text, maxCount: n, costSlack: Self.maxInt)
    }

    /// Every tokenization within `costSlack` of the optimum.
    open func multiTokenizeBySlack(_ text: String, costSlack: Int) -> [[Token]] {
        multiTokenize(text, maxCount: Self.maxInt, costSlack: costSlack)
    }

    // MARK: - Debugging

    /// The lattice for `text` together with the best path, in Graphviz DOT
    /// format. Render it with `dot -Tpng`.
    public func debugTokenize(_ text: String) -> String {
        let lattice = viterbiBuilder.build(JString(text))
        let bestPath = viterbiSearcher.search(lattice)
        return ViterbiFormatter(costs: connectionCosts).format(lattice, bestPath: bestPath)
    }

    /// The lattice for `text` in Graphviz DOT format, without a highlighted path.
    public func debugLattice(_ text: String) -> String {
        let lattice = viterbiBuilder.build(JString(text))
        return ViterbiFormatter(costs: connectionCosts).format(lattice)
    }

    // MARK: - Internals

    private func createTokenList(_ text: JString) -> [Token] {
        if !split {
            return createTokenList(offset: 0, text: text)
        }

        let splitPositions = getSplitPositions(text)

        if splitPositions.isEmpty {
            return createTokenList(offset: 0, text: text)
        }

        var result: [Token] = []
        var offset = 0

        for position in splitPositions {
            result.append(
                contentsOf: createTokenList(
                    offset: offset,
                    text: text.substring(offset, position + 1)
                )
            )
            offset = position + 1
        }

        if offset < text.length {
            result.append(contentsOf: createTokenList(offset: offset, text: text.substring(offset)))
        }

        return result
    }

    private func createMultiTokenList(
        _ text: JString,
        maxCount: Int,
        costSlack: Int
    ) -> [[Token]] {
        if !split {
            return convert(createMultiSearchResult(text, maxCount: maxCount, costSlack: costSlack))
        }

        let splitPositions = getSplitPositions(text)

        if splitPositions.isEmpty {
            return convert(createMultiSearchResult(text, maxCount: maxCount, costSlack: costSlack))
        }

        var results: [MultiSearchResult] = []
        var offset = 0

        for position in splitPositions {
            results.append(
                createMultiSearchResult(
                    text.substring(offset, position + 1),
                    maxCount: maxCount,
                    costSlack: costSlack
                )
            )
            offset = position + 1
        }

        if offset < text.length {
            results.append(
                createMultiSearchResult(
                    text.substring(offset),
                    maxCount: maxCount,
                    costSlack: costSlack
                )
            )
        }

        var merger = MultiSearchMerger(maxCount: maxCount, costSlack: costSlack)
        return convert(merger.merge(results))
    }

    private func convert(_ multiSearchResult: MultiSearchResult) -> [[Token]] {
        multiSearchResult.tokenizedResults.map { path in
            path.compactMap { node in
                // Do not include BOS/EOS
                if node.type == .known && node.wordId == -1 { return nil }
                return makeToken(node, offset: 0)
            }
        }
    }

    /// Splits input text at 句読点, which is 。 and 、
    private func getSplitPositions(_ text: JString) -> [Int] {
        var splitPositions: [Int] = []
        var currentPosition = 0

        let maru = JString("。")
        let ten = JString("、")

        while true {
            let indexOfMaru = text.indexOf(maru, from: currentPosition)
            let indexOfTen = text.indexOf(ten, from: currentPosition)

            let position: Int
            if indexOfMaru < 0 || indexOfTen < 0 {
                position = max(indexOfMaru, indexOfTen)
            } else {
                position = min(indexOfMaru, indexOfTen)
            }

            if position >= 0 {
                splitPositions.append(position)
                currentPosition = position + 1
            } else {
                break
            }
        }

        return splitPositions
    }

    private func createTokenList(offset: Int, text: JString) -> [Token] {
        let lattice = viterbiBuilder.build(text)
        let bestPath = viterbiSearcher.search(lattice)

        return bestPath.compactMap { node in
            // Do not include BOS/EOS
            if node.type == .known && node.wordId == -1 { return nil }
            return makeToken(node, offset: offset)
        }
    }

    private func createMultiSearchResult(
        _ text: JString,
        maxCount: Int,
        costSlack: Int
    ) -> MultiSearchResult {
        let lattice = viterbiBuilder.build(text)
        return viterbiSearcher.searchMultiple(lattice, maxCount: maxCount, costSlack: costSlack)
    }

    private func makeToken(_ node: ViterbiNode, offset: Int) -> Token? {
        guard let dictionary = dictionaryMap[node.type] else { return nil }
        return tokenFactory(
            node.wordId,
            node.surface,
            node.type,
            offset + node.startIndex,
            dictionary
        )
    }
}
