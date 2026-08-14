//
//  Swift port of Kuromoji (Java), Copyright © 2010-2018 Atilika Inc. and contributors.
//  Modified from the original -- see NOTICE.md for the statement of changes.
//  Licensed under the Apache License, Version 2.0. See LICENSE.md.
//

import Foundation

public enum KuromojiError: Error, CustomStringConvertible {

    /// A dictionary resource could not be located.
    case resourceNotFound(name: String, searched: String)

    /// A dictionary file ended before the expected number of bytes was read.
    case unexpectedEndOfData

    /// A modified-UTF-8 sequence in a dictionary file is not well formed.
    case malformedUTF

    /// `writeUTF` was given a string longer than 65535 encoded bytes.
    case stringTooLongForUTF(Int)

    /// A user dictionary line has neither 4 fields nor `totalFeatures + 4`.
    case illegalUserDictionaryEntry(String)

    /// A CSV line has an odd number of quote characters.
    case unmatchedQuote(String)

    /// A user dictionary entry's segmentation and readings do not line up.
    case malformedUserDictionaryEntry(String)

    /// A character category referenced in `char.def` was never declared.
    case unknownCharacterCategory(String)

    /// A source dictionary file was malformed during compilation.
    case malformedSourceDictionary(String)

    public var description: String {
        switch self {
        case let .resourceNotFound(name, searched):
            return """
                Dictionary resource '\(name)' not found in \(searched).
                Compile the dictionary first: swift run kuromoji-build <source-dir> <output-dir>
                """
        case .unexpectedEndOfData:
            return "Dictionary file ended unexpectedly -- the file is truncated or corrupt."
        case .malformedUTF:
            return "Malformed modified-UTF-8 sequence in a dictionary file."
        case let .stringTooLongForUTF(count):
            return "String is \(count) bytes when encoded; the limit is 65535."
        case let .illegalUserDictionaryEntry(line):
            return "Illegal user dictionary entry: \(line)"
        case let .unmatchedQuote(line):
            return "Unmatched quote in entry: \(line)"
        case let .malformedUserDictionaryEntry(line):
            return "User dictionary entry not properly formatted: \(line)"
        case let .unknownCharacterCategory(category):
            return "No character category '\(category)' found."
        case let .malformedSourceDictionary(detail):
            return "Malformed source dictionary: \(detail)"
        }
    }
}
