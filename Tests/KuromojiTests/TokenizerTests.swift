import XCTest
@testable import Kuromoji
@testable import KuromojiIPADIC

final class TokenizerTests: XCTestCase {

    private func makeTokenizer(
        configure: (inout IPADICTokenizer.Configuration) -> Void = { _ in }
    ) throws -> IPADICTokenizer {
        var configuration = IPADICTokenizer.Configuration()
        configuration.dictionary = .directory(try TestDictionary.compiledDirectory())
        configure(&configuration)
        return try IPADICTokenizer(configuration: configuration)
    }

    func testSegmentsKnownWords() throws {
        let tokenizer = try makeTokenizer()
        let tokens = tokenizer.tokenize("お寿司が食べたい。")

        XCTAssertEqual(
            tokens.map(\.surface),
            ["お", "寿司", "が", "食べ", "たい", "。"]
        )
    }

    func testExposesMorphologicalFeatures() throws {
        let tokenizer = try makeTokenizer()
        let tokens = tokenizer.tokenize("お寿司が食べたい。")

        let sushi = tokens[1]
        XCTAssertEqual(sushi.surface, "寿司")
        XCTAssertEqual(sushi.partOfSpeechLevel1, "名詞")
        XCTAssertEqual(sushi.partOfSpeechLevel2, "一般")
        XCTAssertEqual(sushi.partOfSpeechLevel3, "*")
        XCTAssertEqual(sushi.baseForm, "寿司")
        XCTAssertEqual(sushi.reading, "スシ")
        XCTAssertEqual(sushi.pronunciation, "スシ")
        XCTAssertTrue(sushi.isKnown)

        let taberu = tokens[3]
        XCTAssertEqual(taberu.partOfSpeechLevel1, "動詞")
        XCTAssertEqual(taberu.conjugationType, "一段")
        XCTAssertEqual(taberu.conjugationForm, "連用形")
        XCTAssertEqual(taberu.baseForm, "食べる")
    }

    func testAllFeaturesMatchesJavaFormat() throws {
        let tokenizer = try makeTokenizer()
        let tokens = tokenizer.tokenize("お寿司が食べたい。")

        XCTAssertEqual(tokens[1].allFeatures, "名詞,一般,*,*,*,*,寿司,スシ,スシ")
        XCTAssertEqual(
            tokens[1].allFeaturesArray,
            ["名詞", "一般", "*", "*", "*", "*", "寿司", "スシ", "スシ"]
        )
    }

    func testReportsUTF16Positions() throws {
        let tokenizer = try makeTokenizer()
        let tokens = tokenizer.tokenize("お寿司が食べたい。")

        XCTAssertEqual(tokens.map(\.position), [0, 1, 3, 4, 6, 8])
        XCTAssertEqual(tokens[1].nsRange, NSRange(location: 1, length: 2))
    }

    func testHandlesUnknownWords() throws {
        let tokenizer = try makeTokenizer()
        let tokens = tokenizer.tokenize("コンピュータが好き")

        XCTAssertEqual(tokens.first?.surface, "コンピュータ")
        XCTAssertFalse(tokens[0].isKnown)
        XCTAssertEqual(tokens[0].partOfSpeechLevel1, "名詞")
        // Unknown entries carry fewer features than IPADIC declares; the rest
        // are padded with the default feature
        XCTAssertEqual(tokens[0].allFeaturesArray.count, 9)
        XCTAssertEqual(tokens[0].reading, "*")
    }

    func testSplitsOnPunctuationAcrossSentences() throws {
        let tokenizer = try makeTokenizer()
        let tokens = tokenizer.tokenize("水を飲みます、お寿司が食べたい。")

        XCTAssertEqual(
            tokens.map(\.surface),
            ["水", "を", "飲み", "ます", "、", "お", "寿司", "が", "食べ", "たい", "。"]
        )
        // Offsets stay relative to the whole input, not to each sentence
        XCTAssertEqual(tokens.map(\.position), [0, 1, 2, 4, 6, 7, 8, 10, 11, 13, 15])
    }

    func testSearchModeSplitsCompounds() throws {
        let normal = try makeTokenizer()
        XCTAssertEqual(normal.tokenize("東京都").map(\.surface), ["東京都"])

        let search = try makeTokenizer { $0.mode = .search }
        XCTAssertEqual(search.tokenize("東京都").map(\.surface), ["東京", "都"])
    }

    func testUserDictionaryOverridesSegmentation() throws {
        let userDictionary = try UserDictionary.ipadic(
            text: "東京都,東京 都,トウキョウ ト,カスタム名詞\n"
        )

        let tokenizer = try makeTokenizer { $0.userDictionary = userDictionary }
        let tokens = tokenizer.tokenize("東京都")

        XCTAssertEqual(tokens.map(\.surface), ["東京", "都"])
        XCTAssertTrue(tokens.allSatisfy(\.isUser))
        XCTAssertEqual(tokens[0].partOfSpeechLevel1, "カスタム名詞")
        XCTAssertEqual(tokens[0].reading, "トウキョウ")
        XCTAssertEqual(tokens[1].reading, "ト")
    }

    func testUserDictionaryAcceptsFullEntries() throws {
        // surface, leftId, rightId, cost, then all nine IPADIC features
        let userDictionary = try UserDictionary.ipadic(
            text: "東京都,1,1,-30000,カスタム名詞,固有名詞,地域,*,*,*,東京都,トウキョウト,トーキョート\n"
        )

        let tokenizer = try makeTokenizer { $0.userDictionary = userDictionary }
        let tokens = tokenizer.tokenize("東京都")

        XCTAssertEqual(tokens.map(\.surface), ["東京都"])
        XCTAssertTrue(tokens[0].isUser)
        XCTAssertEqual(tokens[0].partOfSpeechLevel1, "カスタム名詞")
        XCTAssertEqual(tokens[0].partOfSpeechLevel3, "地域")
        XCTAssertEqual(tokens[0].pronunciation, "トーキョート")
    }

    func testUserDictionaryRejectsMalformedEntries() {
        XCTAssertThrowsError(try UserDictionary.ipadic(text: "東京都,1,1\n"))
        // Segmentation and readings must have the same number of parts
        XCTAssertThrowsError(
            try UserDictionary.ipadic(text: "東京都,東京 都,トウキョウト,名詞\n")
        )
    }

    func testExtendedModeEmitsUnigramsForUnknownWords() throws {
        let tokenizer = try makeTokenizer { $0.mode = .extended }
        let tokens = tokenizer.tokenize("コンピュータ")

        // Extended mode breaks an unknown run into one token per character
        XCTAssertEqual(tokens.map(\.surface), ["コ", "ン", "ピ", "ュ", "ー", "タ"])
        XCTAssertTrue(tokens.allSatisfy { !$0.isKnown })
    }

    func testDebugTokenizeProducesDotGraph() throws {
        let tokenizer = try makeTokenizer()
        let dot = tokenizer.debugTokenize("お寿司")

        XCTAssertTrue(dot.hasPrefix("digraph viterbi {"))
        XCTAssertTrue(dot.hasSuffix("}"))
        XCTAssertTrue(dot.contains("寿司"))
    }

    func testMultiTokenizeReturnsAlternativesInCostOrder() throws {
        let tokenizer = try makeTokenizer()
        let alternatives = tokenizer.multiTokenizeNBest("東京都", n: 3)

        XCTAssertGreaterThanOrEqual(alternatives.count, 2)
        XCTAssertEqual(alternatives[0].map(\.surface), ["東京都"])
        XCTAssertEqual(alternatives[1].map(\.surface), ["東京", "都"])
    }

    func testEmptyInputProducesNoTokens() throws {
        let tokenizer = try makeTokenizer()
        XCTAssertTrue(tokenizer.tokenize("").isEmpty)
    }

    func testTokenizerIsUsableFromMultipleThreads() throws {
        let tokenizer = try makeTokenizer()
        let expected = ["お", "寿司", "が", "食べ", "たい", "。"]

        DispatchQueue.concurrentPerform(iterations: 64) { _ in
            XCTAssertEqual(tokenizer.tokenize("お寿司が食べたい。").map(\.surface), expected)
        }
    }

    func testMissingDictionaryGivesActionableError() throws {
        let empty = FileManager.default.temporaryDirectory
            .appendingPathComponent("kuromoji-missing-\(UUID().uuidString)")

        XCTAssertThrowsError(try IPADICTokenizer(dictionary: .directory(empty))) { error in
            guard case let KuromojiError.resourceNotFound(name, _) = error else {
                return XCTFail("Expected resourceNotFound, got \(error)")
            }
            XCTAssertEqual(name, "fst.bin")
        }
    }
}
