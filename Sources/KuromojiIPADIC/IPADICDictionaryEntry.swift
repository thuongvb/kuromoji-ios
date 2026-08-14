//
//  Swift port of Kuromoji (Java), Copyright © 2010-2018 Atilika Inc. and contributors.
//  Modified from the original -- see NOTICE.md for the statement of changes.
//  Licensed under the Apache License, Version 2.0. See LICENSE.md.
//

import Foundation
import Kuromoji

/// Field numbering of an IPADIC dictionary row.
public enum IPADICDictionaryEntry {

    public static let partOfSpeechLevel1 = 4
    public static let partOfSpeechLevel2 = 5
    public static let partOfSpeechLevel3 = 6
    public static let partOfSpeechLevel4 = 7
    public static let conjugationType = 8
    public static let conjugationForm = 9
    public static let baseForm = 10
    public static let reading = 11
    public static let pronunciation = 12

    public static let totalFeatures = 9
    public static let readingFeature = 7
    public static let partOfSpeechFeature = 0
}
