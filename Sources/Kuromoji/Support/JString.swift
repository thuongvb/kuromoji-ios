//
//  Swift port of Kuromoji (Java), Copyright © 2010-2018 Atilika Inc. and contributors.
//  Modified from the original -- see NOTICE.md for the statement of changes.
//  Licensed under the Apache License, Version 2.0. See LICENSE.md.
//

import Foundation

/// A string represented as a sequence of UTF-16 code units, matching Java's
/// `String` semantics exactly.
///
/// The tokenizer does a lot of index arithmetic (`charAt`, `substring`,
/// `length`) and the compiled dictionaries store UTF-16 code units as FST arc
/// labels. Swift's `String` indexes by grapheme cluster, so using it directly
/// would silently change segmentation and token offsets for text containing
/// combining marks or surrogate pairs. `JString` keeps the Java behaviour.
public struct JString: Hashable, CustomStringConvertible {

    @usableFromInline
    internal let units: [UInt16]

    // Not @inlinable: under library evolution an inlinable initializer may not
    // assign a non-public stored property directly.
    public init(units: [UInt16]) {
        self.units = units
    }

    @inlinable
    public init(_ string: String) {
        self.init(units: Array(string.utf16))
    }

    @inlinable
    public init<S: Sequence>(_ units: S) where S.Element == UInt16 {
        self.init(units: Array(units))
    }

    public static let empty = JString(units: [])

    /// Number of UTF-16 code units -- Java's `String.length()`.
    @inlinable
    public var length: Int { units.count }

    @inlinable
    public var isEmpty: Bool { units.isEmpty }

    /// Java's `String.charAt(int)`.
    @inlinable
    public func charAt(_ index: Int) -> UInt16 { units[index] }

    /// Java's `String.substring(int)`.
    @inlinable
    public func substring(_ from: Int) -> JString {
        JString(units: Array(units[from...]))
    }

    /// Java's `String.substring(int, int)` -- `to` is exclusive.
    @inlinable
    public func substring(_ from: Int, _ to: Int) -> JString {
        JString(units: Array(units[from..<to]))
    }

    /// Java's `String.startsWith(String)`.
    @inlinable
    public func startsWith(_ prefix: JString) -> Bool {
        guard prefix.length <= length else { return false }
        for i in 0..<prefix.length where units[i] != prefix.units[i] {
            return false
        }
        return true
    }

    /// Java's `String.indexOf(String, int)`, returning -1 when not found.
    public func indexOf(_ needle: JString, from: Int) -> Int {
        let n = needle.length
        if n == 0 { return Swift.min(Swift.max(from, 0), length) }
        if n > length { return -1 }

        var start = Swift.max(from, 0)
        while start <= length - n {
            var matched = true
            for i in 0..<n where units[start + i] != needle.units[i] {
                matched = false
                break
            }
            if matched { return start }
            start += 1
        }
        return -1
    }

    /// Java's `Character.codePointAt(CharSequence, int)`.
    @inlinable
    public func codePointAt(_ index: Int) -> Int {
        let high = units[index]
        if UTF16.isLeadSurrogate(high), index + 1 < units.count {
            let low = units[index + 1]
            if UTF16.isTrailSurrogate(low) {
                return Int(UTF16.decode(UTF16.EncodedScalar([high, low])).value)
            }
        }
        return Int(high)
    }

    /// The Swift `String` this represents.
    ///
    /// Unpaired surrogates -- which Java tolerates and Swift does not -- are
    /// replaced with U+FFFD, the same substitution `String(decoding:as:)` makes.
    public var stringValue: String {
        String(decoding: units, as: UTF16.self)
    }

    public var description: String { stringValue }

    /// Java's `String.compareTo`, i.e. lexicographic over UTF-16 code units.
    ///
    /// Swift's own `<` on `String` orders by Unicode canonical equivalence,
    /// which differs. Dictionary compilation depends on the Java ordering.
    public func compare(to other: JString) -> Int {
        let n = Swift.min(length, other.length)
        for i in 0..<n where units[i] != other.units[i] {
            return Int(units[i]) - Int(other.units[i])
        }
        return length - other.length
    }
}

extension JString: Comparable {
    public static func < (lhs: JString, rhs: JString) -> Bool {
        lhs.compare(to: rhs) < 0
    }
}

extension JString: ExpressibleByStringLiteral {
    public init(stringLiteral value: String) {
        self.init(value)
    }
}

extension String {
    /// Java's `String.compareTo`, i.e. lexicographic over UTF-16 code units.
    public func javaCompare(to other: String) -> Int {
        JString(self).compare(to: JString(other))
    }
}
