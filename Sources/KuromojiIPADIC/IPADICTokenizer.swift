//
//  Swift port of Kuromoji (Java), Copyright © 2010-2018 Atilika Inc. and contributors.
//  Modified from the original -- see NOTICE.md for the statement of changes.
//  Licensed under the Apache License, Version 2.0. See LICENSE.md.
//

import Foundation
import Kuromoji

/// A Japanese morphological analyzer using the IPADIC dictionary.
///
/// ```swift
/// let tokenizer = try IPADICTokenizer()
/// for token in tokenizer.tokenize("お寿司が食べたい。") {
///     print(token.surface, token.allFeatures)
/// }
/// ```
///
/// The dictionary is loaded once, at construction, and takes a moment and a
/// few tens of megabytes; build one tokenizer and share it. Instances are
/// immutable afterwards and safe to use from several threads.
public final class IPADICTokenizer: TokenizerBase<IPADICToken>, @unchecked Sendable {

    /// Where the compiled dictionary files live.
    public enum DictionarySource {
        /// The `IPADICDictionary` directory inside this package's own bundle.
        case bundled
        /// A directory on disk.
        case directory(URL)
        /// A bundle, optionally with a subdirectory inside its resources.
        case bundle(Bundle, subdirectory: String?)
        /// A custom resolver -- for dictionaries downloaded at runtime, say.
        case resolver(ResourceResolver)

        func makeResolver() throws -> ResourceResolver {
            switch self {
            case .bundled:
                return try BundleResourceResolver(bundle: .module, subdirectory: "IPADICDictionary")
            case let .directory(url):
                return DirectoryResourceResolver(directory: url)
            case let .bundle(bundle, subdirectory):
                return try BundleResourceResolver(bundle: bundle, subdirectory: subdirectory)
            case let .resolver(resolver):
                return resolver
            }
        }
    }

    /// Configures a tokenizer. Every option has the same default as the Java
    /// `Tokenizer.Builder`.
    public struct Configuration {

        private static let defaultKanjiLengthThreshold = 2
        private static let defaultOtherLengthThreshold = 7
        private static let defaultKanjiPenalty = 3000
        private static let defaultOtherPenalty = 1700

        /// Where to load the dictionary from.
        public var dictionary: DictionarySource = .bundled

        /// Segmentation mode.
        public var mode: TokenizerMode = .normal

        /// Length threshold above which long kanji candidates are penalised in
        /// `search` and `extended` mode. Expert setting.
        public var kanjiPenaltyLengthThreshold = Configuration.defaultKanjiLengthThreshold

        /// Cost added per character beyond ``kanjiPenaltyLengthThreshold``.
        public var kanjiPenalty = Configuration.defaultKanjiPenalty

        /// As ``kanjiPenaltyLengthThreshold``, for non-kanji candidates.
        public var otherPenaltyLengthThreshold = Configuration.defaultOtherLengthThreshold

        /// Cost added per character beyond ``otherPenaltyLengthThreshold``.
        public var otherPenalty = Configuration.defaultOtherPenalty

        /// Split unknown words on U+30FB KATAKANA MIDDLE DOT. Off by default.
        public var isSplitOnNakaguro = false

        /// Split the input at 。 and 、 before analysis. On by default, and
        /// what keeps memory bounded on long texts.
        public var split = true

        /// An optional user dictionary.
        public var userDictionary: UserDictionary?

        public init() {}

        var penalties: [Int] {
            [kanjiPenaltyLengthThreshold, kanjiPenalty, otherPenaltyLengthThreshold, otherPenalty]
        }
    }

    /// Creates a tokenizer with the default configuration.
    public convenience init() throws {
        try self.init(configuration: Configuration())
    }

    /// Creates a tokenizer reading its dictionary from `source`.
    public convenience init(dictionary source: DictionarySource) throws {
        var configuration = Configuration()
        configuration.dictionary = source
        try self.init(configuration: configuration)
    }

    public init(configuration: Configuration) throws {
        let dictionaries = try DictionarySet.load(
            resolver: try configuration.dictionary.makeResolver(),
            totalFeatures: IPADICDictionaryEntry.totalFeatures,
            nakaguroSplit: configuration.isSplitOnNakaguro
        )

        super.init(
            dictionaries: dictionaries,
            userDictionary: configuration.userDictionary,
            mode: configuration.mode,
            split: configuration.split,
            penalties: configuration.penalties,
            tokenFactory: { wordId, surface, type, position, dictionary in
                IPADICToken(
                    wordId: wordId,
                    surface: surface,
                    type: type,
                    position: position,
                    dictionary: dictionary
                )
            }
        )
    }
}

extension UserDictionary {

    /// Reads a user dictionary using IPADIC's feature layout.
    public static func ipadic(contentsOf url: URL) throws -> UserDictionary {
        try UserDictionary(
            contentsOf: url,
            totalFeatures: IPADICDictionaryEntry.totalFeatures,
            readingFeature: IPADICDictionaryEntry.readingFeature,
            partOfSpeechFeature: IPADICDictionaryEntry.partOfSpeechFeature
        )
    }

    /// Reads a user dictionary from CSV text using IPADIC's feature layout.
    public static func ipadic(text: String) throws -> UserDictionary {
        try UserDictionary(
            text: text,
            totalFeatures: IPADICDictionaryEntry.totalFeatures,
            readingFeature: IPADICDictionaryEntry.readingFeature,
            partOfSpeechFeature: IPADICDictionaryEntry.partOfSpeechFeature
        )
    }
}
