//
//  Swift port of Kuromoji (Java), Copyright © 2010-2018 Atilika Inc. and contributors.
//  Modified from the original -- see NOTICE.md for the statement of changes.
//  Licensed under the Apache License, Version 2.0. See LICENSE.md.
//

import Foundation
import Kuromoji

final class FSTArc {
    var label: UInt16
    var output: Int
    let destination: FSTState?

    init(output: Int, destination: FSTState?, label: UInt16) {
        self.output = output
        self.destination = destination
        self.label = label
    }

    init(destination: FSTState?) {
        self.output = 0
        self.destination = destination
        self.label = 0
    }
}

final class FSTState {

    var arcs: [FSTArc] = []
    private(set) var isFinal = false
    var targetJumpAddress = -1

    /// Structural hash, cached once the state is frozen.
    ///
    /// The Java version recomputes it from scratch on every call, descending
    /// the whole sub-DAG each time. Caching on frozen states -- which are
    /// immutable by construction -- makes it O(arcs) without changing which
    /// states compare equal.
    private var cachedHash: Int?

    init() {}

    /// Deep-copies a temporary state into a frozen one.
    init(copying source: FSTState) {
        self.arcs = source.arcs
        self.isFinal = source.isFinal
        self.cachedHash = source.structuralHash()
    }

    @discardableResult
    func setArc(_ transition: UInt16, _ output: Int, _ toState: FSTState?) -> FSTArc {
        // Assuming no duplicate transition character
        let arc = FSTArc(output: output, destination: toState, label: transition)
        arcs.append(arc)
        return arc
    }

    func setArc(_ transition: UInt16, _ toState: FSTState?) {
        let arc = FSTArc(destination: toState)
        arc.label = transition
        arcs.append(arc)
    }

    func setFinal() {
        isFinal = true
    }

    /// Binary search over the arcs, which are kept in ascending label order.
    func findArc(_ transition: UInt16) -> FSTArc? {
        var low = 0
        var high = arcs.count

        while low < high {
            let index = low + (high - low) / 2
            let label = arcs[index].label

            if label == transition {
                return arcs[index]
            } else if label > transition {
                high = index
            } else {
                low = index + 1
            }
        }
        return nil
    }

    func removeArc(_ arc: FSTArc) {
        if let index = arcs.firstIndex(where: { $0 === arc }) {
            arcs.remove(at: index)
        }
    }

    func structuralHash() -> Int {
        if let cachedHash { return cachedHash }

        var arcsHash = 1
        for arc in arcs {
            var hash = Int(arc.label)
            hash = 31 &* hash &+ arc.output
            hash = 31 &* hash &+ (arc.destination?.structuralHash() ?? 0)
            arcsHash = 31 &* arcsHash &+ hash
        }
        return 31 &* arcsHash &+ (isFinal ? 1 : 0)
    }

    func isEquivalent(to other: FSTState) -> Bool {
        if self === other { return true }
        if isFinal != other.isFinal { return false }
        if arcs.count != other.arcs.count { return false }

        for (a, b) in zip(arcs, other.arcs) {
            if a.label != b.label || a.output != b.output { return false }
            switch (a.destination, b.destination) {
            case (nil, nil):
                continue
            case let (lhs?, rhs?):
                // Frozen states are unique, so identity settles it in one step
                if !lhs.isEquivalent(to: rhs) { return false }
            default:
                return false
            }
        }
        return true
    }
}

/// Builds a minimal acyclic FST incrementally from presorted input words.
final class FSTBuilder {

    private var statesDictionary: [Int: [FSTState]] = [:]
    private(set) var compiler = FSTCompiler()
    private var tempStates: [FSTState] = []

    init() {
        let startState = FSTState()
        statesDictionary[0] = [startState] // temporarily holds the start state
        tempStates = [startState]
    }

    var startState: FSTState {
        statesDictionary[0]![0]
    }

    /// Builds the transducer. `inputWords` must be sorted ascending by UTF-16
    /// code unit; when `outputValues` is nil the word's 1-based index is used.
    func build(_ inputWords: [JString], _ outputValues: [Int]?) {
        var previousWord = JString.empty

        for (index, inputWord) in inputWords.enumerated() {
            createDictionaryCommon(
                inputWord,
                previousWord,
                outputValues == nil ? index + 1 : outputValues![index]
            )
            previousWord = inputWord
        }

        handleLastWord(previousWord)
    }

    /// Applies the transducer, for validation. Returns -1 when there is no match.
    func transduce(_ input: JString) -> Int {
        var currentState = startState
        var output = 0

        for i in 0..<input.length {
            guard let nextArc = currentState.findArc(input.charAt(i)),
                  let destination = nextArc.destination
            else { return -1 }
            currentState = destination
            output += nextArc.output
        }
        return output
    }

    private func createDictionaryCommon(
        _ inputWord: JString,
        _ previousWord: JString,
        _ currentOutput: Int
    ) {
        let commonPrefixLengthPlusOne = commonPrefixIndex(previousWord, inputWord) + 1

        // Only reachable for an empty or repeated surface form; the caller
        // sorts and de-duplicates, so this is a guard rather than a case.
        guard commonPrefixLengthPlusOne - 1 < inputWord.length else { return }

        // Grow the temporary state stack if the new word is longer
        if inputWord.length >= tempStates.count {
            for _ in tempStates.count...inputWord.length {
                tempStates.append(FSTState())
            }
        }

        // Minimize the states covering the suffix of the previous word
        var i = previousWord.length
        while i >= commonPrefixLengthPlusOne {
            freezeAndPointToNewState(previousWord, i)
            i -= 1
        }

        if commonPrefixLengthPlusOne <= inputWord.length {
            for i in commonPrefixLengthPlusOne...inputWord.length {
                tempStates[i] = FSTState() // clear and assign a new state
                tempStates[i - 1].setArc(inputWord.charAt(i - 1), tempStates[i])
            }
        }
        tempStates[inputWord.length].setFinal()

        // The common prefix with the previous word must share its output too,
        // so subtract what the prefix already emits
        var remainingOutput = currentOutput
        var currentState = tempStates[0]

        for i in 0..<(commonPrefixLengthPlusOne - 1) {
            guard let nextArc = currentState.findArc(inputWord.charAt(i)),
                  let destination = nextArc.destination
            else { break }
            remainingOutput -= nextArc.output
            currentState = destination
        }

        let suffixHeadState = tempStates[commonPrefixLengthPlusOne - 1]
        suffixHeadState.findArc(inputWord.charAt(commonPrefixLengthPlusOne - 1))?
            .output = remainingOutput
    }

    /// Freezes a state, reusing an equivalent one when it already exists.
    private func freezeAndPointToNewState(_ previousWord: JString, _ i: Int) {
        let state = tempStates[i - 1]
        let previousWordChar = previousWord.charAt(i - 1)

        guard let existingArc = state.findArc(previousWordChar) else { return }
        let output = existingArc.output
        state.removeArc(existingArc)

        let arcToFrozenState = state.setArc(
            previousWordChar,
            output,
            findEquivalentState(tempStates[i])
        )

        compiler.compileState(arcToFrozenState.destination!)
    }

    /// Freezes the states of the final input word and the start state.
    private func handleLastWord(_ previousWord: JString) {
        var i = previousWord.length
        while i > 0 {
            freezeAndPointToNewState(previousWord, i)
            i -= 1
        }
        compiler.compileState(tempStates[0])
        _ = findEquivalentState(tempStates[0])
    }

    /// Length of the common prefix of the two words.
    private func commonPrefixIndex(_ previousWord: JString, _ currentWord: JString) -> Int {
        var i = 0
        while i < previousWord.length && i < currentWord.length {
            if previousWord.charAt(i) != currentWord.charAt(i) { break }
            i += 1
        }
        return i
    }

    /// Returns the frozen state equivalent to `state`, registering a copy when
    /// none exists yet.
    private func findEquivalentState(_ state: FSTState) -> FSTState {
        let key = state.structuralHash()

        if let collided = statesDictionary[key] {
            // Unlike the Java version, the dead-end state is looked up by
            // equality rather than by taking the first entry in the bucket.
            // Same answer, but it stays correct if an unrelated state ever
            // hashes into the same bucket.
            for collidedState in collided where state.isEquivalent(to: collidedState) {
                return collidedState
            }
        }

        let newState = FSTState(copying: state)
        statesDictionary[key, default: []].append(newState)
        return newState
    }
}
