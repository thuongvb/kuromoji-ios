//
//  Swift port of Kuromoji (Java), Copyright © 2010-2018 Atilika Inc. and contributors.
//  Modified from the original -- see NOTICE.md for the statement of changes.
//  Licensed under the Apache License, Version 2.0. See LICENSE.md.
//

import Foundation

public enum StringUtils {

    public static func join(_ values: [String], _ separator: String) -> String {
        values.joined(separator: separator)
    }
}

public enum ScriptUtils {

    /// True when every code unit is a full-width katakana character.
    public static func isKatakana(_ string: String) -> Bool {
        let units = Array(string.utf16)
        if units.isEmpty { return true }
        for unit in units where !UnicodeBlocks.isKatakana(unit) {
            return false
        }
        return true
    }

    public static func isFullWidthKatakana(_ unit: UInt16) -> Bool {
        UnicodeBlocks.isKatakana(unit)
    }

    /// True when every code unit is a hiragana character.
    public static func isHiragana(_ string: String) -> Bool {
        let units = Array(string.utf16)
        if units.isEmpty { return true }
        for unit in units where !UnicodeBlocks.isHiragana(unit) {
            return false
        }
        return true
    }

    public static func isHiragana(_ unit: UInt16) -> Bool {
        UnicodeBlocks.isHiragana(unit)
    }
}
