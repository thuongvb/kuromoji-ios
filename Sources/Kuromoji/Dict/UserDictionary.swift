//
//  Swift port of Kuromoji (Java), Copyright © 2010-2018 Atilika Inc. and contributors.
//  Modified from the original -- see NOTICE.md for the statement of changes.
//  Licensed under the Apache License, Version 2.0. See LICENSE.md.
//

import Foundation

/// An application-supplied dictionary read from CSV.
///
/// Two line formats are accepted:
/// - simple: `surface,segmentation,readings,part-of-speech`
/// - full: `surface,leftId,rightId,wordCost` followed by `totalFeatures` features
public final class UserDictionary: MorphologicalDictionary, @unchecked Sendable {

    private static let simpleUserdictFields = 4
    private static let wordCostBase = -100_000
    public static let minimumWordCost = Int(Int32.min) / 2
    private static let leftId = 5
    private static let rightId = 5
    private static let defaultFeature = "*"
    private static let featureSeparator = ","

    public struct Match {
        public let wordId: Int
        public let matchStartIndex: Int
        public let matchLength: Int

        public init(wordId: Int, matchStartIndex: Int, matchLength: Int) {
            self.wordId = wordId
            self.matchStartIndex = matchStartIndex
            self.matchLength = matchLength
        }
    }

    private struct Entry {
        let surface: String
        let costs: [Int]
        let features: [String]
    }

    private var entries: [Entry] = []

    /// surface form -> [word id, 1st token length, 2nd token length, ...]
    private var surfaces = PatriciaTrie<[Int]>()

    private let totalFeatures: Int
    private let readingFeature: Int
    private let partOfSpeechFeature: Int

    public init(
        text: String,
        totalFeatures: Int,
        readingFeature: Int,
        partOfSpeechFeature: Int
    ) throws {
        self.totalFeatures = totalFeatures
        self.readingFeature = readingFeature
        self.partOfSpeechFeature = partOfSpeechFeature
        try read(text)
    }

    public convenience init(
        data: Data,
        totalFeatures: Int,
        readingFeature: Int,
        partOfSpeechFeature: Int
    ) throws {
        guard let text = String(data: data, encoding: .utf8) else {
            throw KuromojiError.malformedUTF
        }
        try self.init(
            text: text,
            totalFeatures: totalFeatures,
            readingFeature: readingFeature,
            partOfSpeechFeature: partOfSpeechFeature
        )
    }

    public convenience init(
        contentsOf url: URL,
        totalFeatures: Int,
        readingFeature: Int,
        partOfSpeechFeature: Int
    ) throws {
        try self.init(
            data: try Data(contentsOf: url),
            totalFeatures: totalFeatures,
            readingFeature: readingFeature,
            partOfSpeechFeature: partOfSpeechFeature
        )
    }

    // MARK: - Matching

    /// Finds every user dictionary match in `text`, longest match wins at each
    /// start position.
    public func findMatches(in text: JString) -> [Match] {
        var matchInfos: [Match] = []
        var startIndex = 0

        while startIndex < text.length {
            var matchLength = 0
            var endIndex = 0

            while currentInputContainsPotentialMatch(text, startIndex, endIndex) {
                let matchCandidate = text.substring(startIndex, startIndex + endIndex)

                if surfaces.containsKey(matchCandidate) {
                    matchLength = endIndex
                }

                endIndex += 1
            }

            if matchLength > 0 {
                let match = text.substring(startIndex, startIndex + matchLength)
                if let details = surfaces.get(match) {
                    matchInfos.append(contentsOf: makeMatchDetails(startIndex, details))
                }
            }

            startIndex += 1
        }

        return matchInfos
    }

    private func currentInputContainsPotentialMatch(
        _ text: JString,
        _ startIndex: Int,
        _ endIndex: Int
    ) -> Bool {
        startIndex + endIndex <= text.length
            && surfaces.containsKeyPrefix(text.substring(startIndex, startIndex + endIndex))
    }

    private func makeMatchDetails(_ matchStartIndex: Int, _ details: [Int]) -> [Match] {
        var matchDetails: [Match] = []
        matchDetails.reserveCapacity(details.count - 1)

        var wordId = details[0]
        var startIndex = 0

        for i in 1..<details.count {
            let matchLength = details[i]

            matchDetails.append(
                Match(
                    wordId: wordId,
                    matchStartIndex: matchStartIndex + startIndex,
                    matchLength: matchLength
                )
            )

            startIndex += matchLength
            wordId += 1
        }
        return matchDetails
    }

    // MARK: - MorphologicalDictionary

    public func leftId(_ wordId: Int) -> Int { entries[wordId].costs[0] }

    public func rightId(_ wordId: Int) -> Int { entries[wordId].costs[1] }

    public func wordCost(_ wordId: Int) -> Int { entries[wordId].costs[2] }

    public func allFeatures(_ wordId: Int) -> String {
        StringUtils.join(entries[wordId].features, Self.featureSeparator)
    }

    public func allFeaturesArray(_ wordId: Int) -> [String] {
        entries[wordId].features
    }

    public func feature(_ wordId: Int, _ fields: [Int]) -> String {
        let features = entries[wordId].features
        return StringUtils.join(fields.map { features[$0] }, Self.featureSeparator)
    }

    // MARK: - Reading

    private func read(_ text: String) throws {
        for rawLine in JavaText.lines(of: text) {
            // Remove comments and trim leading and trailing whitespace
            let line = JavaText.trim(JavaText.stripComment(rawLine))

            // Skip empty lines or comment lines
            if line.isEmpty { continue }

            try addEntry(line)
        }
    }

    public func addEntry(_ entry: String) throws {
        let values = try DictionaryEntryLineParser.parseLine(entry)

        if values.count == Self.simpleUserdictFields {
            try addSimpleEntry(values, entry)
        } else if values.count == totalFeatures + 4 { // 4 = surface, left id, right id, word cost
            try addFullEntry(values, entry)
        } else {
            throw KuromojiError.illegalUserDictionaryEntry(entry)
        }
    }

    private func addFullEntry(_ values: [String], _ line: String) throws {
        guard let left = Int(values[1]),
              let right = Int(values[2]),
              let cost = Int(values[3])
        else {
            throw KuromojiError.illegalUserDictionaryEntry(line)
        }

        let surface = values[0]
        let features = Array(values[4...])

        // Surface and a single length -- the length of the surface
        let wordIdAndLengths = [entries.count, JString(surface).length]

        entries.append(Entry(surface: surface, costs: [left, right, cost], features: features))
        surfaces.put(JString(surface), wordIdAndLengths)
    }

    private func addSimpleEntry(_ values: [String], _ line: String) throws {
        let surface = values[0]
        let segmentationValue = values[1]
        let readingsValue = values[2]
        let partOfSpeech = values[3]

        let segmentation: [String]
        let readings: [String]

        if surface != segmentationValue {
            segmentation = JavaText.splitWhitespace(segmentationValue)
            readings = JavaText.splitWhitespace(readingsValue)
        } else {
            segmentation = [segmentationValue]
            readings = [readingsValue]
        }

        guard segmentation.count == readings.count else {
            throw KuromojiError.malformedUserDictionaryEntry(line)
        }

        // [word id, 1st token length, 2nd token length, ... , nth token length]
        var wordIdAndLengths = [Int](repeating: 0, count: segmentation.count + 1)
        wordIdAndLengths[0] = entries.count

        for i in 0..<segmentation.count {
            wordIdAndLengths[i + 1] = JString(segmentation[i]).length

            entries.append(
                Entry(
                    surface: segmentation[i],
                    costs: makeCosts(JString(surface).length),
                    features: makeSimpleFeatures(partOfSpeech, readings[i])
                )
            )
        }

        surfaces.put(JString(surface), wordIdAndLengths)
    }

    private func makeCosts(_ length: Int) -> [Int] {
        var cost = Self.wordCostBase * length
        if cost < Self.minimumWordCost {
            cost = Self.minimumWordCost
        }
        return [Self.leftId, Self.rightId, cost]
    }

    private func makeSimpleFeatures(_ partOfSpeech: String, _ reading: String) -> [String] {
        var features = [String](repeating: Self.defaultFeature, count: totalFeatures)
        features[partOfSpeechFeature] = partOfSpeech
        features[readingFeature] = reading
        return features
    }
}
