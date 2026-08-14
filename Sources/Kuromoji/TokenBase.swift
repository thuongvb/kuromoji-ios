//
//  Swift port of Kuromoji (Java), Copyright © 2010-2018 Atilika Inc. and contributors.
//  Modified from the original -- see NOTICE.md for the statement of changes.
//  Licensed under the Apache License, Version 2.0. See LICENSE.md.
//

import Foundation

/// Features shared by the tokens of every dictionary.
open class TokenBase {

    private static let metaDataSize = 4

    private let dictionary: MorphologicalDictionary
    public let wordId: Int

    /// The surface form of this token (表層形).
    public let surface: String

    /// Start offset of this token in the input text, in UTF-16 code units --
    /// the same unit `NSRange`, `NSAttributedString` and `UITextView` use.
    public let position: Int

    public let type: ViterbiNode.NodeType

    public required init(
        wordId: Int,
        surface: JString,
        type: ViterbiNode.NodeType,
        position: Int,
        dictionary: MorphologicalDictionary
    ) {
        self.wordId = wordId
        self.surface = surface.stringValue
        self.type = type
        self.position = position
        self.dictionary = dictionary
    }

    /// True when this token is contained in the standard dictionary.
    public var isKnown: Bool { type == .known }

    /// True when this token comes from the user dictionary.
    ///
    /// A token present in both the user and the standard dictionary reports
    /// `true`.
    public var isUser: Bool { type == .user }

    /// The token's span in the input text, ready to use with `NSAttributedString`.
    public var nsRange: NSRange {
        NSRange(location: position, length: surface.utf16.count)
    }

    /// All features for this token as one comma-separated string.
    public var allFeatures: String {
        dictionary.allFeatures(wordId)
    }

    /// All features for this token.
    public var allFeaturesArray: [String] {
        dictionary.allFeaturesArray(wordId)
    }

    /// A numbered feature, using the dictionary-specific field numbering.
    public func feature(_ feature: Int) -> String {
        dictionary.feature(wordId, [feature - TokenBase.metaDataSize])
    }
}

extension TokenBase: CustomStringConvertible {
    public var description: String {
        "Token{surface='\(surface)', position=\(position), type=\(type), wordId=\(wordId)}"
    }
}
