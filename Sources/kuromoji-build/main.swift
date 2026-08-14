//
//  Swift port of Kuromoji (Java), Copyright © 2010-2018 Atilika Inc. and contributors.
//  Modified from the original -- see NOTICE.md for the statement of changes.
//  Licensed under the Apache License, Version 2.0. See LICENSE.md.
//

import Foundation
import Kuromoji
import KuromojiDictionaryCompiler

let usage = """
    kuromoji-build -- compiles a MeCab source dictionary for the Kuromoji iOS runtime

    USAGE:
        kuromoji-build <input-directory> <output-directory> [encoding]

    ARGUMENTS:
        input-directory   Unpacked MeCab dictionary: *.csv, char.def, unk.def, matrix.def
        output-directory  Where the eight .bin files are written
        encoding          Source encoding; defaults to euc-jp (IPADIC's encoding).
                          Accepted: euc-jp, utf-8, shift-jis

    EXAMPLE:
        kuromoji-build ./mecab-ipadic-2.7.0-20070801 \\
                       ./Sources/KuromojiIPADIC/IPADICDictionary euc-jp
    """

func parseEncoding(_ name: String) -> String.Encoding? {
    switch name.lowercased() {
    case "euc-jp", "eucjp", "euc_jp":
        return .japaneseEUC
    case "utf-8", "utf8":
        return .utf8
    case "shift-jis", "shift_jis", "sjis":
        return .shiftJIS
    default:
        return nil
    }
}

let arguments = Array(CommandLine.arguments.dropFirst())

guard arguments.count >= 2 else {
    print(usage)
    exit(1)
}

let inputDirectory = URL(fileURLWithPath: arguments[0])
let outputDirectory = URL(fileURLWithPath: arguments[1])
let encodingName = arguments.count > 2 ? arguments[2] : "euc-jp"

guard let encoding = parseEncoding(encodingName) else {
    ProgressLog.println("Unsupported encoding: \(encodingName)")
    print(usage)
    exit(1)
}

ProgressLog.println("dictionary compiler")
ProgressLog.println("")
ProgressLog.println("input directory:  \(inputDirectory.path)")
ProgressLog.println("output directory: \(outputDirectory.path)")
ProgressLog.println("input encoding:   \(encodingName)")
ProgressLog.println("")

do {
    try IPADICDictionaryCompiler().build(
        inputDirectory: inputDirectory,
        outputDirectory: outputDirectory,
        encoding: encoding
    )
    ProgressLog.println("")
    ProgressLog.println("Dictionary written to \(outputDirectory.path)")
} catch {
    ProgressLog.println("")
    ProgressLog.println("Compilation failed: \(error)")
    exit(1)
}
