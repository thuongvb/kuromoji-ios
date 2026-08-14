import XCTest
@testable import Kuromoji
@testable import KuromojiDictionaryCompiler

final class JStringTests: XCTestCase {

    func testLengthCountsUTF16CodeUnits() {
        // A surrogate pair is two code units in Java and one Character in Swift
        XCTAssertEqual(JString("𩸽").length, 2)
        XCTAssertEqual("𩸽".count, 1)
        XCTAssertEqual(JString("寿司").length, 2)
        // A decomposed か + combining dakuten is two code units, one Character
        let decomposed = "\u{304B}\u{3099}"
        XCTAssertEqual(JString(decomposed).length, 2)
        XCTAssertEqual(decomposed.count, 1)
    }

    func testSubstringAndCharAt() {
        let text = JString("お寿司が食べたい")
        XCTAssertEqual(text.substring(1, 3).stringValue, "寿司")
        XCTAssertEqual(text.substring(4).stringValue, "食べたい")
        XCTAssertEqual(text.charAt(0), 0x304A)
    }

    func testIndexOf() {
        let text = JString("水を飲みます、お寿司。")
        XCTAssertEqual(text.indexOf(JString("、"), from: 0), 6)
        XCTAssertEqual(text.indexOf(JString("。"), from: 0), 10)
        XCTAssertEqual(text.indexOf(JString("、"), from: 7), -1)
        XCTAssertEqual(text.indexOf(JString("ない"), from: 0), -1)
    }

    func testComparesByCodeUnitLikeJava() {
        // Java orders by UTF-16 code unit, so "Z" sorts before "a"
        XCTAssertTrue(JString("Z") < JString("a"))
        XCTAssertEqual(JString("abc").compare(to: JString("abcd")), -1)
        XCTAssertEqual(JString("abc").compare(to: JString("abc")), 0)
    }
}

final class DictionaryEntryLineParserTests: XCTestCase {

    func testParsesPlainLine() throws {
        XCTAssertEqual(
            try DictionaryEntryLineParser.parseLine("寿司,1,1,3000,名詞"),
            ["寿司", "1", "1", "3000", "名詞"]
        )
    }

    func testParsesQuotedFieldContainingComma() throws {
        XCTAssertEqual(
            try DictionaryEntryLineParser.parseLine("\"a,b\",1,c"),
            ["a,b", "1", "c"]
        )
    }

    func testParsesEscapedQuotes() throws {
        XCTAssertEqual(
            try DictionaryEntryLineParser.parseLine("\"a\"\"b\",c"),
            ["a\"b", "c"]
        )
    }

    func testRejectsUnmatchedQuote() {
        XCTAssertThrowsError(try DictionaryEntryLineParser.parseLine("\"a,b"))
    }

    func testEscapeRoundTrips() throws {
        // parseLine deliberately leaves the final field escaped, matching the
        // Java implementation, so the value under test is never last here.
        for value in ["plain", "a,b", "a\"b", "a\",b"] {
            let line = DictionaryEntryLineParser.escape(value) + ",tail"
            let parsed = try DictionaryEntryLineParser.parseLine(line)
            XCTAssertEqual(parsed, [value, "tail"], "round trip failed for \(value)")
        }
    }

    func testLeavesFinalFieldEscaped() throws {
        // Quirk inherited from the Java parser: only fields terminated by a
        // comma are unescaped.
        XCTAssertEqual(try DictionaryEntryLineParser.parseLine("\"a,b\""), ["\"a,b\""])
    }
}

final class JavaTextTests: XCTestCase {

    func testSplitWhitespaceMatchesJava() {
        XCTAssertEqual(JavaText.splitWhitespace("KANJI 0 0 2"), ["KANJI", "0", "0", "2"])
        XCTAssertEqual(JavaText.splitWhitespace("a\t \tb"), ["a", "b"])
        // Java keeps a leading empty field and drops trailing ones
        XCTAssertEqual(JavaText.splitWhitespace(" a b"), ["", "a", "b"])
        XCTAssertEqual(JavaText.splitWhitespace("a b  "), ["a", "b"])
        XCTAssertEqual(JavaText.splitWhitespace("nospace"), ["nospace"])
    }

    func testDecodeInteger() {
        XCTAssertEqual(JavaText.decodeInteger("0x30A1"), 0x30A1)
        XCTAssertEqual(JavaText.decodeInteger("42"), 42)
        XCTAssertEqual(JavaText.decodeInteger("-7"), -7)
        XCTAssertEqual(JavaText.decodeInteger("#FF"), 255)
        XCTAssertEqual(JavaText.decodeInteger("010"), 8)
    }

    func testLinesHandlesAllTerminators() {
        XCTAssertEqual(JavaText.lines(of: "a\nb\r\nc\rd"), ["a", "b", "c", "d"])
        XCTAssertEqual(JavaText.lines(of: "a\n"), ["a"])
        XCTAssertEqual(JavaText.lines(of: ""), [])
    }

    func testStripComment() {
        XCTAssertEqual(JavaText.stripComment("value # comment"), "value ")
        XCTAssertEqual(JavaText.stripCommentAndPrecedingSpace("value # comment"), "value")
        XCTAssertEqual(JavaText.stripComment("no comment"), "no comment")
    }
}

final class ModifiedUTF8Tests: XCTestCase {

    func testRoundTrip() throws {
        for value in ["", "ascii", "日本語", "emoji 🍣", "null\u{0000}byte"] {
            let encoded = ModifiedUTF8.encode(value)
            XCTAssertEqual(try ModifiedUTF8.decode(encoded), value)
        }
    }

    func testEncodesNullAsTwoBytes() {
        // Java's modified UTF-8 never emits a zero byte
        XCTAssertEqual(ModifiedUTF8.encode("\u{0000}"), [0xC0, 0x80])
    }

    func testEncodesSupplementaryAsSurrogatePair() {
        // Six bytes (two three-byte surrogates), not the four of standard UTF-8
        XCTAssertEqual(ModifiedUTF8.encode("🍣").count, 6)
    }
}

final class PatriciaTrieTests: XCTestCase {

    func testGetAndContains() {
        var trie = PatriciaTrie<Int>()
        trie.put(JString("東京"), 1)
        trie.put(JString("東京都"), 2)
        trie.put(JString("大阪"), 3)

        XCTAssertEqual(trie.get(JString("東京")), 1)
        XCTAssertEqual(trie.get(JString("東京都")), 2)
        XCTAssertEqual(trie.get(JString("大阪")), 3)
        XCTAssertNil(trie.get(JString("京都")))
        XCTAssertTrue(trie.containsKey(JString("東京")))
        XCTAssertFalse(trie.containsKey(JString("名古屋")))
        XCTAssertEqual(trie.count, 3)
    }

    func testPrefixSearch() {
        var trie = PatriciaTrie<Int>()
        trie.put(JString("東京都"), 1)

        XCTAssertTrue(trie.containsKeyPrefix(JString("")))
        XCTAssertTrue(trie.containsKeyPrefix(JString("東")))
        XCTAssertTrue(trie.containsKeyPrefix(JString("東京")))
        XCTAssertTrue(trie.containsKeyPrefix(JString("東京都")))
        XCTAssertFalse(trie.containsKeyPrefix(JString("東京都民")))
        XCTAssertFalse(trie.containsKeyPrefix(JString("大")))
    }

    func testReplacesExistingValue() {
        var trie = PatriciaTrie<String>()
        trie.put(JString("key"), "first")
        trie.put(JString("key"), "second")

        XCTAssertEqual(trie.get(JString("key")), "second")
        XCTAssertEqual(trie.count, 1)
    }

    func testKeysAndValues() {
        var trie = PatriciaTrie<Int>()
        let words = ["a", "ab", "abc", "b", "z"]
        for (index, word) in words.enumerated() {
            trie.put(JString(word), index)
        }

        XCTAssertEqual(Set(trie.keys().map(\.stringValue)), Set(words))
        XCTAssertEqual(Set(trie.values()), Set(0..<words.count))
    }
}

final class FSTTests: XCTestCase {

    func testLookupRoundTrip() throws {
        let surfaces = ["お", "が", "たい", "寿司", "東京", "東京都", "水", "食べ"]

        let bytes = SurfaceFormFSTCompiler(surfaces: surfaces).compile()
        let fst = try FST(input: DataInput(bytes))

        var ids = Set<Int>()
        for surface in surfaces {
            let id = fst.lookup(JString(surface))
            XCTAssertGreaterThan(id, 0, "no id for \(surface)")
            ids.insert(id)
        }
        XCTAssertEqual(ids.count, surfaces.count, "ids must be distinct")
    }

    func testReportsPrefixesAndMisses() throws {
        let bytes = SurfaceFormFSTCompiler(surfaces: ["東京都"]).compile()
        let fst = try FST(input: DataInput(bytes))

        // Zero means "a prefix of something", negative means "no match at all"
        XCTAssertEqual(fst.lookup(JString("東")), 0)
        XCTAssertEqual(fst.lookup(JString("東京")), 0)
        XCTAssertGreaterThan(fst.lookup(JString("東京都")), 0)
        XCTAssertLessThan(fst.lookup(JString("大阪")), 0)
        XCTAssertLessThan(fst.lookup(JString("東京市")), 0)
    }
}

final class DictionaryIOTests: XCTestCase {

    func testIntegerArrayRoundTrip() throws {
        let output = DataOutput()
        IntegerArrayIO.writeArray2D(output, [[1, 2, 3], [], [-1, Int32.max, Int32.min]])

        let decoded = try IntegerArrayIO.readArray2D(DataInput(output.bytes))
        XCTAssertEqual(decoded, [[1, 2, 3], [], [-1, Int32.max, Int32.min]])
    }

    func testSparseIntegerArrayRoundTrip() throws {
        let sparse: [[Int32]?] = [nil, [7, 8], nil, [9]]

        let output = DataOutput()
        IntegerArrayIO.writeSparseArray2D(output, sparse)

        let decoded = try IntegerArrayIO.readSparseArray2D(DataInput(output.bytes))
        XCTAssertEqual(decoded.count, 4)
        XCTAssertNil(decoded[0])
        XCTAssertEqual(decoded[1], [7, 8])
        XCTAssertNil(decoded[2])
        XCTAssertEqual(decoded[3], [9])
    }

    func testStringArrayRoundTrip() throws {
        let arrays = [["名詞", "一般"], [], ["*", "🍣"]]

        let output = DataOutput()
        try StringArrayIO.writeArray2D(output, arrays)

        XCTAssertEqual(try StringArrayIO.readArray2D(DataInput(output.bytes)), arrays)
    }

    func testStringValueMapBufferRoundTrip() throws {
        // Katakana values take the compact one-byte-per-character path
        let features = [0: "名詞", 1: "スシ", 2: "*", 3: "", 4: "mixed カナ"]

        let output = DataOutput()
        StringValueMapBuffer(features: features).write(output)

        let decoded = try StringValueMapBuffer(input: DataInput(output.bytes))
        XCTAssertEqual(decoded.count, features.count)
        for (key, value) in features {
            XCTAssertEqual(decoded.get(key), value, "mismatch at \(key)")
        }
    }
}
