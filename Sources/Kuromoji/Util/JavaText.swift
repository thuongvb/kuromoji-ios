//
//  Swift port of Kuromoji (Java), Copyright © 2010-2018 Atilika Inc. and contributors.
//  Modified from the original -- see NOTICE.md for the statement of changes.
//  Licensed under the Apache License, Version 2.0. See LICENSE.md.
//

import Foundation

/// Unicode blocks the tokenizer tests for, with the same boundaries
/// `java.lang.Character.UnicodeBlock` uses.
public enum UnicodeBlocks {

    public static let hiragana: ClosedRange<UInt16> = 0x3040...0x309F
    public static let katakana: ClosedRange<UInt16> = 0x30A0...0x30FF
    public static let cjkUnifiedIdeographs: ClosedRange<UInt16> = 0x4E00...0x9FFF

    @inlinable
    public static func isHiragana(_ unit: UInt16) -> Bool { (0x3040...0x309F).contains(unit) }

    @inlinable
    public static func isKatakana(_ unit: UInt16) -> Bool { (0x30A0...0x30FF).contains(unit) }

    @inlinable
    public static func isCJKUnifiedIdeograph(_ unit: UInt16) -> Bool {
        (0x4E00...0x9FFF).contains(unit)
    }
}

public enum JavaText {

    /// Java's `String.split("\\s+")`.
    ///
    /// Note the quirk this deliberately preserves: a leading run of whitespace
    /// produces an empty first field, while trailing empty fields are dropped.
    /// The dictionary compilers depend on the resulting field indices.
    public static func splitWhitespace(_ line: String) -> [String] {
        let units = Array(line.utf16)
        var fields: [String] = []
        var fieldStart = 0
        var index = 0
        var matched = false

        while index < units.count {
            guard units[index].isJavaWhitespace else {
                index += 1
                continue
            }
            matched = true
            fields.append(String(decoding: units[fieldStart..<index], as: UTF16.self))
            while index < units.count, units[index].isJavaWhitespace {
                index += 1
            }
            fieldStart = index
        }

        // Java returns the input unchanged when the pattern never matches
        guard matched else { return [line] }

        fields.append(String(decoding: units[fieldStart...], as: UTF16.self))

        // ...and drops all trailing empty fields when the limit is zero
        while let last = fields.last, last.isEmpty {
            fields.removeLast()
        }
        return fields
    }

    /// Java's `String.trim()` -- strips code units <= U+0020 from both ends.
    public static func trim(_ value: String) -> String {
        let units = Array(value.utf16)
        var start = 0
        var end = units.count
        while start < end, units[start] <= 0x20 { start += 1 }
        while end > start, units[end - 1] <= 0x20 { end -= 1 }
        return String(decoding: units[start..<end], as: UTF16.self)
    }

    /// Removes a trailing comment introduced by `#`, matching the Java
    /// `replaceAll("#.*$", "")` used when reading user and source dictionaries.
    public static func stripComment(_ line: String) -> String {
        guard let hash = line.firstIndex(of: "#") else { return line }
        return String(line[..<hash])
    }

    /// `replaceAll("\\s*#.*", "")` -- as `stripComment`, but also removes the
    /// whitespace immediately preceding the `#`.
    public static func stripCommentAndPrecedingSpace(_ line: String) -> String {
        guard let hash = line.firstIndex(of: "#") else { return line }
        var end = hash
        while end > line.startIndex {
            let previous = line.index(before: end)
            guard line[previous].isJavaWhitespace else { break }
            end = previous
        }
        return String(line[..<end])
    }

    /// Java's `Integer.decode` -- accepts decimal, `0x`/`0X`/`#` hex and
    /// leading-zero octal, with an optional sign.
    public static func decodeInteger(_ value: String) -> Int? {
        var text = Substring(value)
        var negative = false

        if text.hasPrefix("-") {
            negative = true
            text = text.dropFirst()
        } else if text.hasPrefix("+") {
            text = text.dropFirst()
        }

        var radix = 10
        if text.hasPrefix("0x") || text.hasPrefix("0X") {
            radix = 16
            text = text.dropFirst(2)
        } else if text.hasPrefix("#") {
            radix = 16
            text = text.dropFirst()
        } else if text.hasPrefix("0"), text.count > 1 {
            radix = 8
            text = text.dropFirst()
        }

        guard let magnitude = Int(text, radix: radix) else { return nil }
        return negative ? -magnitude : magnitude
    }

    /// Splits text into lines on CR, LF or CRLF, the way `BufferedReader`
    /// does, and without keeping the terminators.
    public static func lines(of text: String) -> [String] {
        let units = Array(text.utf16)
        var result: [String] = []
        var lineStart = 0
        var index = 0

        while index < units.count {
            let unit = units[index]
            if unit == 0x0A || unit == 0x0D {
                result.append(String(decoding: units[lineStart..<index], as: UTF16.self))
                // Treat CRLF as a single terminator
                if unit == 0x0D, index + 1 < units.count, units[index + 1] == 0x0A {
                    index += 1
                }
                index += 1
                lineStart = index
            } else {
                index += 1
            }
        }

        if lineStart < units.count {
            result.append(String(decoding: units[lineStart...], as: UTF16.self))
        }
        return result
    }
}

extension UInt16 {
    /// Whitespace in Java's regex `\s` sense:
    /// space, tab, newline, carriage return, form feed and vertical tab.
    @inlinable
    var isJavaWhitespace: Bool {
        self == 0x20 || (self >= 0x09 && self <= 0x0D)
    }
}

extension Character {
    @inlinable
    var isJavaWhitespace: Bool {
        guard let scalar = unicodeScalars.first, unicodeScalars.count == 1 else { return false }
        return scalar.value == 0x20 || (scalar.value >= 0x09 && scalar.value <= 0x0D)
    }
}
