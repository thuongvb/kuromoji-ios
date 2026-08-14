//
//  A miniature MeCab-format dictionary, compiled on the fly so the tests can
//  exercise the whole pipeline without downloading the 50 MB IPADIC sources.
//

import Foundation
import KuromojiDictionaryCompiler

enum TestDictionary {

    /// surface,leftId,rightId,cost,pos1,pos2,pos3,pos4,cType,cForm,base,reading,pronunciation
    static let csv = """
        お,1,1,4000,接頭詞,名詞接続,*,*,*,*,お,オ,オ
        寿司,1,1,3000,名詞,一般,*,*,*,*,寿司,スシ,スシ
        が,1,1,3000,助詞,格助詞,一般,*,*,*,が,ガ,ガ
        食べ,1,1,3000,動詞,自立,*,*,一段,連用形,食べる,タベ,タベ
        たい,1,1,3000,助動詞,*,*,*,特殊・タイ,基本形,たい,タイ,タイ
        。,1,1,2000,記号,句点,*,*,*,*,。,。,。
        東京,1,1,3000,名詞,固有名詞,地域,一般,*,*,東京,トウキョウ,トーキョー
        都,1,1,4000,名詞,接尾,地域,*,*,*,都,ト,ト
        東京都,1,1,5000,名詞,固有名詞,地域,一般,*,*,東京都,トウキョウト,トーキョート
        水,1,1,3000,名詞,一般,*,*,*,*,水,ミズ,ミズ
        を,1,1,3000,助詞,格助詞,一般,*,*,*,を,ヲ,ヲ
        飲み,1,1,3000,動詞,自立,*,*,五段・マ行,連用形,飲む,ノミ,ノミ
        ます,1,1,3000,助動詞,*,*,*,特殊・マス,基本形,ます,マス,マス
        、,1,1,2000,記号,読点,*,*,*,*,、,、,、
        """

    static let charDef = """
        # CATEGORY_NAME INVOKE GROUP LENGTH
        DEFAULT        0 1 0
        SPACE          0 1 0
        KANJI          0 0 2
        SYMBOL         1 1 0
        NUMERIC        1 1 0
        ALPHA          1 1 0
        HIRAGANA       0 1 2
        KATAKANA       1 1 2

        0x0020 SPACE
        0x0030..0x0039 NUMERIC
        0x0041..0x005A ALPHA
        0x0061..0x007A ALPHA
        0x3001..0x303F SYMBOL
        0x3041..0x309F HIRAGANA
        0x30A1..0x30FF KATAKANA
        0x4E00..0x9FA5 KANJI
        """

    /// category,leftId,rightId,cost,pos1..pos4,cType,cForm,other
    static let unkDef = """
        DEFAULT,1,1,30000,名詞,サ変接続,*,*,*,*,*
        SPACE,1,1,30000,記号,空白,*,*,*,*,*
        KANJI,1,1,30000,名詞,一般,*,*,*,*,*
        SYMBOL,1,1,30000,記号,一般,*,*,*,*,*
        NUMERIC,1,1,30000,名詞,数,*,*,*,*,*
        ALPHA,1,1,30000,名詞,一般,*,*,*,*,*
        HIRAGANA,1,1,30000,名詞,一般,*,*,*,*,*
        KATAKANA,1,1,25000,名詞,一般,*,*,*,*,*
        """

    /// A flat cost matrix: word costs alone decide the best path.
    ///
    /// Cardinality has to cover every context id in play, including the id 5
    /// that `UserDictionary` assigns to simple entries.
    static var matrixDef: String {
        let cardinality = 8
        var lines = ["\(cardinality) \(cardinality)"]
        for forward in 0..<cardinality {
            for backward in 0..<cardinality {
                lines.append("\(forward) \(backward) 0")
            }
        }
        return lines.joined(separator: "\n")
    }

    /// Compiles the dictionary once per process and returns its directory.
    static func compiledDirectory() throws -> URL {
        if let cached = cachedDirectory { return cached }

        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("kuromoji-tests-\(UUID().uuidString)")
        let source = root.appendingPathComponent("source")
        let output = root.appendingPathComponent("compiled")

        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)

        try csv.write(to: source.appendingPathComponent("words.csv"), atomically: true, encoding: .utf8)
        try charDef.write(to: source.appendingPathComponent("char.def"), atomically: true, encoding: .utf8)
        try unkDef.write(to: source.appendingPathComponent("unk.def"), atomically: true, encoding: .utf8)
        try matrixDef.write(to: source.appendingPathComponent("matrix.def"), atomically: true, encoding: .utf8)

        try IPADICDictionaryCompiler().build(
            inputDirectory: source,
            outputDirectory: output,
            encoding: .utf8
        )

        cachedDirectory = output
        return output
    }

    nonisolated(unsafe) private static var cachedDirectory: URL?
}
