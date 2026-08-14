//
//  Swift port of Kuromoji (Java), Copyright © 2010-2018 Atilika Inc. and contributors.
//  Modified from the original -- see NOTICE.md for the statement of changes.
//  Licensed under the Apache License, Version 2.0. See LICENSE.md.
//

import Foundation

/// CSV parsing for MeCab-style dictionary entries.
///
/// Works over UTF-16 code units so that field boundaries land in exactly the
/// same places as the Java implementation.
public enum DictionaryEntryLineParser {

    private static let quote: UInt16 = 0x22 // "
    private static let comma: UInt16 = 0x2C // ,
    private static let quoteEscaped = "\"\""

    /// Parses a CSV line into its fields.
    public static func parseLine(_ line: String) throws -> [String] {
        var insideQuote = false
        var result: [String] = []
        var builder: [UInt16] = []
        var quoteCount = 0

        for character in line.utf16 {
            if character == quote {
                insideQuote.toggle()
                quoteCount += 1
            }

            if character == comma && !insideQuote {
                result.append(unescape(String(decoding: builder, as: UTF16.self)))
                builder = []
                continue
            }

            builder.append(character)
        }

        result.append(String(decoding: builder, as: UTF16.self))

        if quoteCount % 2 != 0 {
            throw KuromojiError.unmatchedQuote(line)
        }

        return result
    }

    /// Removes the CSV quoting applied by ``escape(_:)``.
    public static func unescape(_ text: String) -> String {
        let units = Array(text.utf16)
        var builder: [UInt16] = []
        var foundQuote = false

        for (index, character) in units.enumerated() {
            if index == 0 && character == quote || index == units.count - 1 && character == quote {
                continue
            }

            if character == quote {
                if foundQuote {
                    builder.append(quote)
                    foundQuote = false
                } else {
                    foundQuote = true
                }
            } else {
                foundQuote = false
                builder.append(character)
            }
        }

        return String(decoding: builder, as: UTF16.self)
    }

    /// Quotes a value for inclusion in a comma-separated feature string.
    public static func escape(_ text: String) -> String {
        let units = Array(text.utf16)
        let hasQuote = units.contains(quote)
        let hasComma = units.contains(comma)

        if !(hasQuote || hasComma) {
            return text
        }

        var builder: [UInt16] = []

        if hasQuote {
            for character in units {
                if character == quote {
                    builder.append(contentsOf: quoteEscaped.utf16)
                } else {
                    builder.append(character)
                }
            }
        } else {
            builder = units
        }

        if hasComma {
            builder.insert(quote, at: 0)
            builder.append(quote)
        }
        return String(decoding: builder, as: UTF16.self)
    }
}
