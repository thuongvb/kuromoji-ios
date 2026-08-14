//
//  Swift port of Kuromoji (Java), Copyright © 2010-2018 Atilika Inc. and contributors.
//  Modified from the original -- see NOTICE.md for the statement of changes.
//  Licensed under the Apache License, Version 2.0. See LICENSE.md.
//

import Foundation

/// Builds the candidate lattice for a piece of text.
public final class ViterbiBuilder: @unchecked Sendable {

    private let fst: FST
    private let dictionary: TokenInfoDictionary
    private let unknownDictionary: UnknownDictionary
    private let userDictionary: UserDictionary?
    private let characterDefinitions: CharacterDefinitions
    private let searchMode: Bool

    public init(
        fst: FST,
        dictionary: TokenInfoDictionary,
        unknownDictionary: UnknownDictionary,
        userDictionary: UserDictionary?,
        mode: TokenizerMode
    ) {
        self.fst = fst
        self.dictionary = dictionary
        self.unknownDictionary = unknownDictionary
        self.userDictionary = userDictionary
        self.searchMode = (mode == .search || mode == .extended)
        self.characterDefinitions = unknownDictionary.characterDefinition
    }

    /// Builds the lattice for `text`.
    public func build(_ text: JString) -> ViterbiLattice {
        let textLength = text.length
        let lattice = ViterbiLattice(dimension: textLength + 2)
        let units = text.units

        lattice.addBos()

        var unknownWordEndIndex = -1 // index of the last character of an unknown word

        for startIndex in 0..<textLength {
            // If no token ends where the current token starts, skip this index
            guard lattice.tokenEndsWhereCurrentTokenStarts(startIndex) else { continue }

            let suffixLength = textLength - startIndex
            let found = processIndex(lattice, startIndex, units, suffixLength)

            // In normal mode, unknown words are not processed greedily
            if searchMode || unknownWordEndIndex <= startIndex {
                let categories = characterDefinitions.lookupCategories(units[startIndex])

                for i in 0..<categories.count {
                    unknownWordEndIndex = processUnknownWord(
                        Int(categories[i]),
                        i,
                        lattice,
                        unknownWordEndIndex,
                        startIndex,
                        units,
                        suffixLength,
                        found
                    )
                }
            }
        }

        if let userDictionary {
            processUserDictionary(text, lattice, userDictionary)
        }

        lattice.addEos()

        return lattice
    }

    private func processIndex(
        _ lattice: ViterbiLattice,
        _ startIndex: Int,
        _ units: [UInt16],
        _ suffixLength: Int
    ) -> Bool {
        var found = false

        for endIndex in 1...suffixLength {
            let result = fst.lookup(units: units, from: startIndex, count: endIndex)

            if result > 0 {
                found = true // Don't produce an unknown word starting from this index
                let prefix = JString(units: Array(units[startIndex..<(startIndex + endIndex)]))

                for wordId in dictionary.lookupWordIds(result) {
                    let node = ViterbiNode(
                        wordId: Int(wordId),
                        surface: prefix,
                        dictionary: dictionary,
                        startIndex: startIndex,
                        type: .known
                    )
                    lattice.addNode(node, startIndex + 1, startIndex + 1 + endIndex)
                }
            } else if result < 0 {
                // No entry starts with this prefix, so no longer one can either
                break
            }
        }
        return found
    }

    private func processUnknownWord(
        _ category: Int,
        _ i: Int,
        _ lattice: ViterbiLattice,
        _ unknownWordEndIndex: Int,
        _ startIndex: Int,
        _ units: [UInt16],
        _ suffixLength: Int,
        _ found: Bool
    ) -> Int {
        var unknownWordLength = 0
        let definition = characterDefinitions.lookupDefinition(category)

        if definition[CharacterDefinitions.invoke] == 1 || !found {
            if definition[CharacterDefinitions.group] == 0 {
                unknownWordLength = 1
            } else {
                unknownWordLength = 1
                for j in 1..<max(suffixLength, 1) {
                    let categories = characterDefinitions.lookupCategories(units[startIndex + j])

                    if i < categories.count && category == Int(categories[i]) {
                        unknownWordLength += 1
                    } else {
                        break
                    }
                }
            }
        }

        guard unknownWordLength > 0 else { return unknownWordEndIndex }

        let unknownWord = JString(
            units: Array(units[startIndex..<(startIndex + unknownWordLength)])
        )
        // Characters in the input text are assumed to be of the same category
        let wordIds = unknownDictionary.lookupWordIds(category)

        for wordId in wordIds {
            let node = ViterbiNode(
                wordId: Int(wordId),
                surface: unknownWord,
                dictionary: unknownDictionary,
                startIndex: startIndex,
                type: .unknown
            )
            lattice.addNode(node, startIndex + 1, startIndex + 1 + unknownWordLength)
        }

        return startIndex + unknownWordLength
    }

    /// Adds user dictionary matches to the lattice, repairing any gaps they
    /// create on either side.
    private func processUserDictionary(
        _ text: JString,
        _ lattice: ViterbiLattice,
        _ userDictionary: UserDictionary
    ) {
        let matches = userDictionary.findMatches(in: text)

        for match in matches {
            let index = match.matchStartIndex
            let length = match.matchLength
            let word = text.substring(index, index + length)

            let node = ViterbiNode(
                wordId: match.wordId,
                surface: word,
                dictionary: userDictionary,
                startIndex: index,
                type: .user
            )
            let nodeStartIndex = index + 1
            let nodeEndIndex = nodeStartIndex + length

            lattice.addNode(node, nodeStartIndex, nodeEndIndex)

            if lattice.endIndexArr[nodeStartIndex] == nil {
                repairBrokenLatticeBefore(lattice, index)
            }

            if nodeStartIndex + length < lattice.startIndexArr.count,
               lattice.startIndexArr[nodeStartIndex + length] == nil {
                repairBrokenLatticeAfter(lattice, nodeEndIndex)
            }
        }
    }

    /// Adds a node to the LEFT of a newly inserted user entry, built from the
    /// least-overlapping node already in the lattice.
    private func repairBrokenLatticeBefore(_ lattice: ViterbiLattice, _ index: Int) {
        var startIndex = index
        while startIndex > 0 {
            if let candidates = lattice.startIndexArr[startIndex],
               let glueBase = findGlueNodeCandidate(index, candidates, startIndex) {
                let length = index + 1 - startIndex
                let surface = glueBase.surface.substring(0, length)
                let glueNode = makeGlueNode(startIndex, glueBase, surface)
                lattice.addNode(glueNode, startIndex, startIndex + glueNode.surface.length)
                return
            }
            startIndex -= 1
        }
    }

    /// Adds a node to the RIGHT of a newly inserted user entry.
    private func repairBrokenLatticeAfter(_ lattice: ViterbiLattice, _ nodeEndIndex: Int) {
        var endIndex = nodeEndIndex + 1
        while endIndex < lattice.endIndexArr.count {
            if let candidates = lattice.endIndexArr[endIndex],
               let glueBase = findGlueNodeCandidate(nodeEndIndex, candidates, endIndex) {
                let delta = endIndex - nodeEndIndex
                let glueBaseSurface = glueBase.surface
                let surface = glueBaseSurface.substring(glueBaseSurface.length - delta)
                let glueNode = makeGlueNode(nodeEndIndex, glueBase, surface)
                lattice.addNode(glueNode, nodeEndIndex, nodeEndIndex + glueNode.surface.length)
                return
            }
            endIndex += 1
        }
    }

    /// The shortest node at this index that still covers the inserted entry.
    private func findGlueNodeCandidate(
        _ index: Int,
        _ latticeNodes: [ViterbiNode],
        _ startIndex: Int
    ) -> ViterbiNode? {
        guard !latticeNodes.isEmpty else { return nil }

        var glueBase: ViterbiNode?
        let length = index + 1 - startIndex

        for candidate in latticeNodes where isAcceptableCandidate(length, glueBase, candidate) {
            glueBase = candidate
        }
        return glueBase
    }

    private func isAcceptableCandidate(
        _ targetLength: Int,
        _ glueBase: ViterbiNode?,
        _ candidate: ViterbiNode
    ) -> Bool {
        (glueBase == nil || candidate.surface.length < glueBase!.surface.length)
            && candidate.surface.length >= targetLength
    }

    /// Copies a lattice node, truncating its surface to fill the hole left by a
    /// user dictionary entry.
    private func makeGlueNode(
        _ startIndex: Int,
        _ glueBase: ViterbiNode,
        _ surface: JString
    ) -> ViterbiNode {
        ViterbiNode(
            wordId: glueBase.wordId,
            surface: surface,
            leftId: glueBase.leftId,
            rightId: glueBase.rightId,
            wordCost: glueBase.wordCost,
            startIndex: startIndex,
            type: .inserted
        )
    }
}
