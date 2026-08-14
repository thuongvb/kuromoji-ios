//
//  Swift port of Kuromoji (Java), Copyright © 2010-2018 Atilika Inc. and contributors.
//  Modified from the original -- see NOTICE.md for the statement of changes.
//  Licensed under the Apache License, Version 2.0. See LICENSE.md.
//

import Foundation
import Kuromoji

/// A token produced by ``IPADICTokenizer``, with IPADIC's morphological
/// features.
public final class IPADICToken: TokenBase {

    /// 1st level part-of-speech tag (品詞細分類1).
    public var partOfSpeechLevel1: String {
        feature(IPADICDictionaryEntry.partOfSpeechLevel1)
    }

    /// 2nd level part-of-speech tag (品詞細分類2).
    public var partOfSpeechLevel2: String {
        feature(IPADICDictionaryEntry.partOfSpeechLevel2)
    }

    /// 3rd level part-of-speech tag (品詞細分類3).
    public var partOfSpeechLevel3: String {
        feature(IPADICDictionaryEntry.partOfSpeechLevel3)
    }

    /// 4th level part-of-speech tag (品詞細分類4).
    public var partOfSpeechLevel4: String {
        feature(IPADICDictionaryEntry.partOfSpeechLevel4)
    }

    /// Conjugation type (活用型), or `*` when not applicable.
    public var conjugationType: String {
        feature(IPADICDictionaryEntry.conjugationType)
    }

    /// Conjugation form (活用形), or `*` when not applicable.
    public var conjugationForm: String {
        feature(IPADICDictionaryEntry.conjugationForm)
    }

    /// Base, or dictionary, form (基本形).
    public var baseForm: String {
        feature(IPADICDictionaryEntry.baseForm)
    }

    /// Reading (読み) in katakana.
    public var reading: String {
        feature(IPADICDictionaryEntry.reading)
    }

    /// Pronunciation (発音).
    public var pronunciation: String {
        feature(IPADICDictionaryEntry.pronunciation)
    }
}
